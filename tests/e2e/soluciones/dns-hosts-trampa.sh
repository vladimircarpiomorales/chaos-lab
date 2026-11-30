#!/usr/bin/env bash
# Solución e2e de dns-hosts-trampa (pack dnslab); la ejecuta tests/e2e/dnslab_seco.sh
"$RT" exec -i "$C_CLI" bash -s <<'SOL'
set -e
grep -v "10.10.10.99" /etc/hosts > /tmp/hosts.nuevo; cat /tmp/hosts.nuevo > /etc/hosts
SOL
