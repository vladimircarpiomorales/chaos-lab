#!/usr/bin/env bash
# Solución e2e de dns-serial-olvidado (pack dnslab); la ejecuta tests/e2e/dnslab_seco.sh
# Solo ns1: subir el serial del SOA en una unidad y recargar la zona (el NOTIFY hace el resto)
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
set -e
perl -0pi -e 's/\b(20\d{8})\b/$1+1/e' /etc/bind/zonas/db.corp.lab
named-checkzone corp.lab /etc/bind/zonas/db.corp.lab >/dev/null
rndc reload corp.lab >/dev/null
sleep 3
SOL
