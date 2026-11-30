#!/usr/bin/env bash
# Solución e2e de dns-registro-nuevo (pack dnslab); la ejecuta tests/e2e/dnslab_seco.sh
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
set -e
cd /etc/bind/zonas
printf 'nas     IN  A       10.10.10.60\n' >> db.corp.lab
printf '60      IN  PTR nas.corp.lab.\n' >> db.10.10.10
perl -0pi -e 's/\b(20\d{8})\b/$1+1/e' db.corp.lab db.10.10.10
named-checkzone corp.lab db.corp.lab >/dev/null
named-checkzone 10.10.10.in-addr.arpa db.10.10.10 >/dev/null
rndc reload corp.lab >/dev/null
rndc reload 10.10.10.in-addr.arpa >/dev/null
sleep 3
SOL
