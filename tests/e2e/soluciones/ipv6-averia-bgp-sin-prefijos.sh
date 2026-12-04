#!/usr/bin/env bash
# Solución e2e de ipv6-averia-bgp-sin-prefijos (pack ipv6, redes manuales)
# Por defecto activa el vecino en ipv6 unicast (y lo desactiva en ipv4 unicast) y crea el blackhole en staticd (vtysh).
# SOL=kernel_blackhole prueba una variante válida: activa ipv6 unicast sin tocar ipv4 unicast y pone el blackhole en el kernel.
set -euo pipefail

if [ "${SOL:-}" = "kernel_blackhole" ]; then
  "$RT" exec -i "$C_BORDE" bash -s <<'SOL'
vtysh -c 'configure terminal' \
  -c 'router bgp 64510' \
  -c 'address-family ipv6 unicast' \
  -c 'neighbor 3fff:540:ffff::1 activate' \
  -c 'exit-address-family' \
  -c 'end'
ip -6 route replace blackhole 3fff:540::/32
SOL
else
  "$RT" exec -i "$C_BORDE" bash -s <<'SOL'
vtysh -c 'configure terminal' \
  -c 'router bgp 64510' \
  -c 'address-family ipv4 unicast' \
  -c 'no neighbor 3fff:540:ffff::1 activate' \
  -c 'exit-address-family' \
  -c 'address-family ipv6 unicast' \
  -c 'neighbor 3fff:540:ffff::1 activate' \
  -c 'exit-address-family' \
  -c 'exit' \
  -c 'ipv6 route 3fff:540::/32 blackhole' \
  -c 'end' \
  -c 'write memory'
SOL
fi

for i in $(seq 1 30); do
  if "$RT" exec "$C_BORDE" ip -6 route show default 2>/dev/null | grep -q 'proto bgp'; then
    break
  fi
  sleep 1
done

for i in $(seq 1 30); do
  if "$RT" exec "$C_ISP" ip -6 route show 3fff:540::/32 2>/dev/null | grep -q 'proto bgp'; then
    break
  fi
  sleep 1
done

for i in $(seq 1 10); do
  if "$RT" exec "$C_PC" curl -6 -s -m2 'http://[3fff:fff1::80]/' | grep -qx 'web OK'; then
    break
  fi
  sleep 1
done
