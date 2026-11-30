#!/usr/bin/env bash
# Desinstalador de Chaos Lab para Linux (y para Ubuntu dentro de WSL2).
# Quita lo que puso instalar.sh y NADA más: si Docker o Podman ya los tenías, se quedan.
# Uso:   curl -fsSL https://raw.githubusercontent.com/vladimircarpiomorales/chaos-lab/main/desinstalar.sh | bash
# Sin preguntar: … | bash -s -- --si      ·  Otra carpeta: CHAOS_DIR=/ruta
# Lee lo que se instaló de ~/.local/state/chaos-lab/instalado (lo escribe instalar.sh). Si no existe
# (instalación a mano), solo quita Chaos Lab: contenedores, redes, imágenes chaos-* y la carpeta.
set -euo pipefail

main() {   # todo en una función: con «curl | bash» bash lee el script entero antes de ejecutar nada
    local SI=0; [ "${1:-}" = "--si" ] && SI=1
    local EST="${XDG_STATE_HOME:-$HOME/.local/state}/chaos-lab/instalado"

    paso()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
    ok()    { printf '\033[1;32m✔ %s\033[0m\n' "$*"; }
    aviso() { printf '\033[1;33m⚠ %s\033[0m\n' "$*"; }
    muere() { printf '\033[1;31m✘ %s\033[0m\n' "$*" >&2; exit 1; }
    valores() { grep "^$1=" "$EST" 2>/dev/null | cut -d= -f2- || true; }

    [ "$(id -u)" -ne 0 ] || muere "Ejecútalo con tu usuario normal, no como root."

    local DIR RT
    DIR="${CHAOS_DIR:-$(valores dir | tail -1)}"; DIR="${DIR:-$HOME/chaos-lab}"
    RT="$(valores runtime | tail -1)"
    if [ -z "$RT" ]; then
        if command -v podman >/dev/null 2>&1; then RT=podman; elif command -v docker >/dev/null 2>&1; then RT=docker; fi
    fi
    local PAQS GRUPOS FICHEROS
    PAQS="$(valores paquete | tr '\n' ' ')"; GRUPOS="$(valores grupo | tr '\n' ' ')"; FICHEROS="$(valores fichero | tr '\n' ' ')"
    local SUBUID; SUBUID="$(valores subuid | tail -1)"

    paso "Chaos Lab · desinstalador"
    echo "Se va a quitar:"
    echo "  • el servidor de Chaos Lab y sus contenedores y redes (chaoslab-*)"
    [ -n "$RT" ] && echo "  • las imágenes chaos-* de $RT (unos 3,5 GB)"
    [ -d "$DIR" ] && echo "  • la carpeta $DIR (incluidos tus .env y data/: exporta antes tu progreso si lo quieres guardar)"
    [ -n "$PAQS" ] && echo "  • paquetes que instaló Chaos Lab: $PAQS(y sus datos: imágenes, contenedores y cachés de ese motor)"
    [ -n "$GRUPOS" ] && echo "  • tu usuario sale de los grupos que añadió: $GRUPOS"
    [ -n "$FICHEROS" ] && echo "  • ficheros de sistema que creó: $FICHEROS"
    [ -n "$SUBUID" ] && echo "  • el rango de UID subordinados que te asignó ($SUBUID)"
    [ -f "$EST" ] || aviso "No encuentro el registro de instalación: solo quito Chaos Lab (Docker/Podman y paquetes se quedan)."
    if [ "$SI" -ne 1 ]; then
        local r=""
        printf '\n¿Seguro? Escribe «si» para continuar: '
        read -r r </dev/tty || true
        [ "$r" = "si" ] || [ "$r" = "sí" ] || { echo "Cancelado. No se ha tocado nada."; exit 0; }
    fi
    if [ -n "$PAQS$GRUPOS$FICHEROS$SUBUID" ]; then
        { sudo -v </dev/tty; } 2>/dev/null || sudo -n true 2>/dev/null || muere "Hace falta sudo para quitar paquetes y grupos."
    fi

    # Motor: si el grupo docker aún no vale en esta sesión, con sudo
    local D="$RT"
    if [ "$RT" = docker ] && ! docker info >/dev/null 2>&1; then
        D="sudo docker"
        { sudo -v </dev/tty; } 2>/dev/null || sudo -n true 2>/dev/null || muere "Hace falta sudo para limpiar Docker (tu sesión aún no está en el grupo docker)."
    fi

    paso "Parando Chaos Lab"
    if [ -x "$DIR/arrancar.sh" ]; then
        CHAOS_RUNTIME="${RT:-podman}" "$DIR/arrancar.sh" --parar </dev/null >/dev/null 2>&1 || true
    fi
    pkill -f "chaos_lab\.server" 2>/dev/null || true
    if [ -n "$RT" ] && command -v "$RT" >/dev/null 2>&1; then
        $D ps -aq --filter "name=^chaoslab-" 2>/dev/null | xargs -r $D rm -f >/dev/null 2>&1 || true
        $D network ls --format '{{.Name}}' 2>/dev/null | grep '^chaoslab-' | xargs -r $D network rm >/dev/null 2>&1 || true
        ok "Servidor, contenedores y redes fuera"

        paso "Borrando imágenes chaos-*"
        local imgs
        imgs="$($D images --format '{{.Repository}}:{{.Tag}}' 2>/dev/null | grep -E '^(localhost/)?chaos-' || true)"
        if [ -n "$imgs" ]; then
            # shellcheck disable=SC2086
            $D rmi -f $imgs >/dev/null 2>&1 || true
            ok "$(echo "$imgs" | wc -l) imágenes borradas"
        else
            ok "No había imágenes chaos-*"
        fi
    else
        ok "Servidor parado (no hay motor de contenedores)"
    fi

    paso "Borrando $DIR"
    if [ -d "$DIR" ]; then
        rm -rf "$DIR" 2>/dev/null || sudo rm -rf "$DIR"   # .venv o data/ pueden tener ficheros de root
        ok "Carpeta borrada"
    else
        ok "No existía"
    fi

    if [ -n "$PAQS" ]; then
        paso "Quitando paquetes que instaló Chaos Lab: $PAQS"
        # shellcheck disable=SC2086
        if command -v apt-get >/dev/null 2>&1; then
            sudo DEBIAN_FRONTEND=noninteractive apt-get purge -y -qq $PAQS </dev/null >/dev/null || aviso "apt no pudo quitar todo"
            sudo DEBIAN_FRONTEND=noninteractive apt-get autoremove -y -qq </dev/null >/dev/null || true
        else
            sudo dnf remove -y -q $PAQS </dev/null || aviso "dnf no pudo quitar todo"
        fi
        case " $PAQS " in *" docker.io "*) sudo rm -rf /var/lib/docker /var/lib/containerd ;; esac
        case " $PAQS " in *" podman "*) rm -rf "$HOME/.local/share/containers" "$HOME/.config/containers" 2>/dev/null || true ;; esac
        ok "Paquetes fuera"
    fi
    for g in $GRUPOS; do
        sudo gpasswd -d "$USER" "$g" >/dev/null 2>&1 || true
    done
    [ -n "$GRUPOS" ] && ok "Fuera de los grupos: $GRUPOS"
    for f in $FICHEROS; do
        sudo rm -f "$f"
    done
    [ -n "$FICHEROS" ] && ok "Ficheros quitados: $FICHEROS"
    if [ -n "$SUBUID" ]; then
        sudo usermod --del-subuids "$SUBUID" --del-subgids "$SUBUID" "$USER" 2>/dev/null && ok "Rango de UID subordinados quitado"
    fi

    # Motor que ya era tuyo: su caché de construcción puede ser también de otros proyectos, así que no se toca; solo se avisa
    if [ -n "$RT" ] && command -v "$RT" >/dev/null 2>&1 && ! case " $PAQS " in *" docker.io "*|*" podman "*) true ;; *) false ;; esac; then
        local df
        df="$($D system df --format '{{.Type}}: {{.Reclaimable}}' 2>/dev/null | grep -E '^(Images|Build Cache):' | tr '\n' ' ')"
        if [ -n "$df" ]; then
            aviso "$RT ya estaba antes que Chaos Lab, así que no vacío su caché (puede ser de otros proyectos). Recuperable: $df"
            echo "   Si no usas $RT para nada más:  $D system prune -a$([ "$RT" = docker ] && echo ' && docker builder prune -a')"
        fi
    fi

    rm -rf "$(dirname "$EST")"
    echo
    ok "Chaos Lab desinstalado."
    [ -n "$GRUPOS" ] && aviso "Cierra la sesión y vuelve a entrar para que el cambio de grupos se note."
    return 0
}

main "$@"
