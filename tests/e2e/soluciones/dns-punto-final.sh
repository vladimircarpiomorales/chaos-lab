#!/usr/bin/env bash
# Solución e2e de dns-punto-final (pack dnslab); la ejecuta tests/e2e/dnslab_seco.sh
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
set -e
sed -i 's/IN  MX  10  correo.corp.lab$/IN  MX  10  correo.corp.lab./' /etc/bind/zonas/db.corp.lab
perl -0pi -e 's/\b(20\d{8})\b/$1+1/e' /etc/bind/zonas/db.corp.lab
named-checkzone corp.lab /etc/bind/zonas/db.corp.lab >/dev/null
rndc reload corp.lab >/dev/null
sleep 2
SOL
