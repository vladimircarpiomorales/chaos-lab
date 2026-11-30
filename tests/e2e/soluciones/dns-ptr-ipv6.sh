#!/usr/bin/env bash
# Solución e2e de dns-ptr-ipv6 (pack dnslab); la ejecuta tests/e2e/dnslab_seco.sh
# Solo ns1: añadir AAAA, PTR, subir seriales y recargar
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
set -e
cd /etc/bind/zonas
sed -i '/^portal  IN  A       10.10.10.50/a\        IN  AAAA    fd00:10::50' db.corp.lab
echo '0.5.0.0.0.0.0.0.0.0.0.0.0.0.0.0     IN  PTR portal.corp.lab.' >> db.fd00-10
perl -0pi -e 's/\b(20\d{8})\b/$1+1/e' db.corp.lab db.fd00-10
rndc reload >/dev/null
SOL
