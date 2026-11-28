#!/usr/bin/env bash
# Solución e2e de red-ssh-vpn (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh

# 1) SSH con clave desde pc a bastion y a interno (a este último por ProxyJump)
"$RT" exec "$C_PC" sh -c 'mkdir -p /root/.ssh && [ -f /root/.ssh/id_ed25519 ] || ssh-keygen -t ed25519 -N "" -f /root/.ssh/id_ed25519'
# El salto de ProxyJump no hereda las -o: la clave de host de bastion tiene que estar en known_hosts
"$RT" exec "$C_PC" sh -c 'ssh-keyscan -H 10.22.1.1 >> /root/.ssh/known_hosts 2>/dev/null'
"$RT" exec "$C_PC" sh -c 'sshpass -p clave ssh-copy-id -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null ana@10.22.1.1 >/dev/null 2>&1'
"$RT" exec "$C_PC" sh -c 'sshpass -p clave ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -J ana@10.22.1.1 ana@10.22.2.10 "mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys" < /root/.ssh/id_ed25519.pub'

# 2) ~/.ssh/config con el alias interno
"$RT" exec "$C_PC" sh -c 'cat > /root/.ssh/config <<"EOF"
Host bastion
    HostName 10.22.1.1
    User ana
Host interno
    HostName 10.22.2.10
    User ana
    ProxyJump bastion
EOF
chmod 600 /root/.ssh/config'

# 3) fail2ban en bastion
"$RT" exec "$C_BASTION" sh -c 'cat > /etc/fail2ban/jail.local <<"EOF"
[DEFAULT]
banaction = nftables-multiport

[sshd]
enabled  = true
backend  = polling
port     = ssh
logpath  = /var/log/auth.log
maxretry = 3
findtime = 10m
bantime  = 10m
EOF
fail2ban-client start'

# 4) PKI y servidor OpenVPN en bastion
"$RT" exec "$C_BASTION" sh -c 'set -e
rm -rf /root/ca
make-cadir /root/ca
cd /root/ca
export EASYRSA_BATCH=1
./easyrsa init-pki >/dev/null
EASYRSA_REQ_CN="CA del lab" ./easyrsa build-ca nopass >/dev/null
./easyrsa build-server-full servidor nopass >/dev/null
./easyrsa build-client-full cliente nopass >/dev/null
mkdir -p /etc/openvpn/server
cp pki/ca.crt pki/issued/servidor.crt pki/private/servidor.key /etc/openvpn/server/
cat > /etc/openvpn/server/server.conf <<"EOF"
port 1194
proto udp
dev tun
ca   /etc/openvpn/server/ca.crt
cert /etc/openvpn/server/servidor.crt
key  /etc/openvpn/server/servidor.key
dh none
topology subnet
server 10.22.9.0 255.255.255.0
push "route 10.22.2.0 255.255.255.0"
keepalive 10 60
persist-key
persist-tun
status /var/log/openvpn-status.log
verb 3
EOF
{
  echo "client"; echo "dev tun"; echo "proto udp"; echo "remote 10.22.1.1 1194"
  echo "nobind"; echo "remote-cert-tls server"; echo "verb 3"
  echo "<ca>"; cat pki/ca.crt; echo "</ca>"
  echo "<cert>"; openssl x509 -in pki/issued/cliente.crt; echo "</cert>"
  echo "<key>"; cat pki/private/cliente.key; echo "</key>"
} > /root/cliente.ovpn
openvpn --config /etc/openvpn/server/server.conf --daemon --log /var/log/openvpn.log'

# 5) Llevar el perfil del cliente a pc y arrancarlo
"$RT" exec "$C_BASTION" cat /root/cliente.ovpn > /tmp/cliente.ovpn
"$RT" exec -i "$C_PC" sh -c 'cat > /root/cliente.ovpn' < /tmp/cliente.ovpn
"$RT" exec "$C_PC" openvpn --config /root/cliente.ovpn --daemon --log /tmp/vpn.log
