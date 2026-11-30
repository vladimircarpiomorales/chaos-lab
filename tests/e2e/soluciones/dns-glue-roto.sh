#!/usr/bin/env bash
# Solución e2e de dns-glue-roto (pack dnslab); la ejecuta tests/e2e/dnslab_seco.sh
# Solo ns1: añadir el glue que falta, subir serial y recargar la zona corp.lab
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
set -e
echo 'ns1.dev     IN  A   172.16.20.20' >> /etc/bind/zonas/db.corp.lab
perl -0pi -e 's/\b(20\d{8})\b/$1+1/e' /etc/bind/zonas/db.corp.lab
rndc reload corp.lab >/dev/null
SOL
