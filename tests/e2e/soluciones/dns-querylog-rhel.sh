#!/usr/bin/env bash
# Solución e2e de dns-querylog-rhel (pack dnslab); la ejecuta tests/e2e/redes_seco.sh
# 1) Activar querylog en ns2.
# 2) Generar una consulta desde cli.
# 3) Guardar la IP del cliente en /root/quien.txt.
"$RT" exec -i "$C_NS2" bash -s <<'SOL'
set -e
rndc querylog on
SOL
"$RT" exec -i "$C_CLI" bash -s <<'SOL'
dig +time=2 +tries=1 @10.10.10.11 ldap.corp.lab >/dev/null
SOL
sleep 1
"$RT" exec -i "$C_NS2" bash -s <<'SOL'
set -e
echo 10.10.10.100 > /root/quien.txt
SOL
