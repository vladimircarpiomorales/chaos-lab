#!/usr/bin/env bash
# Solución e2e de dns-dnssec-bogus (pack dnslab); la ejecuta tests/e2e/redes_seco.sh
# Reparar el fichero firmado a partir del fuente y recargar; después limpiar caché en dev.
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
set -e
cd /etc/bind/zonas
perl -0pi -e 's/\b(20\d{8})\b/$1+1/e' db.corp.lab
dnssec-signzone -S -K claves -N keep -o corp.lab -f db.corp.lab.signed db.corp.lab >/dev/null 2>&1
rndc reload corp.lab in interna >/dev/null
SOL
"$RT" exec -i "$C_DEV" bash -s <<'SOL'
rndc flush
SOL
