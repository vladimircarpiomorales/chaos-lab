#!/usr/bin/env bash
# Solución e2e de dns-forwarders-delegacion (pack dnslab); la ejecuta tests/e2e/redes_seco.sh
# En ns1: reponer forwarders { } en la zona corp.lab y recargar/limpiar caché.
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
set -e
sed -i '0,/file "\/etc\/bind\/zonas\/db.corp.lab";/s//&\n    forwarders { };/' /etc/bind/named.conf.local
rndc reconfig >/dev/null
rndc flush >/dev/null
SOL
