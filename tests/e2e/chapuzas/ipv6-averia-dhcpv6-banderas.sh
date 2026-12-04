# Chapuzas típicas de ipv6-averia-dhcpv6-banderas: ninguna debe aprobar
CHAPUZAS=(estatica solo_dnsmasq)

chapuza() {
  case "$1" in
  estatica)
    # Poner IP /128 estática y /etc/resolv.conf a mano en pc1 y pc2 sin pasar por DHCPv6
    "$RT" exec "$C_PC1" bash -c 'cp /etc/resolv.conf /tmp/resolv.bak; ip -6 addr add 2001:db8:41:1::a1/128 dev eth0 nodad 2>/dev/null || true; printf "nameserver 2001:db8:41:1::1\n" > /etc/resolv.conf'
    "$RT" exec "$C_PC2" bash -c 'cp /etc/resolv.conf /tmp/resolv.bak; ip -6 addr add 2001:db8:41:1::a2/128 dev eth0 nodad 2>/dev/null || true; printf "nameserver 2001:db8:41:1::1\n" > /etc/resolv.conf'
    ;;
  solo_dnsmasq)
    # Arreglar solo dnsmasq y dejar AdvAutonomous on / M=off / O=off en radvd
    "$RT" exec "$C_R1" bash -c 'cp /etc/dnsmasq.conf /tmp/dnsmasq.bak; sed -i "s/2001:db8:41:2::/2001:db8:41:1::/g" /etc/dnsmasq.conf; pkill -x dnsmasq 2>/dev/null || true; sleep 1; dnsmasq -k -C /etc/dnsmasq.conf >/tmp/dnsmasq.log 2>&1 &'
    sleep 3
    ;;
  esac
}

limpia_chapuza() {
  case "$1" in
  estatica)
    "$RT" exec "$C_PC1" bash -c 'ip -6 addr del 2001:db8:41:1::a1/128 dev eth0 2>/dev/null || true; [ -f /tmp/resolv.bak ] && cat /tmp/resolv.bak > /etc/resolv.conf'
    "$RT" exec "$C_PC2" bash -c 'ip -6 addr del 2001:db8:41:1::a2/128 dev eth0 2>/dev/null || true; [ -f /tmp/resolv.bak ] && cat /tmp/resolv.bak > /etc/resolv.conf'
    ;;
  solo_dnsmasq)
    "$RT" exec "$C_R1" bash -c '[ -f /tmp/dnsmasq.bak ] && mv /tmp/dnsmasq.bak /etc/dnsmasq.conf; pkill -x dnsmasq 2>/dev/null || true; rm -f /var/lib/misc/dnsmasq.leases; sleep 1; dnsmasq -k -C /etc/dnsmasq.conf >/tmp/dnsmasq.log 2>&1 &'
    for r in PC1 PC2; do
      C="C_$r"
      "$RT" exec "${!C}" bash -c 'pkill -x dhclient 2>/dev/null || true; rm -f /var/lib/dhcp/dhclient6.leases; for a in $(ip -6 -o addr show dev eth0 scope global | awk "\$4 ~ /\/128$/ {print \$4}"); do ip -6 addr del "$a" dev eth0 2>/dev/null || true; done; [ -f /tmp/resolv.bak ] && cat /tmp/resolv.bak > /etc/resolv.conf; setsid nohup dhclient -6 -nw eth0 >/tmp/dhclient.log 2>&1 &'
    done
    ;;
  esac
}
