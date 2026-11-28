#!/usr/bin/env bash
# Solución e2e de red-dnsmasq (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh
# La reserva es por MAC: hay que leerla del propio puesto antes de escribir la configuración.
MAC_PC1=$("$RT" exec "$C_PC1" cat /sys/class/net/eth0/address)

"$RT" exec -i "$C_SRV" bash -s <<SOL
cat > /etc/dnsmasq.conf <<'FIN'
interface=eth0
bind-interfaces
domain=lab.local
expand-hosts
no-hosts
dhcp-range=10.13.1.100,10.13.1.150,255.255.255.0,1h
dhcp-option=option:router,10.13.1.1
dhcp-option=option:dns-server,10.13.1.1
dhcp-host=$MAC_PC1,10.13.1.20
address=/srv.lab.local/10.13.1.1
FIN
dnsmasq
sleep 1
pgrep -x dnsmasq >/dev/null
SOL

"$RT" exec "$C_PC1" dhclient -1 -v eth0
"$RT" exec "$C_PC2" dhclient -1 -v eth0
