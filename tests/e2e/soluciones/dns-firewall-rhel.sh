#!/usr/bin/env bash
# Solución e2e de dns-firewall-rhel (pack dnslab); la ejecuta tests/e2e/redes_seco.sh
# Solo hay que abrir el servicio dns en firewalld (permanente) y recargar.
"$RT" exec -i "$C_NS2" bash -s <<'SOL'
set -e
firewall-cmd -q --permanent --add-service=dns
firewall-cmd -q --reload
SOL
