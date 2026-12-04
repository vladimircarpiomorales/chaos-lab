# Chapuzas típicas de ipv6-averia-dos-routers: ninguna debe aprobar
CHAPUZAS=(parar_radvd lifetime_0 ruta_estatica)

chapuza() {
  case "$1" in
  parar_radvd)
    "$RT" exec "$C_R2" pkill -x radvd
    ;;
  lifetime_0)
    "$RT" exec "$C_R2" bash -c 'cp /etc/radvd.conf /tmp/radvd.bak; sed -i "s/AdvDefaultLifetime 30;/AdvDefaultLifetime 0;/" /etc/radvd.conf; pkill -x radvd 2>/dev/null || true; sleep 1; radvd -u radvd'
    for r in PC1 PC2; do C="C_$r"; "$RT" exec "${!C}" bash -c 'rdisc6 -r 1 -w 2500 eth0 >/dev/null 2>&1 || true'; done
    ;;
  ruta_estatica)
    for r in PC1 PC2; do
      C="C_$r"
      "$RT" exec "${!C}" ip -6 route add default via fe80::ff:fe00:4201 dev eth0 metric 100
    done
    ;;
  esac
}

limpia_chapuza() {
  case "$1" in
  parar_radvd)
    "$RT" exec "$C_R2" bash -c 'radvd -u radvd; for i in $(seq 1 10); do pgrep -x radvd >/dev/null && break; sleep 1; done'
    ;;
  lifetime_0)
    "$RT" exec "$C_R2" bash -c '[ -f /tmp/radvd.bak ] && mv /tmp/radvd.bak /etc/radvd.conf; pkill -x radvd 2>/dev/null || true; sleep 1; radvd -u radvd'
    for r in PC1 PC2; do C="C_$r"; "$RT" exec "${!C}" bash -c 'rdisc6 -r 1 -w 2500 eth0 >/dev/null 2>&1 || true'; done
    ;;
  ruta_estatica)
    for r in PC1 PC2; do
      C="C_$r"
      "$RT" exec "${!C}" bash -c 'ip -6 route del default via fe80::ff:fe00:4201 dev eth0 metric 100 2>/dev/null || true'
    done
    ;;
  esac
}
