#!/usr/bin/env bash
# Solución e2e de red-squid-orden (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh

"$RT" exec -i "$C_SQ" bash -s <<'SOL'
set -e
cat > /etc/squid/conf.d/lab.conf <<'EOF'
visible_hostname sq
pid_filename /run/squid/squid.pid
acl red_lab src 10.32.1.0/24
acl prohibidos dstdomain sitiomalo.lab
http_access deny prohibidos
http_access allow red_lab
EOF
squid -k reconfigure
sleep 2
SOL
