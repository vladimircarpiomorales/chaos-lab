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
# Motor de contenedores: CHAOS_RUNTIME=podman|docker, o el primero que haya (podman → docker)
RT="${CHAOS_RUNTIME:-}"
[ -z "$RT" ] && { command -v podman >/dev/null 2>&1 && RT=podman || RT=docker; }
export CHAOS_RUNTIME="$RT"
if ! command -v "$RT" >/dev/null 2>&1 && [ "${1:-}" != "--estado" ] && [ "${1:-}" != "--status" ]; then
    echo "❌ No hay Podman ni Docker. Instálalos (o usa instalar.sh, que lo pone todo):"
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
    [ -n "$HOST" ] || { echo "⚠ CHAOS_HOST=auto pero no encuentro la IP de la red: escucho solo en 127.0.0.1" >&2; HOST=127.0.0.1; }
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
ABRIR=1
SEGUIR=0
if [ "$ACCION" = "--no-abrir" ]; then
    ABRIR=0
elif [ "$ACCION" = "--seguir" ]; then
    SEGUIR=1
elif [ "$ACCION" = "--parar" ] || [ "$ACCION" = "--stop" ]; then
    parar
    echo "⏹ Chaos Lab detenido y contenedores efímeros limpiados."
    exit 0
elif [ "$ACCION" = "--estado" ] || [ "$ACCION" = "--status" ]; then
    if vivo; then
        echo "🟢 Chaos Lab activo en ${URL}"
        curl -sf "${URL}api/health" | python3 -m json.tool
    else
        echo "⚪ Chaos Lab detenido."
    fi
    exit 0
elif [ "$ACCION" = "--reiniciar" ] || [ "$ACCION" = "-r" ]; then
    parar
    sleep 0.4
elif [ "$ACCION" = "--red" ] || [ "$ACCION" = "--local" ]; then
    if [ "$ACCION" = "--red" ]; then
        NUEVO="$(ip_red)"
        [ -n "$NUEVO" ] || { echo "❌ No encuentro la IP de esta máquina. Ponla a mano: CHAOS_HOST=<IP> en ${RAIZ}/.env"; exit 1; }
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
        echo "🌐 Chaos Lab escuchará en ${HOST}: ábrelo desde otro equipo en ${URL}"
        echo "   ⚠ Sin contraseña: quien llegue a esa IP tiene una shell root en los contenedores. Solo en redes que controles."
        echo "   Si la IP cambia (DHCP), basta con ./arrancar.sh --reiniciar: se detecta en cada arranque."
        echo "   Para volver a solo local: ./arrancar.sh --local"
    fi
fi

# Un solo arranque a la vez (p. ej. dos clics en el acceso directo de Windows): el segundo espera al primero
exec 9>"${RAIZ}/data/.arrancar.lock"
if command -v flock >/dev/null 2>&1 && ! flock -n 9; then
    echo "⏳ Chaos Lab ya se está preparando en otra ventana. Espero a que termine..."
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
        echo "🐍 Creando entorno Python en .venv (solo la primera vez)..."
        if ! { python3 -m venv "${RAIZ}/.venv" && "${RAIZ}/.venv/bin/pip" install -q -r "${RAIZ}/requirements.txt"; }; then
            rm -rf "${RAIZ}/.venv"
            echo "❌ No se pudo preparar .venv. En Debian/Ubuntu: sudo apt install python3-venv (o usa instalar.sh, que lo pone todo)."
            exit 1
        fi
        PY="${RAIZ}/.venv/bin/python"
    fi
    # Primera vez: construir las imágenes propias (herramientas de serie, sin apt al desplegar). Necesita internet una vez.
    for img in debian rocky nginx redis lpic-debian lpic-fedora ldap-srv ldap-cli redes dnslab-deb dnslab-rocky arranque; do
        ver="$(cat "${RAIZ}/images/${img}/VERSION" 2>/dev/null || echo 1)"
        if ! "$RT" image inspect "localhost/chaos-${img}:${ver}" >/dev/null 2>&1; then
            echo "🧱 Construyendo imagen chaos-${img} (solo la primera vez)..."
            "${RAIZ}/images/construir.sh" "$img" >> "$LOG_FILE" 2>&1 \
                || echo "⚠ No se pudo construir chaos-${img}: se usará la imagen oficial (ver ${LOG_FILE})"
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
    echo "⚡ Chaos Lab disponible en ${URL}"
    if [ "$ABRIR" -eq 1 ]; then
        if grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null && command -v explorer.exe >/dev/null 2>&1; then
            explorer.exe "$URL" >/dev/null 2>&1 || true   # WSL: navegador de Windows (explorer.exe devuelve 1 aunque abra)
        elif command -v xdg-open >/dev/null 2>&1; then
            xdg-open "$URL" >/dev/null 2>&1 &
        fi
    fi
    if [ "$SEGUIR" -eq 1 ]; then
        trap 'echo; parar; echo "⏹ Chaos Lab detenido."; exit 0' INT TERM HUP
        echo "   Deja esta ventana abierta mientras practiques. Ctrl+C para parar Chaos Lab."
        tail -n 0 -F "$LOG_FILE" & wait $!
    fi
else
    echo "❌ No pudo arrancar Chaos Lab. Revisa ${LOG_FILE}" >&2
    exit 1
fi
