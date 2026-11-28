#!/usr/bin/env bash
# Solución e2e de red-dhcp-relay (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh
# La reserva es por MAC: hay que leerla del propio puesto antes de escribir dhcpd.conf.
MAC_PC1=$("$RT" exec "$C_PC1" cat /sys/class/net/eth0/address)

"$RT" exec -i "$C_SRV" bash -s <<SOL
cat > /etc/dhcp/dhcpd.conf <<'FIN'
option domain-name "lab.local";
option domain-name-servers 10.17.1.1;
default-lease-time 600;
max-lease-time 1200;
authoritative;

subnet 10.17.1.0 netmask 255.255.255.0 {
    range 10.17.1.100 10.17.1.150;
    option routers 10.17.1.254;
}

subnet 10.17.2.0 netmask 255.255.255.0 {
    range 10.17.2.100 10.17.2.150;
    option routers 10.17.2.1;
}

host pc1 {
    hardware ethernet $MAC_PC1;
    fixed-address 10.17.1.20;
}
FIN
dhcpd -t -cf /etc/dhcp/dhcpd.conf
dhcpd -4 eth0
sleep 2
pgrep -x dhcpd >/dev/null
SOL

# Relay: escucha en las dos interfaces de r1 y reenvía al servidor por unicast
"$RT" exec "$C_R1" dhcrelay -i eth0 -i eth1 10.17.1.1

"$RT" exec "$C_PC1" dhclient -1 -v eth0
"$RT" exec "$C_PC2" dhclient -1 -v eth0
