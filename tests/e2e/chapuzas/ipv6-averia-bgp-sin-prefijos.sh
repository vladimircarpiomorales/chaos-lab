# Chapuzas típicas de ipv6-averia-bgp-sin-prefijos: ninguna debe aprobar
CHAPUZAS=(estaticas connected plan48 nat66)

_esperar_bgp_default_borde() {
  local i
  for i in $(seq 1 25); do
    if "$RT" exec "$C_BORDE" ip -6 route show default 2>/dev/null | grep -q 'proto bgp'; then
      return 0
    fi
    sleep 1
  done
  return 0
}

_esperar_borde_estado_roto() {
  local i
  for i in $(seq 1 25); do
    if "$RT" exec "$C_BORDE" timeout 5 vtysh -c 'show bgp neighbors 3fff:540:ffff::1' 2>/dev/null | grep -q 'BGP state = Established' &&
       ! "$RT" exec "$C_BORDE" ip -6 route show default 2>/dev/null | grep -q 'proto bgp' &&
       ! "$RT" exec "$C_ISP" ip -6 route show 3fff:540::/32 2>/dev/null | grep -q 'proto bgp'; then
      return 0
    fi
    sleep 1
  done
  return 0
}

chapuza() {
  case "$1" in
  estaticas)
    # Tapa el síntoma con rutas estáticas en ambos lados: la web carga pero no hay BGP IPv6 ni blackhole
    "$RT" exec "$C_BORDE" bash -c 'ip -6 route replace default via 3fff:540:ffff::1'
    "$RT" exec "$C_ISP" bash -c 'ip -6 route replace 3fff:540::/32 via 3fff:540:ffff::2'
    ;;
  connected)
    # Activa BGP + blackhole /32 + redistribute connected: la web carga e isp aprende el /32, pero borde fuga los /64
    "$RT" exec -i "$C_BORDE" bash -s <<'SOL'
vtysh -c 'configure terminal' \
  -c 'router bgp 64510' \
  -c 'address-family ipv6 unicast' \
  -c 'neighbor 3fff:540:ffff::1 activate' \
  -c 'redistribute connected' \
  -c 'exit-address-family' \
  -c 'exit' \
  -c 'ipv6 route 3fff:540::/32 blackhole' \
  -c 'end'
SOL
    _esperar_bgp_default_borde
    for i in $(seq 1 20); do
      if "$RT" exec "$C_ISP" ip -6 route show 3fff:540::/32 2>/dev/null | grep -q 'proto bgp' &&
         "$RT" exec "$C_BORDE" vtysh -c 'show bgp ipv6 unicast neighbors 3fff:540:ffff::1 advertised-routes json' 2>/dev/null | grep -q '3fff:540:1:1::/64'; then
        break
      fi
      sleep 1
    done
    ;;
  plan48)
    # Activa BGP pero anuncia un /48 en vez del /32: el prefix-list del tránsito lo descarta y la web no carga
    "$RT" exec -i "$C_BORDE" bash -s <<'SOL'
vtysh -c 'configure terminal' \
  -c 'router bgp 64510' \
  -c 'address-family ipv6 unicast' \
  -c 'neighbor 3fff:540:ffff::1 activate' \
  -c 'no network 3fff:540::/32' \
  -c 'network 3fff:540:1::/48' \
  -c 'exit-address-family' \
  -c 'exit' \
  -c 'ipv6 route 3fff:540:1::/48 blackhole' \
  -c 'end'
SOL
    _esperar_bgp_default_borde
    for i in $(seq 1 15); do
      "$RT" exec "$C_BORDE" vtysh -c 'show bgp ipv6 unicast neighbors 3fff:540:ffff::1 advertised-routes json' 2>/dev/null | grep -q '3fff:540:1::/48' && break
      sleep 1
    done
    ;;
  nat66)
    # Activa BGP para recibir ::/0 pero enmascara la LAN con NAT66 sin anunciar el /32: la web carga con IP de tránsito
    "$RT" exec -i "$C_BORDE" bash -s <<'SOL'
vtysh -c 'configure terminal' \
  -c 'router bgp 64510' \
  -c 'address-family ipv6 unicast' \
  -c 'neighbor 3fff:540:ffff::1 activate' \
  -c 'exit-address-family' \
  -c 'end'
nft -f - <<'NFT'
table ip6 nat66 {
  chain post {
    type nat hook postrouting priority srcnat; policy accept;
    oifname "eth0" masquerade
  }
}
NFT
SOL
    _esperar_bgp_default_borde
    ;;
  esac
}

limpia_chapuza() {
  case "$1" in
  estaticas)
    "$RT" exec "$C_BORDE" bash -c 'ip -6 route del default via 3fff:540:ffff::1 2>/dev/null || true'
    "$RT" exec "$C_ISP" bash -c 'ip -6 route del 3fff:540::/32 via 3fff:540:ffff::2 2>/dev/null || true'
    ;;
  connected)
    "$RT" exec -i "$C_BORDE" bash -s <<'SOL'
vtysh -c 'configure terminal' \
  -c 'no ipv6 route 3fff:540::/32 blackhole' \
  -c 'router bgp 64510' \
  -c 'address-family ipv6 unicast' \
  -c 'no redistribute connected' \
  -c 'no neighbor 3fff:540:ffff::1 activate' \
  -c 'exit-address-family' \
  -c 'end'
SOL
    _esperar_borde_estado_roto
    ;;
  plan48)
    "$RT" exec -i "$C_BORDE" bash -s <<'SOL'
vtysh -c 'configure terminal' \
  -c 'no ipv6 route 3fff:540:1::/48 blackhole' \
  -c 'router bgp 64510' \
  -c 'address-family ipv6 unicast' \
  -c 'no network 3fff:540:1::/48' \
  -c 'network 3fff:540::/32' \
  -c 'no neighbor 3fff:540:ffff::1 activate' \
  -c 'exit-address-family' \
  -c 'end'
SOL
    _esperar_borde_estado_roto
    ;;
  nat66)
    "$RT" exec -i "$C_BORDE" bash -s <<'SOL'
nft delete table ip6 nat66 2>/dev/null || true
vtysh -c 'configure terminal' \
  -c 'router bgp 64510' \
  -c 'address-family ipv6 unicast' \
  -c 'no neighbor 3fff:540:ffff::1 activate' \
  -c 'exit-address-family' \
  -c 'end'
SOL
    _esperar_borde_estado_roto
    ;;
  esac
  "$RT" exec "$C_ISP" bash -c ': > /var/log/nginx/access.log'
}
