#!/usr/bin/env bash
# Solución e2e de dns-resolver-abierto (pack dnslab); la ejecuta tests/e2e/dnslab_seco.sh
# Solo ns1: restaurar match-clients y allow-recursion de la vista interna y recargar
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
sed -i '0,/match-clients { any; };/s//match-clients { red-interna; };/; s/allow-recursion { any; };/allow-recursion { red-interna; };/' /etc/bind/named.conf.local
rndc reconfig
rndc flush
SOL
