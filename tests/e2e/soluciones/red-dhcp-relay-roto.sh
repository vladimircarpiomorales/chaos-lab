#!/usr/bin/env bash
# Solución e2e de red-dhcp-relay-roto (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh

"$RT" exec -i "$C_SRV" bash -s <<'SOL'
cat > /etc/dhcp/dhcpd.conf <<'FIN'
option domain-name "lab.local";
option domain-name-servers 10.37.1.1;
default-lease-time 600;
max-lease-time 1200;
authoritative;

subnet 10.37.1.0 netmask 255.255.255.0 {
    range 10.37.1.100 10.37.1.150;
    option routers 10.37.1.254;
}

subnet 10.37.2.0 netmask 255.255.255.0 {
    range 10.37.2.100 10.37.2.150;
    option routers 10.37.2.1;
}
FIN
pkill dhcpd 2>/dev/null || true
sleep 1
dhcpd -4 eth0
SOL

"$RT" exec "$C_R1" bash -c 'pkill dhcrelay 2>/dev/null || true; sleep 1; dhcrelay -i eth0 -i eth1 10.37.1.1'
