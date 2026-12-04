#!/usr/bin/env bash
# Solución e2e de ipv6-averia-pd-ruta-vuelta
# SOL=linklocal prueba la alternativa válida: ruta de vuelta usando la link-local del CPE en acceso
set -euo pipefail

if [ "${SOL:-global}" = "linklocal" ]; then
  CPE_LL="$("$RT" exec "$C_CPE" bash -c "ip -6 -o addr show dev eth0 scope link | awk '{split(\$4,a,\"/\"); print a[1]; exit}'")"
  "$RT" exec -i "$C_PE" bash -s "$CPE_LL" <<'SOL'
cpe_ll="$1"
ip -6 route del 3fff:520:1:4200::/56 2>/dev/null || :
ip -6 route add 3fff:520:10:4200::/56 via "$cpe_ll" dev eth0
ip -6 route show | grep -q '^blackhole 3fff:520:10::/48' || ip -6 route add blackhole 3fff:520:10::/48
ip -6 route show
SOL
else
  "$RT" exec -i "$C_PE" bash -s <<'SOL'
ip -6 route del 3fff:520:1:4200::/56 2>/dev/null || :
ip -6 route add 3fff:520:10:4200::/56 via 3fff:520:0:f01::2 dev eth0
ip -6 route show | grep -q '^blackhole 3fff:520:10::/48' || ip -6 route add blackhole 3fff:520:10::/48
ip -6 route show
SOL
fi

"$RT" exec -i "$C_PORTATIL" bash -s <<'SOL'
for i in $(seq 1 15); do
  curl -6 -s -m2 'http://[3fff:fff0::80]/' | grep -qx 'web OK' && break
  sleep 1
done
SOL
