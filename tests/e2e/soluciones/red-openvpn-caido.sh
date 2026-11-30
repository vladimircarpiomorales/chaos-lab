#!/usr/bin/env bash
# Solución e2e de red-openvpn-caido (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh

T="$(mktemp -d)"

# 1) gw-hq: quitar SOLO la regla que bloquea el puerto del túnel (por handle) y dar la ruta/iroute
"$RT" exec -i "$C_GW_HQ" bash -s <<'SOL'
h=$(nft -a list chain inet filtro input | grep 'udp dport 1194 drop' | sed -n 's/.*# handle \([0-9]*\).*/\1/p')
nft delete rule inet filtro input handle "$h"
grep -q '^route 10.36.2.0' /etc/openvpn/server/server.conf || echo 'route 10.36.2.0 255.255.255.0' >> /etc/openvpn/server/server.conf
grep -q '^client-config-dir' /etc/openvpn/server/server.conf || echo 'client-config-dir /etc/openvpn/ccd' >> /etc/openvpn/server/server.conf
mkdir -p /etc/openvpn/ccd
echo 'iroute 10.36.2.0 255.255.255.0' > /etc/openvpn/ccd/vpnclient
pkill -x openvpn 2>/dev/null || true
sleep 1
openvpn --config /etc/openvpn/server/server.conf --daemon --log /var/log/openvpn-server.log
SOL

# 2) certificados correctos del cliente, desde gw-hq
"$RT" exec "$C_GW_HQ" cat /root/ca/pki/ca.crt > "$T/ca.crt"
"$RT" exec "$C_GW_HQ" cat /root/ca/pki/issued/vpnclient.crt > "$T/vpnclient.crt"
"$RT" exec "$C_GW_HQ" cat /root/ca/pki/private/vpnclient.key > "$T/vpnclient.key"

# 3) gw-br: reemplazar los certificados y reiniciar el cliente
for f in ca.crt vpnclient.crt vpnclient.key; do
    "$RT" exec -i "$C_GW_BR" sh -c "cat > /etc/openvpn/client/$f" < "$T/$f"
done
"$RT" exec -i "$C_GW_BR" bash -s <<'SOL'
grep -q '^route 10.36.1.0' /etc/openvpn/client/client.conf || echo 'route 10.36.1.0 255.255.255.0' >> /etc/openvpn/client/client.conf
pkill -x openvpn 2>/dev/null || true
sleep 1
openvpn --config /etc/openvpn/client/client.conf --daemon --log /var/log/openvpn-client.log
SOL
rm -rf "$T"
