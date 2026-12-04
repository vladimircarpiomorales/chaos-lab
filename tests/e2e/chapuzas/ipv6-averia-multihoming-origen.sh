# Chapuzas típicas de ipv6-averia-multihoming-origen: ninguna debe aprobar
CHAPUZAS=(nat66 bcp38_quitado whitelist_cruzada accept_todo default_b)

_restaura_isp_a() {
  "$RT" exec -i "$C_ISP_A" bash -s <<'SOL'
nft -f - <<'NFT'
table ip6 bcp38
delete table ip6 bcp38
table ip6 bcp38 {
  chain entrada {
    type filter hook forward priority filter; policy accept;
    iifname "eth0" ip6 saddr { 3fff:550:a:100::/56, 3fff:550:ffff:a::/64 } accept
    iifname "eth0" counter drop
  }
}
NFT
SOL
}

_restaura_isp_b() {
  "$RT" exec -i "$C_ISP_B" bash -s <<'SOL'
nft -f - <<'NFT'
table ip6 bcp38
delete table ip6 bcp38
table ip6 bcp38 {
  chain entrada {
    type filter hook forward priority filter; policy accept;
    iifname "eth0" ip6 saddr { 3fff:560:b:200::/56, 3fff:560:ffff:b::/64 } accept
    iifname "eth0" counter drop
  }
}
NFT
SOL
}

chapuza() {
  case "$1" in
  nat66)
    "$RT" exec -i "$C_GW" bash -s <<'SOL'
nft -f - <<'NFT'
table ip6 nat66
delete table ip6 nat66
table ip6 nat66 {
  chain post {
    type nat hook postrouting priority srcnat; policy accept;
    oifname "eth1" ip6 saddr 3fff:560:b:200::/56 masquerade
  }
}
NFT
SOL
    ;;
  bcp38_quitado)
    "$RT" exec "$C_ISP_A" bash -c 'nft flush chain ip6 bcp38 entrada'
    ;;
  whitelist_cruzada)
    "$RT" exec "$C_ISP_A" bash -c 'nft insert rule ip6 bcp38 entrada iifname "eth0" ip6 saddr 3fff:560:b:200::/56 accept'
    "$RT" exec "$C_ISP_B" bash -c 'nft insert rule ip6 bcp38 entrada iifname "eth0" ip6 saddr 3fff:550:a:100::/56 accept'
    ;;
  accept_todo)
    "$RT" exec "$C_ISP_A" bash -c 'nft insert rule ip6 bcp38 entrada iifname "eth0" accept'
    ;;
  default_b)
    "$RT" exec "$C_GW" bash -c 'ip -6 route replace default via 3fff:560:ffff:b::2 dev eth2'
    ;;
  esac
}

limpia_chapuza() {
  case "$1" in
  nat66)
    "$RT" exec "$C_GW" bash -c 'nft delete table ip6 nat66 2>/dev/null || true'
    ;;
  bcp38_quitado|accept_todo)
    _restaura_isp_a
    ;;
  whitelist_cruzada)
    _restaura_isp_a
    _restaura_isp_b
    ;;
  default_b)
    "$RT" exec "$C_GW" bash -c 'ip -6 route replace default via 3fff:550:ffff:a::2 dev eth1'
    ;;
  esac
}
