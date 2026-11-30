#!/usr/bin/env bash
# Solución e2e de red-ipv6-slaac (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh
"$RT" exec "$C_R1" sh -c 'set -e
ip -6 addr add 2001:db8:26:a::1/64 dev eth0
ip -6 addr add 2001:db8:26:b::1/64 dev eth1
sysctl -w net.ipv6.conf.all.forwarding=1 >/dev/null
mkdir -p /run/radvd
cat > /etc/radvd.conf <<"EOF"
interface eth0 {
    AdvSendAdvert on;
    MinRtrAdvInterval 3;
    MaxRtrAdvInterval 10;
    prefix 2001:db8:26:a::/64 {
        AdvOnLink on;
        AdvAutonomous on;
    };
};
interface eth1 {
    AdvSendAdvert on;
    MinRtrAdvInterval 3;
    MaxRtrAdvInterval 10;
    prefix 2001:db8:26:b::/64 {
        AdvOnLink on;
        AdvAutonomous on;
    };
};
EOF
radvd -u radvd'
