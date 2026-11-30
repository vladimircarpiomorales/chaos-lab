#!/usr/bin/env bash
# Solución e2e de dns-no-arranca (pack dnslab); la ejecuta tests/e2e/dnslab_seco.sh
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
set -e
sed -i 's|file "/etc/bind/zonas/db.10.10.10"|file "/etc/bind/zonas/db.10.10.10";|' /etc/bind/named.conf.local
named-svc start
SOL
