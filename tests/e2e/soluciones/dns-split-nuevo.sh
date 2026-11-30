#!/usr/bin/env bash
# Solución e2e de dns-split-nuevo (pack dnslab); la ejecuta tests/e2e/dnslab_seco.sh
# Solo ns1: añadir tienda en las dos vistas, subir seriales y recargar (ns2 se entera por NOTIFY)
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
set -e
cd /etc/bind/zonas
echo 'tienda  IN  A       10.10.10.70' >> db.corp.lab
echo 'tienda  IN  A       203.0.113.70' >> db.corp.lab.externa
perl -0pi -e 's/\b(20\d{8})\b/$1+1/e' db.corp.lab db.corp.lab.externa
rndc reload >/dev/null
SOL
