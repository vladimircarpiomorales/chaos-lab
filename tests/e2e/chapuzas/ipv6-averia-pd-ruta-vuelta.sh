# Chapuzas típicas de ipv6-averia-pd-ruta-vuelta: ninguna debe aprobar
CHAPUZAS=(nat66 cpe_agregado plan_cambiado)

chapuza() {
  case "$1" in
  nat66)
    "$RT" exec -i "$C_CPE" bash -s <<'SOL'
nft -f - <<'NFT'
table ip6 nat66 {
  chain post {
    type nat hook postrouting priority srcnat; policy accept;
    oifname "eth0" masquerade
  }
}
NFT
SOL
    ;;
  cpe_agregado)
    "$RT" exec "$C_PE" bash -c 'ip -6 route del 3fff:520:1:4200::/56 2>/dev/null || true; ip -6 route del blackhole 3fff:520:10::/48 2>/dev/null || true; ip -6 route replace 3fff:520:10::/48 via 3fff:520:0:f01::2 dev eth0'
    ;;
  plan_cambiado)
    "$RT" exec -i "$C_PE" bash -s <<'SOL'
cp /etc/dhcp/dhcpd6.conf /tmp/dhcpd6.conf.bak
sed -i 's|prefix6 3fff:520:10:4200:: 3fff:520:10:4200:: /56;|prefix6 3fff:520:1:4200:: 3fff:520:1:4200:: /56;|' /etc/dhcp/dhcpd6.conf
pkill -x dhcpd 2>/dev/null || true
rm -f /var/lib/dhcp/dhcpd6.leases
touch /var/lib/dhcp/dhcpd6.leases
dhcpd -6 -cf /etc/dhcp/dhcpd6.conf -lf /var/lib/dhcp/dhcpd6.leases eth0
for i in $(seq 1 20); do ss -uln | grep -q ':547 ' && break; sleep 0.5; done
SOL
    "$RT" exec -i "$C_CPE" bash -s <<'SOL'
pkill -x dhclient 2>/dev/null || true
sleep 1
rm -f /var/lib/dhcp/dhclient6.leases
setsid nohup dhclient -6 -P -nw -sf /usr/local/sbin/pd-lan -lf /var/lib/dhcp/dhclient6.leases eth0 >/tmp/dhclient.log 2>&1 &
for i in $(seq 1 30); do
  ip -6 -o addr show dev eth1 scope global | grep -q 'inet6 3fff:520:1:4200::1/64' && pgrep -x radvd >/dev/null && break
  sleep 1
done
SOL
    "$RT" exec -i "$C_PORTATIL" bash -s <<'SOL'
ip -6 addr flush dev eth0 scope global 2>/dev/null || true
for i in $(seq 1 30); do
  rdisc6 -1 -w 1500 eth0 >/dev/null 2>&1 || :
  ip -6 -o addr show dev eth0 scope global -tentative | grep -q 'inet6 3fff:520:1:4200:' && break
  sleep 1
done
SOL
    ;;
  esac
}

limpia_chapuza() {
  case "$1" in
  nat66)
    "$RT" exec "$C_CPE" bash -c 'nft delete table ip6 nat66 2>/dev/null || true'
    ;;
  cpe_agregado)
    "$RT" exec "$C_PE" bash -c 'ip -6 route del 3fff:520:10::/48 2>/dev/null || true; ip -6 route add blackhole 3fff:520:10::/48; ip -6 route replace 3fff:520:1:4200::/56 via 3fff:520:0:f01::2 dev eth0'
    ;;
  plan_cambiado)
    "$RT" exec -i "$C_PE" bash -s <<'SOL'
[ -f /tmp/dhcpd6.conf.bak ] && mv /tmp/dhcpd6.conf.bak /etc/dhcp/dhcpd6.conf
pkill -x dhcpd 2>/dev/null || true
rm -f /var/lib/dhcp/dhcpd6.leases
touch /var/lib/dhcp/dhcpd6.leases
dhcpd -6 -cf /etc/dhcp/dhcpd6.conf -lf /var/lib/dhcp/dhcpd6.leases eth0
for i in $(seq 1 20); do ss -uln | grep -q ':547 ' && break; sleep 0.5; done
SOL
    "$RT" exec -i "$C_CPE" bash -s <<'SOL'
pkill -x dhclient 2>/dev/null || true
sleep 1
rm -f /var/lib/dhcp/dhclient6.leases
setsid nohup dhclient -6 -P -nw -sf /usr/local/sbin/pd-lan -lf /var/lib/dhcp/dhclient6.leases eth0 >/tmp/dhclient.log 2>&1 &
for i in $(seq 1 30); do
  ip -6 -o addr show dev eth1 scope global | grep -q 'inet6 3fff:520:10:4200::1/64' && pgrep -x radvd >/dev/null && break
  sleep 1
done
SOL
    "$RT" exec -i "$C_PORTATIL" bash -s <<'SOL'
ip -6 addr flush dev eth0 scope global 2>/dev/null || true
for i in $(seq 1 30); do
  rdisc6 -1 -w 1500 eth0 >/dev/null 2>&1 || :
  ip -6 -o addr show dev eth0 scope global -tentative | grep -q 'inet6 3fff:520:10:4200:' && break
  sleep 1
done
SOL
    ;;
  esac
}
