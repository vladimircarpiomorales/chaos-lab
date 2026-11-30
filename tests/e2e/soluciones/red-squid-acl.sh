#!/usr/bin/env bash
# Solución e2e de red-squid-acl (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh

"$RT" exec -i "$C_SQ" bash -s <<'SOL'
set -e
cat > /etc/squid/conf.d/lab.conf <<'FIN'
acl red_lab src 10.24.1.0/24
acl prohibidos dstdomain sitiomalo.lab
http_access deny prohibidos
http_access allow red_lab
FIN

mkdir -p /run/squid
chown proxy:proxy /run/squid 2>/dev/null || true
squid
sleep 2
SOL
