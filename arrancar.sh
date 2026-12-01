#!/usr/bin/env bash
# Lanzador de Chaos Lab (Arena interactiva de incidentes Linux/Red sobre Podman).
# Uso:
#   ./arrancar.sh              -> Inicia en segundo plano (si no corre) y abre el navegador
#   ./arrancar.sh --no-abrir   -> Inicia sin abrir navegador
#   ./arrancar.sh --seguir     -> Inicia, abre el navegador y se queda en primer plano (Ctrl+C para parar).
#                                 Es el modo de Windows/WSL: si se cierra la ventana, WSL apaga Linux.
#   ./arrancar.sh --reiniciar  -> Reinicia el servidor
#   ./arrancar.sh --parar      -> Detiene servidor y limpia contenedores chaoslab-*
#   ./arrancar.sh --estado     -> Muestra estado actual
#   ./arrancar.sh --red        -> Reinicia escuchando en la IP de esta máquina (para entrar desde otro equipo; se guarda en .env)
#   ./arrancar.sh --local      -> Deshace --red: vuelve a escuchar solo en 127.0.0.1
set -euo pipefail

RAIZ="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# Configuración local opcional (no se sube): CHAOS_PORT, CHAOS_EXPORT_DIR, CHAOS_RUNTIME…
[ -f "${RAIZ}/.env" ] && set -a && . "${RAIZ}/.env" && set +a
# Idioma de los mensajes: CHAOS_LANG=es|en (del .env); si no, el del sistema
LANG_CL="${CHAOS_LANG:-}"
if [ "$LANG_CL" != es ] && [ "$LANG_CL" != en ]; then
    case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in es*) LANG_CL=es ;; *) LANG_CL=en ;; esac
fi
t() { if [ "$LANG_CL" = en ]; then printf '%s' "$2"; else printf '%s' "$1"; fi; }
# Motor de contenedores: CHAOS_RUNTIME=podman|docker, o el primero que haya (podman → docker)
RT="${CHAOS_RUNTIME:-}"
[ -z "$RT" ] && { command -v podman >/dev/null 2>&1 && RT=podman || RT=docker; }
export CHAOS_RUNTIME="$RT"
if ! command -v "$RT" >/dev/null 2>&1 && [ "${1:-}" != "--estado" ] && [ "${1:-}" != "--status" ]; then
    echo "❌ $(t "No hay Podman ni Docker. Instálalos (o usa instalar.sh, que lo pone todo):" "Neither Podman nor Docker found. Install one (or use instalar.sh, which sets everything up):")"
    echo "   curl -fsSL https://raw.githubusercontent.com/vladimircarpiomorales/chaos-lab/main/instalar.sh | bash"
    exit 1
fi
PUERTO="${CHAOS_PORT:-7820}"
HOST="${CHAOS_HOST:-127.0.0.1}"
# IP con la que esta máquina sale a la red (la de la ruta por defecto), como la verías con «ip addr»
ip_red() {
    local ip
    ip="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for (i = 1; i < NF; i++) if ($i == "src") { print $(i + 1); exit }}')"
    [ -n "$ip" ] || ip="$(hostname -I 2>/dev/null | awk '{print $1}')"
    echo "$ip"
}
# CHAOS_HOST=auto (lo pone --red): se detecta en cada arranque, así sigue valiendo aunque el DHCP cambie la IP
if [ "$HOST" = "auto" ]; then
    HOST="$(ip_red)"
    [ -n "$HOST" ] || { echo "⚠ $(t "CHAOS_HOST=auto pero no encuentro la IP de la red: escucho solo en 127.0.0.1" "CHAOS_HOST=auto but I cannot find the network IP: listening on 127.0.0.1 only")" >&2; HOST=127.0.0.1; }
fi
# Escuchando en todas las interfaces, la comprobación y el navegador van por 127.0.0.1 (0.0.0.0 no es navegable ni Host aceptado)
URL_HOST="$HOST"; case "$HOST" in 0.0.0.0|::|"[::]") URL_HOST=127.0.0.1 ;; esac
URL="http://${URL_HOST}:${PUERTO}/"
LOG_FILE="${RAIZ}/data/server.log"
mkdir -p "${RAIZ}/data"

vivo() {
    curl -sf --max-time 2 "${URL}api/health" >/dev/null 2>&1
}

parar() {
    curl -sf -X POST --max-time 4 "${URL}api/lab/stop" >/dev/null 2>&1 || true
    fuser -k "${PUERTO}/tcp" >/dev/null 2>&1 || pkill -f "chaos_lab\.server" 2>/dev/null || true
    "$RT" ps -aq --filter "name=^chaoslab-" 2>/dev/null | xargs -r "$RT" rm -f >/dev/null 2>&1 || true
    "$RT" network ls --format '{{.Name}}' 2>/dev/null | grep '^chaoslab-' | xargs -r "$RT" network rm >/dev/null 2>&1 || true
}

ACCION="${1:-}"
# --red / --local ya reinician: si vienen en cualquier posición (p. ej. «--reiniciar --red»), mandan ellos
for _arg in "$@"; do
    case "$_arg" in --red|--local) ACCION="$_arg";; esac
done
ABRIR=1
SEGUIR=0
if [ "$ACCION" = "--no-abrir" ]; then
    ABRIR=0
elif [ "$ACCION" = "--seguir" ]; then
    SEGUIR=1
elif [ "$ACCION" = "--parar" ] || [ "$ACCION" = "--stop" ]; then
    parar
    echo "⏹ $(t "Chaos Lab detenido y contenedores efímeros limpiados." "Chaos Lab stopped and ephemeral containers cleaned up.")"
    exit 0
elif [ "$ACCION" = "--estado" ] || [ "$ACCION" = "--status" ]; then
    if vivo; then
        echo "🟢 $(t "Chaos Lab activo en" "Chaos Lab running at") ${URL}"
        curl -sf "${URL}api/health" | python3 -m json.tool
    else
        echo "⚪ $(t "Chaos Lab detenido." "Chaos Lab stopped.")"
    fi
    exit 0
elif [ "$ACCION" = "--reiniciar" ] || [ "$ACCION" = "-r" ]; then
    parar
    sleep 0.4
elif [ "$ACCION" = "--red" ] || [ "$ACCION" = "--local" ]; then
    if [ "$ACCION" = "--red" ]; then
        NUEVO="$(ip_red)"
        [ -n "$NUEVO" ] || { echo "❌ $(t "No encuentro la IP de esta máquina. Ponla a mano: CHAOS_HOST=<IP> en ${RAIZ}/.env" "Cannot find this machine's IP. Set it by hand: CHAOS_HOST=<IP> in ${RAIZ}/.env")"; exit 1; }
    else
        NUEVO=127.0.0.1
    fi
    parar   # con la dirección vieja, antes de cambiarla
    sleep 0.4
    touch "${RAIZ}/.env"
    sed -i '/^CHAOS_HOST=/d' "${RAIZ}/.env"
    [ "$ACCION" = "--red" ] && echo "CHAOS_HOST=auto" >> "${RAIZ}/.env"   # auto: se vuelve a detectar en cada arranque
    HOST="$NUEVO"; URL_HOST="$HOST"; URL="http://${URL_HOST}:${PUERTO}/"
    ABRIR=0
    if [ "$ACCION" = "--red" ]; then
        echo "🌐 $(t "Chaos Lab escuchará en ${HOST}: ábrelo desde otro equipo en ${URL}" "Chaos Lab will listen on ${HOST}: open it from another machine at ${URL}")"
        echo "   ⚠ $(t "Sin contraseña: quien llegue a esa IP tiene una shell root en los contenedores. Solo en redes que controles." "No password: anyone who can reach that IP gets a root shell in the containers. Only use it on networks you control.")"
        echo "   $(t "Si la IP cambia (DHCP), basta con ./arrancar.sh --reiniciar: se detecta en cada arranque." "If the IP changes (DHCP), just run ./arrancar.sh --reiniciar: it is detected on every start.")"
        echo "   $(t "Para volver a solo local" "To go back to local only"): ./arrancar.sh --local"
    fi
fi

# Un solo arranque a la vez (p. ej. dos clics en el acceso directo de Windows): el segundo espera al primero
exec 9>"${RAIZ}/data/.arrancar.lock"
if command -v flock >/dev/null 2>&1 && ! flock -n 9; then
    echo "⏳ $(t "Chaos Lab ya se está preparando en otra ventana. Espero a que termine..." "Chaos Lab is already being prepared in another window. Waiting for it to finish...")"
    flock 9
fi

if ! vivo; then
    cd "$RAIZ"
    # Python: .venv propio si existe; si no, el del sistema si ya tiene FastAPI; si no, crear .venv (una vez, necesita internet)
    PY="python3"
    # .venv a medias (p. ej. sin python3-venv la primera vez): se borra y se rehace
    if [ -e "${RAIZ}/.venv" ] && ! "${RAIZ}/.venv/bin/python" -c "import fastapi, uvicorn, websockets" 2>/dev/null; then
        rm -rf "${RAIZ}/.venv"
    fi
    if [ -x "${RAIZ}/.venv/bin/python" ]; then
        PY="${RAIZ}/.venv/bin/python"
    elif ! python3 -c "import fastapi, uvicorn, websockets" 2>/dev/null; then
        echo "🐍 $(t "Creando entorno Python en .venv (solo la primera vez)..." "Creating Python environment in .venv (first time only)...")"
        if ! { python3 -m venv "${RAIZ}/.venv" && "${RAIZ}/.venv/bin/pip" install -q -r "${RAIZ}/requirements.txt"; }; then
            rm -rf "${RAIZ}/.venv"
            echo "❌ $(t "No se pudo preparar .venv. En Debian/Ubuntu: sudo apt install python3-venv (o usa instalar.sh, que lo pone todo)." "Could not set up .venv. On Debian/Ubuntu: sudo apt install python3-venv (or use instalar.sh, which sets everything up).")"
            exit 1
        fi
        PY="${RAIZ}/.venv/bin/python"
    fi
    # Primera vez: las imágenes propias (herramientas de serie, sin apt al desplegar). Necesita internet una vez.
    # Primero se intentan descargar ya hechas de GHCR (las publica el CI en cada release); si no están, se construyen.
    # CHAOS_CONSTRUIR=1 obliga a construirlas aquí. Las parejas ldap-* y dnslab-* comparten claves generadas al
    # construir: se descargan o se construyen siempre las dos juntas, nunca una de cada origen.
    GHCR="${CHAOS_GHCR:-ghcr.io/vladimircarpiomorales}"
    ver_img() { cat "${RAIZ}/images/$1/VERSION" 2>/dev/null || echo 1; }
    for grupo in debian rocky nginx redis lpic-debian lpic-fedora "ldap-srv ldap-cli" redes "dnslab-deb dnslab-rocky" arranque vm; do
        falta=0
        for img in $grupo; do
            "$RT" image inspect "localhost/chaos-${img}:$(ver_img "$img")" >/dev/null 2>&1 || falta=1
        done
        [ "$falta" = 1 ] || continue
        bajado=0
        if [ "${CHAOS_CONSTRUIR:-0}" != 1 ]; then
            bajado=1
            for img in $grupo; do
                v="$(ver_img "$img")"
                echo "⬇ $(t "Descargando imagen chaos-${img} (solo la primera vez)..." "Downloading image chaos-${img} (first time only)...")"
                if "$RT" pull "${GHCR}/chaos-${img}:${v}" >> "$LOG_FILE" 2>&1 \
                   && "$RT" tag "${GHCR}/chaos-${img}:${v}" "localhost/chaos-${img}:${v}"; then
                    "$RT" rmi "${GHCR}/chaos-${img}:${v}" >/dev/null 2>&1 || true   # solo quita el nombre, las capas siguen
                else
                    bajado=0; break
                fi
            done
        fi
        if [ "$bajado" = 0 ]; then
            echo "🧱 $(t "Construyendo imagen ${grupo// / + } (solo la primera vez)..." "Building image ${grupo// / + } (first time only)...")"
            "${RAIZ}/images/construir.sh" ${grupo%% *} >> "$LOG_FILE" 2>&1 \
                || echo "⚠ $(t "No se pudo construir ${grupo}: se usará la imagen oficial (ver ${LOG_FILE})" "Could not build ${grupo}: the official image will be used (see ${LOG_FILE})")"
        fi
    done
    setsid nohup env PYTHONPATH="$RAIZ" CHAOS_HOST="$HOST" CHAOS_PORT="$PUERTO" \
        "$PY" -m chaos_lab.server 9>&- >> "$LOG_FILE" 2>&1 < /dev/null &   # 9>&-: el servidor no hereda el cerrojo
    for _ in $(seq 1 40); do
        vivo && break
        sleep 0.2
    done
fi

command -v flock >/dev/null 2>&1 && flock -u 9   # el servidor ya está: que otra ventana pueda seguir
if vivo; then
    echo "⚡ $(t "Chaos Lab disponible en" "Chaos Lab available at") ${URL}"
    if [ "$ABRIR" -eq 1 ]; then
        if grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null && command -v explorer.exe >/dev/null 2>&1; then
            explorer.exe "${URL}?lang=${LANG_CL}" >/dev/null 2>&1 || true   # WSL: navegador de Windows (explorer.exe devuelve 1 aunque abra)
        elif command -v xdg-open >/dev/null 2>&1; then
            xdg-open "${URL}?lang=${LANG_CL}" >/dev/null 2>&1 &
        fi
    fi
    if [ "$SEGUIR" -eq 1 ]; then
        trap 'echo; parar; echo "⏹ $(t "Chaos Lab detenido." "Chaos Lab stopped.")"; exit 0' INT TERM HUP
        echo "   $(t "Deja esta ventana abierta mientras practiques. Ctrl+C para parar Chaos Lab." "Keep this window open while you practice. Press Ctrl+C to stop Chaos Lab.")"
        tail -n 0 -F "$LOG_FILE" & wait $!
    fi
else
    echo "❌ $(t "No pudo arrancar Chaos Lab. Revisa ${LOG_FILE}" "Chaos Lab could not start. Check ${LOG_FILE}")" >&2
    exit 1
fi
