#!/usr/bin/env bash
# Instalador de Chaos Lab para Linux (y para Ubuntu dentro de WSL2 en Windows).
# Pone lo que falte (git, Python con venv, Podman o Docker), descarga Chaos Lab en ~/chaos-lab y lo arranca.
# Uso:   curl -fsSL https://raw.githubusercontent.com/vladimircarpiomorales/chaos-lab/main/instalar.sh | bash
# Otra carpeta: CHAOS_DIR=/ruta  ·  otra rama: CHAOS_RAMA=rama  ·  --windows: lo usa instalar-windows.ps1 (no arranca al final, lo hace el acceso directo)
# Distribuciones: Debian/Ubuntu y derivadas (apt), Fedora/RHEL/Rocky/Alma (dnf).
# Motor: si ya tienes Podman o Docker, usa ese. Si no: Docker en Ubuntu (probado en 24.04), Podman en el resto.
# Salida 42: WSL sin systemd; ya se ha activado en /etc/wsl.conf y hay que reiniciar la distro (wsl --terminate) y repetir.
set -euo pipefail

main() {   # todo dentro de una función: con «curl | bash» bash lee el script entero antes de ejecutar nada
    local REPO=https://github.com/vladimircarpiomorales/chaos-lab.git
    local RAMA="${CHAOS_RAMA:-main}"
    local DIR="${CHAOS_DIR:-$HOME/chaos-lab}"
    local WIN=0; [ "${1:-}" = "--windows" ] && WIN=1
    local SG=""   # «sg docker» si el grupo docker aún no vale en esta sesión
    local RELOGIN=0
    # Idioma de los mensajes: CHAOS_LANG=es|en; si no, se pregunta (por defecto, el del sistema)
    local LANG_CL="${CHAOS_LANG:-}"
    if [ "$LANG_CL" != es ] && [ "$LANG_CL" != en ]; then
        local def=en r=""
        case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in es*) def=es ;; esac
        if { : </dev/tty; } 2>/dev/null; then
            printf 'Idioma / Language:\n  1) Español\n  2) English\nElige / Choose [%s]: ' "$([ "$def" = es ] && echo 1 || echo 2)"
            read -r r </dev/tty || true
            case "$r" in 1) def=es ;; 2) def=en ;; esac
        fi
        LANG_CL="$def"
    fi
    t() { if [ "$LANG_CL" = en ]; then printf '%s' "$2"; else printf '%s' "$1"; fi; }
    # Lo que instala este script queda apuntado aquí; desinstalar.sh solo quita eso (no lo que ya tenías)
    local EST="${XDG_STATE_HOME:-$HOME/.local/state}/chaos-lab/instalado"

    paso()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
    ok()    { printf '\033[1;32m✔ %s\033[0m\n' "$*"; }
    aviso() { printf '\033[1;33m⚠ %s\033[0m\n' "$*"; }
    muere() { printf '\033[1;31m✘ %s\033[0m\n' "$*" >&2; exit 1; }
    en_wsl() { grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null; }
    apunta() { mkdir -p "$(dirname "$EST")"; grep -qxF "$1" "$EST" 2>/dev/null || echo "$1" >> "$EST"; }

    [ "$(id -u)" -ne 0 ] || muere "$(t "Ejecútalo con tu usuario normal, no como root (pedirá la contraseña de sudo cuando haga falta)." "Run it as your normal user, not as root (it will ask for your sudo password when needed).")"
    command -v sudo >/dev/null 2>&1 || muere "$(t "Falta sudo. Instálalo (como root: apt install sudo) y añade tu usuario al grupo sudo." "sudo is missing. Install it (as root: apt install sudo) and add your user to the sudo group.")"
    [ -r /etc/os-release ] || muere "$(t "No encuentro /etc/os-release: distribución desconocida." "Cannot find /etc/os-release: unknown distribution.")"
    # shellcheck disable=SC1091
    . /etc/os-release
    local PM
    case " ${ID:-} ${ID_LIKE:-} " in
        *" debian "*|*" ubuntu "*) PM=apt ;;
        *" fedora "*|*" rhel "*|*" centos "*) PM=dnf ;;
        *) muere "$(t "El instalador no conoce ${PRETTY_NAME:-esta distribución}. Sigue los pasos a mano del README." "The installer does not support ${PRETTY_NAME:-this distribution}. Follow the manual steps in the README.")" ;;
    esac

    paso "$(t "Chaos Lab · instalador" "Chaos Lab · installer") ($PRETTY_NAME$(en_wsl && t ' en WSL' ' in WSL'))"
    echo "$(t "Te pedirá la contraseña de sudo para instalar paquetes." "It will ask for your sudo password to install packages.")"
    sudo -n true 2>/dev/null || { sudo -v </dev/tty; } 2>/dev/null || muere "$(t "Sin sudo no puedo instalar los paquetes." "Without sudo I cannot install the packages.")"

    paso "$(t "Paquetes base: git, curl, Python con venv" "Base packages: git, curl, Python with venv")"
    if [ "$PM" = apt ]; then
        sudo apt-get update -qq </dev/null
        sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq git curl ca-certificates python3 python3-venv psmisc </dev/null >/dev/null   # sin la salida de dpkg/dnf; los errores salen por stderr
    else
        sudo dnf install -y -q git curl ca-certificates python3 psmisc util-linux </dev/null >/dev/null   # sin la salida de dpkg/dnf; los errores salen por stderr
    fi
    python3 -c 'import sys; sys.exit(sys.version_info < (3, 11))' \
        || muere "$(t "Chaos Lab necesita Python 3.11 o más nuevo y aquí hay $(python3 -V 2>&1). Actualiza la distribución." "Chaos Lab needs Python 3.11 or newer and this system has $(python3 -V 2>&1). Upgrade the distribution.")"
    ok "$(git --version), $(python3 -V)"

    paso "$(t "Motor de contenedores" "Container engine")"
    local RT=""
    if command -v podman >/dev/null 2>&1; then RT=podman
    elif command -v docker >/dev/null 2>&1; then RT=docker
    elif [ "${ID:-}" = ubuntu ]; then RT=docker
    else RT=podman
    fi

    if [ "$RT" = docker ]; then
        if en_wsl && [ ! -d /run/systemd/system ]; then
            # Docker necesita systemd; en WSL se activa en /etc/wsl.conf y vale tras reiniciar la distro
            if ! grep -qs '^[[:space:]]*systemd[[:space:]]*=[[:space:]]*true' /etc/wsl.conf; then
                if grep -qs '^\[boot\]' /etc/wsl.conf; then
                    sudo sed -i '/^\[boot\]/a systemd=true' /etc/wsl.conf
                else
                    printf '\n[boot]\nsystemd=true\n' | sudo tee -a /etc/wsl.conf >/dev/null
                fi
            fi
            aviso "$(t "He activado systemd en WSL. Hay que reiniciar Ubuntu: en PowerShell «wsl --terminate ${WSL_DISTRO_NAME:-Ubuntu-24.04}» y vuelve a lanzar el instalador." "I enabled systemd in WSL. Ubuntu must be restarted: in PowerShell run «wsl --terminate ${WSL_DISTRO_NAME:-Ubuntu-24.04}» and run the installer again.")"
            exit 42
        fi
        if ! command -v docker >/dev/null 2>&1; then
            sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq docker.io docker-buildx </dev/null >/dev/null   # sin la salida de dpkg/dnf; los errores salen por stderr
            apunta "paquete=docker.io"; apunta "paquete=docker-buildx"
        fi
        sudo systemctl enable --now docker >/dev/null 2>&1 || true
        if ! id -nG "$USER" | tr ' ' '\n' | grep -qx docker; then
            sudo usermod -aG docker "$USER"
            apunta "grupo=docker"
            RELOGIN=1
        fi
        docker info >/dev/null 2>&1 || { SG="sg docker -c"; RELOGIN=1; }
        ok "$(docker --version)"
    else
        if ! command -v podman >/dev/null 2>&1; then
            if [ "$PM" = apt ]; then
                sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq podman </dev/null >/dev/null   # sin la salida de dpkg/dnf; los errores salen por stderr
            else
                sudo dnf install -y -q podman </dev/null >/dev/null   # sin la salida de dpkg/dnf; los errores salen por stderr
            fi
            apunta "paquete=podman"
        fi
        # Podman sin root necesita rangos de UID/GID propios
        if ! grep -qs "^$USER:" /etc/subuid; then
            # primer hueco libre tras los rangos que ya existan (no pisar los de otro usuario)
            local ini
            ini=$(cat /etc/subuid /etc/subgid 2>/dev/null | awk -F: 'BEGIN{m=100000} {e=$2+$3; if (e>m) m=e} END{print m}')
            sudo usermod --add-subuids "$ini-$((ini + 65535))" --add-subgids "$ini-$((ini + 65535))" "$USER"
            apunta "subuid=$ini-$((ini + 65535))"
            podman system migrate >/dev/null 2>&1 || true
        fi
        ok "$(podman --version)"
    fi
    if [ "$RT" = podman ] && command -v docker >/dev/null 2>&1; then
        aviso "$(t "Tienes Podman y Docker: uso Podman. Para usar Docker pon CHAOS_RUNTIME=docker en $DIR/.env" "You have both Podman and Docker: using Podman. To use Docker, set CHAOS_RUNTIME=docker in $DIR/.env")"
    fi

    paso "$(t "Extras para algunos labs" "Extras for some labs")"
    if [ -e /dev/kvm ]; then
        if getent group kvm >/dev/null && ! id -nG "$USER" | tr ' ' '\n' | grep -qx kvm; then
            sudo usermod -aG kvm "$USER"
            apunta "grupo=kvm"
            RELOGIN=1
        fi
        ok "$(t "KVM disponible: el pack de arranque (QEMU) irá rápido" "KVM available: the boot pack (QEMU) will run fast")"
    else
        aviso "$(t "No hay /dev/kvm: el pack de arranque funcionará, pero más lento (QEMU sin aceleración)." "No /dev/kvm: the boot pack will work, but slower (QEMU without acceleration).")"
    fi
    if sudo modprobe 8021q 2>/dev/null; then
        if [ -d /etc/modules-load.d ] && [ ! -e /etc/modules-load.d/8021q.conf ]; then
            echo 8021q | sudo tee /etc/modules-load.d/8021q.conf >/dev/null
            apunta "fichero=/etc/modules-load.d/8021q.conf"
        fi
        ok "$(t "Módulo 8021q cargado (lab de VLAN)" "8021q module loaded (VLAN lab)")"
    else
        aviso "$(t "No se pudo cargar el módulo 8021q: el lab de VLAN no funcionará aquí. El resto, sí." "Could not load the 8021q module: the VLAN lab will not work here. The rest will.")"
    fi

    paso "$(t "Descargando Chaos Lab en $DIR" "Downloading Chaos Lab to $DIR")"
    if [ -d "$DIR/.git" ]; then
        { git -C "$DIR" fetch -q origin "$RAMA" && git -C "$DIR" checkout -q "$RAMA" && git -C "$DIR" merge -q --ff-only "origin/$RAMA"; } </dev/null 2>/dev/null \
            || aviso "$(t "No pude actualizar $DIR (¿cambios locales?). Sigo con lo que hay." "Could not update $DIR (local changes?). Continuing with what is there.")"
    elif [ -e "$DIR" ]; then
        muere "$(t "$DIR ya existe y no es Chaos Lab. Bórralo o elige otra carpeta con CHAOS_DIR=/ruta." "$DIR already exists and is not Chaos Lab. Delete it or pick another folder with CHAOS_DIR=/path.")"
    else
        git clone -q -b "$RAMA" "$REPO" "$DIR" </dev/null
    fi
    ok "$(t "Código en $DIR" "Code in $DIR")"
    touch "$DIR/.env"; sed -i '/^CHAOS_LANG=/d' "$DIR/.env"; echo "CHAOS_LANG=$LANG_CL" >> "$DIR/.env"
    apunta "runtime=$RT"; apunta "dir=$DIR"

    if [ "$WIN" -eq 1 ]; then
        ok "$(t "Instalación terminada dentro de Ubuntu." "Installation finished inside Ubuntu.")"
        return 0
    fi

    paso "$(t "Primer arranque: prepara Python y descarga las imágenes (la primera vez tarda un rato, ~3,5 GB)" "First start: sets up Python and downloads the images (the first time takes a while, ~3.5 GB)")"
    if [ -n "$SG" ]; then
        CHAOS_RUNTIME="$RT" CHAOS_DIR_ARR="$DIR" sg docker -c '"$CHAOS_DIR_ARR/arrancar.sh"' </dev/null   # sg conserva el entorno
    else
        CHAOS_RUNTIME=$RT "$DIR/arrancar.sh" </dev/null
    fi

    echo
    ok "$(t "Listo. Abre http://127.0.0.1:7820/ en el navegador." "Done. Open http://127.0.0.1:7820/ in your browser.")"
    echo "   $(t "Arrancar otro día" "Start another day"):  $DIR/arrancar.sh      ·  $(t "Parar" "Stop"):  $DIR/arrancar.sh --parar"
    if [ "$RELOGIN" -eq 1 ]; then
        aviso "$(t "Tu sesión aún no tiene los grupos docker/kvm activos. Cierra la sesión y vuelve a entrar para que arrancar.sh y docker funcionen sin sudo." "Your session does not have the docker/kvm groups active yet. Log out and back in so arrancar.sh and docker work without sudo.")"
    fi
}

main "$@"
