#!/usr/bin/env bash
# Solución e2e de ipv6-averia-dhcpv6-banderas
set -euo pipefail

# 1) Corregir dnsmasq (prefijo de la LAN) y radvd (M=on, O=on, A=off) en r1
"$RT" exec -i "$C_R1" bash -s <<'SOL'
cat > /etc/dnsmasq.conf <<'EOF'
interface=eth0
bind-interfaces
dhcp-range=2001:db8:41:1::100,2001:db8:41:1::ffff
dhcp-option=option6:dns-server,[2001:db8:41:1::1]
address=/intranet.lab.example/2001:db8:41:1::1
dhcp-leasefile=/var/lib/misc/dnsmasq.leases
EOF
cat > /etc/radvd.conf <<'EOF'
interface eth0 {
    AdvSendAdvert on;
    MinRtrAdvInterval 3;
    MaxRtrAdvInterval 10;
    AdvManagedFlag on;
    AdvOtherConfigFlag on;
    prefix 2001:db8:41:1::/64 {
        AdvOnLink on;
        AdvAutonomous off;
    };
};
EOF
pkill -x dnsmasq 2>/dev/null || :
sleep 1
dnsmasq -k -C /etc/dnsmasq.conf >/tmp/dnsmasq.log 2>&1 &
pkill -x radvd 2>/dev/null || :
sleep 1
radvd -u radvd
for i in $(seq 1 20); do ss -uln | grep -q ':547 ' && pgrep -x radvd >/dev/null && break; sleep 1; done
SOL

# 2) Renovar dhclient -6 en pc1 y pc2 (sin tocar /etc/resolv.conf a mano)
for r in PC1 PC2; do
  C="C_$r"
  "$RT" exec -i -e "NO_FLUSH=${NO_FLUSH:-}" "${!C}" bash -s <<'SOL'
pkill -x dhclient 2>/dev/null || :
sleep 1
setsid nohup dhclient -6 -nw eth0 >/tmp/dhclient.log 2>&1 &
for i in $(seq 1 30); do
  ip -6 -o addr show dev eth0 scope global -tentative | grep -qE 'inet6 2001:db8:41:1:[0-9a-f:]+/128 .*dynamic' && break
  sleep 1
done
# Retirar la dirección SLAAC /64 anterior (sin esperar los 30 s de caducidad)
if [ -z "${NO_FLUSH:-}" ]; then
  for a in $(ip -6 -o addr show dev eth0 scope global | awk '$4 ~ /^2001:db8:41:1:.*\/64$/ {print $4}'); do
    ip -6 addr del "$a" dev eth0 2>/dev/null || :
  done
fi
SOL
done
