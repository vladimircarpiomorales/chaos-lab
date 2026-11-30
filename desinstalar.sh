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
    # Idioma de los mensajes: CHAOS_LANG=es|en; si no, se pregunta (por defecto, el del sistema)
    local LANG_CL="${CHAOS_LANG:-}"
    if [ "$LANG_CL" != es ] && [ "$LANG_CL" != en ]; then
        local def=en lr=""
        case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in es*) def=es ;; esac
        if { : </dev/tty; } 2>/dev/null; then
            printf 'Idioma / Language:\n  1) Español\n  2) English\nElige / Choose [%s]: ' "$([ "$def" = es ] && echo 1 || echo 2)"
            read -r lr </dev/tty || true
            case "$lr" in 1) def=es ;; 2) def=en ;; esac
        fi
        LANG_CL="$def"
    fi
    t() { if [ "$LANG_CL" = en ]; then printf '%s' "$2"; else printf '%s' "$1"; fi; }

    paso()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
    ok()    { printf '\033[1;32m✔ %s\033[0m\n' "$*"; }
    aviso() { printf '\033[1;33m⚠ %s\033[0m\n' "$*"; }
    muere() { printf '\033[1;31m✘ %s\033[0m\n' "$*" >&2; exit 1; }
    valores() { grep "^$1=" "$EST" 2>/dev/null | cut -d= -f2- || true; }

    [ "$(id -u)" -ne 0 ] || muere "$(t "Ejecútalo con tu usuario normal, no como root." "Run it as your normal user, not as root.")"

    local DIR RT
    DIR="${CHAOS_DIR:-$(valores dir | tail -1)}"; DIR="${DIR:-$HOME/chaos-lab}"
    RT="$(valores runtime | tail -1)"
    if [ -z "$RT" ]; then
        if command -v podman >/dev/null 2>&1; then RT=podman; elif command -v docker >/dev/null 2>&1; then RT=docker; fi
    fi
    local PAQS GRUPOS FICHEROS
    PAQS="$(valores paquete | tr '\n' ' ')"; GRUPOS="$(valores grupo | tr '\n' ' ')"; FICHEROS="$(valores fichero | tr '\n' ' ')"
    local SUBUID; SUBUID="$(valores subuid | tail -1)"

    paso "$(t "Chaos Lab · desinstalador" "Chaos Lab · uninstaller")"
    echo "$(t "Se va a quitar:" "This will remove:")"
    echo "  • $(t "el servidor de Chaos Lab y sus contenedores y redes (chaoslab-*)" "the Chaos Lab server and its containers and networks (chaoslab-*)")"
    [ -n "$RT" ] && echo "  • $(t "las imágenes chaos-* de $RT (unos 3,5 GB)" "the chaos-* images from $RT (about 3.5 GB)")"
    [ -d "$DIR" ] && echo "  • $(t "la carpeta $DIR (incluidos tus .env y data/: exporta antes tu progreso si lo quieres guardar)" "the folder $DIR (including your .env and data/: export your progress first if you want to keep it)")"
    [ -n "$PAQS" ] && echo "  • $(t "paquetes que instaló Chaos Lab: $PAQS (y sus datos: imágenes, contenedores y cachés de ese motor)" "packages installed by Chaos Lab: $PAQS (and their data: images, containers and caches of that engine)")"
    [ -n "$GRUPOS" ] && echo "  • $(t "tu usuario sale de los grupos que añadió: $GRUPOS" "your user leaves the groups it added: $GRUPOS")"
    [ -n "$FICHEROS" ] && echo "  • $(t "ficheros de sistema que creó: $FICHEROS" "system files it created: $FICHEROS")"
    [ -n "$SUBUID" ] && echo "  • $(t "el rango de UID subordinados que te asignó ($SUBUID)" "the subordinate UID range it assigned to you ($SUBUID)")"
    [ -f "$EST" ] || aviso "$(t "No encuentro el registro de instalación: solo quito Chaos Lab (Docker/Podman y paquetes se quedan)." "Cannot find the install record: I only remove Chaos Lab (Docker/Podman and packages stay).")"
    if [ "$SI" -ne 1 ]; then
        local r=""
        printf '\n%s' "$(t "¿Seguro? Escribe «si» para continuar: " "Are you sure? Type \"yes\" to continue: ")"
        read -r r </dev/tty || true
        if [ "$LANG_CL" = en ]; then
            [ "$r" = "yes" ] || [ "$r" = "y" ] || [ "$r" = "si" ] || [ "$r" = "sí" ] || { echo "Cancelled. Nothing was touched."; exit 0; }
        else
            [ "$r" = "si" ] || [ "$r" = "sí" ] || { echo "Cancelado. No se ha tocado nada."; exit 0; }
        fi
    fi
    if [ -n "$PAQS$GRUPOS$FICHEROS$SUBUID" ]; then
        sudo -n true 2>/dev/null || { sudo -v </dev/tty; } 2>/dev/null || muere "$(t "Hace falta sudo para quitar paquetes y grupos." "sudo is required to remove packages and groups.")"
    fi

    # Motor: si el grupo docker aún no vale en esta sesión, con sudo
    local D="$RT"
    if [ "$RT" = docker ] && ! docker info >/dev/null 2>&1; then
        D="sudo docker"
        sudo -n true 2>/dev/null || { sudo -v </dev/tty; } 2>/dev/null || muere "$(t "Hace falta sudo para limpiar Docker (tu sesión aún no está en el grupo docker)." "sudo is required to clean up Docker (your session is not in the docker group yet).")"
    fi

    paso "$(t "Parando Chaos Lab" "Stopping Chaos Lab")"
    if [ -x "$DIR/arrancar.sh" ]; then
        CHAOS_RUNTIME="${RT:-podman}" "$DIR/arrancar.sh" --parar </dev/null >/dev/null 2>&1 || true
    fi
    pkill -f "chaos_lab\.server" 2>/dev/null || true
    if [ -n "$RT" ] && command -v "$RT" >/dev/null 2>&1; then
        $D ps -aq --filter "name=^chaoslab-" 2>/dev/null | xargs -r $D rm -f >/dev/null 2>&1 || true
        $D network ls --format '{{.Name}}' 2>/dev/null | grep '^chaoslab-' | xargs -r $D network rm >/dev/null 2>&1 || true
        ok "$(t "Servidor, contenedores y redes fuera" "Server, containers and networks removed")"

        paso "$(t "Borrando imágenes chaos-*" "Deleting chaos-* images")"
        local imgs
        imgs="$($D images --format '{{.Repository}}:{{.Tag}}' 2>/dev/null | grep -E '^(localhost/)?chaos-' || true)"
        if [ -n "$imgs" ]; then
            # shellcheck disable=SC2086
            $D rmi -f $imgs >/dev/null 2>&1 || true
            ok "$(t "$(echo "$imgs" | wc -l) imágenes borradas" "$(echo "$imgs" | wc -l) images deleted")"
        else
            ok "$(t "No había imágenes chaos-*" "There were no chaos-* images")"
        fi
    else
        ok "$(t "Servidor parado (no hay motor de contenedores)" "Server stopped (no container engine)")"
    fi

    paso "$(t "Borrando $DIR" "Deleting $DIR")"
    if [ -d "$DIR" ]; then
        rm -rf "$DIR" 2>/dev/null || sudo rm -rf "$DIR"   # .venv o data/ pueden tener ficheros de root
        ok "$(t "Carpeta borrada" "Folder deleted")"
    else
        ok "$(t "No existía" "It did not exist")"
    fi

    if [ -n "$PAQS" ]; then
        paso "$(t "Quitando paquetes que instaló Chaos Lab: $PAQS" "Removing packages installed by Chaos Lab: $PAQS")"
        # shellcheck disable=SC2086
        if command -v apt-get >/dev/null 2>&1; then
            sudo DEBIAN_FRONTEND=noninteractive apt-get purge -y -qq $PAQS </dev/null >/dev/null || aviso "$(t "apt no pudo quitar todo" "apt could not remove everything")"
            sudo DEBIAN_FRONTEND=noninteractive apt-get autoremove -y -qq </dev/null >/dev/null || true
        else
            sudo dnf remove -y -q $PAQS </dev/null || aviso "$(t "dnf no pudo quitar todo" "dnf could not remove everything")"
        fi
        case " $PAQS " in *" docker.io "*) sudo rm -rf /var/lib/docker /var/lib/containerd ;; esac
        case " $PAQS " in *" podman "*) rm -rf "$HOME/.local/share/containers" "$HOME/.config/containers" 2>/dev/null || true ;; esac
        ok "$(t "Paquetes fuera" "Packages removed")"
    fi
    for g in $GRUPOS; do
        sudo gpasswd -d "$USER" "$g" >/dev/null 2>&1 || true
    done
    [ -n "$GRUPOS" ] && ok "$(t "Fuera de los grupos: $GRUPOS" "Removed from groups: $GRUPOS")"
    for f in $FICHEROS; do
        sudo rm -f "$f"
    done
    [ -n "$FICHEROS" ] && ok "$(t "Ficheros quitados: $FICHEROS" "Files removed: $FICHEROS")"
    if [ -n "$SUBUID" ]; then
        sudo usermod --del-subuids "$SUBUID" --del-subgids "$SUBUID" "$USER" 2>/dev/null && ok "$(t "Rango de UID subordinados quitado" "Subordinate UID range removed")"
    fi

    # Motor que ya era tuyo: su caché de construcción puede ser también de otros proyectos, así que no se toca; solo se avisa
    if [ -n "$RT" ] && command -v "$RT" >/dev/null 2>&1 && ! case " $PAQS " in *" docker.io "*|*" podman "*) true ;; *) false ;; esac; then
        local df
        df="$($D system df --format '{{.Type}}: {{.Reclaimable}}' 2>/dev/null | grep -E '^(Images|Build Cache):' | tr '\n' ' ')"
        if [ -n "$df" ]; then
            aviso "$(t "$RT ya estaba antes que Chaos Lab, así que no vacío su caché (puede ser de otros proyectos). Recuperable: $df" "$RT was already installed before Chaos Lab, so I am not emptying its cache (it may belong to other projects). Reclaimable: $df")"
            echo "   $(t "Si no usas $RT para nada más" "If you do not use $RT for anything else"):  $D system prune -a$([ "$RT" = docker ] && echo ' && docker builder prune -a')"
        fi
    fi

    rm -rf "$(dirname "$EST")"
    echo
    ok "$(t "Chaos Lab desinstalado." "Chaos Lab uninstalled.")"
    [ -n "$GRUPOS" ] && aviso "$(t "Cierra la sesión y vuelve a entrar para que el cambio de grupos se note." "Log out and back in for the group changes to take effect.")"
    return 0
}

main "$@"
