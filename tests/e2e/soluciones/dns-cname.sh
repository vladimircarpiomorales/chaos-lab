#!/usr/bin/env bash
# Solución e2e de dns-cname (pack dnslab); la ejecuta tests/e2e/dnslab_seco.sh
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
set -e
sed -i '/intranet IN  A/d' /etc/bind/zonas/db.corp.lab
rndc reload corp.lab >/dev/null
sleep 2
SOL
