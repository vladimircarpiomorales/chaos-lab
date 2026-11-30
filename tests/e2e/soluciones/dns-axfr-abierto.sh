#!/usr/bin/env bash
# Solución e2e de dns-axfr-abierto (pack dnslab); la ejecuta tests/e2e/dnslab_seco.sh
# Solo ns1: devolver allow-transfer a la clave TSIG y recargar la configuración
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
sed -i 's/allow-transfer { any; };/allow-transfer { key "ns1-ns2"; };/' /etc/bind/named.conf.local
rndc reconfig
SOL
