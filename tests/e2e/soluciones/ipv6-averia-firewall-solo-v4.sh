#!/usr/bin/env bash
# Solución e2e de ipv6-averia-firewall-solo-v4
# SOL=nft prueba la alternativa válida con una tabla inet única de nftables
set -euo pipefail

if [ "${SOL:-ip6tables}" = "nft" ]; then
  "$RT" exec -i "$C_SRV" bash -s <<'SOL'
iptables -F
iptables -P INPUT ACCEPT
iptables -P FORWARD ACCEPT
nft flush ruleset
nft -f - <<'NFT'
table inet filtro {
    chain input {
        type filter hook input priority 0; policy drop;
        iif lo accept
        ct state established,related accept
        ip protocol icmp accept
        ip6 nexthdr ipv6-icmp accept
        ip saddr 192.0.2.0/24 tcp dport 80 accept
        ip6 saddr 2001:db8:40:1::/64 tcp dport 80 accept
        ip saddr 192.0.2.20 tcp dport 22 accept
        ip6 saddr 2001:db8:40:1::20 tcp dport 22 accept
    }
    chain forward {
        type filter hook forward priority 0; policy drop;
    }
    chain output {
        type filter hook output priority 0; policy accept;
    }
}
NFT
SOL
else
  "$RT" exec -i "$C_SRV" bash -s <<'SOL'
ip6tables -P INPUT DROP
ip6tables -P FORWARD DROP
ip6tables -P OUTPUT ACCEPT
ip6tables -A INPUT -i lo -j ACCEPT
ip6tables -A INPUT -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
ip6tables -A INPUT -p icmpv6 -j ACCEPT
ip6tables -A INPUT -s 2001:db8:40:1::/64 -p tcp --dport 80 -j ACCEPT
ip6tables -A INPUT -s 2001:db8:40:1::20/128 -p tcp --dport 22 -j ACCEPT
SOL
fi
