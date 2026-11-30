#!/usr/bin/env bash
# Solución e2e de dns-dnssec-refirmar (pack dnslab); la ejecuta tests/e2e/redes_seco.sh
# Añadir vpn a db.corp.lab, subir serial, volver a firmar y recargar.
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
set -e
cd /etc/bind/zonas
echo 'vpn     IN  A       10.10.10.80' >> db.corp.lab
perl -0pi -e 's/\b(20\d{8})\b/$1+1/e' db.corp.lab
dnssec-signzone -S -K claves -N keep -o corp.lab -f db.corp.lab.signed db.corp.lab >/dev/null 2>&1
rndc reload corp.lab in interna >/dev/null
SOL
