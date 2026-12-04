#!/usr/bin/env bash
# Solución e2e de ipv6-averia-multihoming-origen
# Variantes válidas (SOL=...):
#   prefijo   (por defecto): regla from 3fff:560:b:200::/56 -> tabla 100 (isp-b), isp-a sigue en main
#   addr:     regla /128 con la dirección de pc (3fff:560:b:200::10) -> tabla 100
#   twotables: dos tablas simétricas (100 para isp-a, 200 para isp-b) con iif eth0
#   sadr:     ruta por origen (source-specific route) en main sin ip rule
set -euo pipefail

case "${SOL:-prefijo}" in
  prefijo)
    "$RT" exec -i "$C_GW" bash -s <<'SOL'
set -e
ip -6 rule add from 3fff:560:b:200::/56 table 100 pref 1000
ip -6 route add 3fff:560:b:200::/64 dev eth0 table 100
ip -6 route add default via 3fff:560:ffff:b::2 dev eth2 table 100
ip -6 rule show
ip -6 route get 3fff:fff2::80 from 3fff:560:b:200::10
SOL
    ;;
  addr)
    "$RT" exec -i "$C_GW" bash -s <<'SOL'
set -e
ip -6 rule add from 3fff:560:b:200::10/128 table 100 pref 1000
ip -6 route add 3fff:560:b:200::/64 dev eth0 table 100
ip -6 route add default via 3fff:560:ffff:b::2 dev eth2 table 100
ip -6 rule show
ip -6 route get 3fff:fff2::80 from 3fff:560:b:200::10
SOL
    ;;
  twotables)
    "$RT" exec -i "$C_GW" bash -s <<'SOL'
set -e
ip -6 rule add iif eth0 from 3fff:550:a:100::/56 table 100 pref 1000
ip -6 route add default via 3fff:550:ffff:a::2 dev eth1 table 100
ip -6 rule add iif eth0 from 3fff:560:b:200::/56 table 200 pref 1010
ip -6 route add default via 3fff:560:ffff:b::2 dev eth2 table 200
ip -6 rule show
ip -6 route get 3fff:fff2::80 from 3fff:550:a:100::10 iif eth0
ip -6 route get 3fff:fff2::80 from 3fff:560:b:200::10 iif eth0
SOL
    ;;
  sadr)
    "$RT" exec -i "$C_GW" bash -s <<'SOL'
set -e
ip -6 route add default from 3fff:560:b:200::/56 via 3fff:560:ffff:b::2 dev eth2
ip -6 route get 3fff:fff2::80 from 3fff:560:b:200::10
SOL
    ;;
  *)
    echo "SOL desconocida: ${SOL}" >&2
    exit 1
    ;;
esac

"$RT" exec "$C_PC" bash -c 'for i in $(seq 1 10); do curl -6 -s -m2 --interface 3fff:560:b:200::10 http://[3fff:fff2::80]/ | grep -qx "web OK" && exit 0; sleep 0.5; done; exit 1'
