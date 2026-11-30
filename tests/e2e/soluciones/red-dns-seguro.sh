#!/usr/bin/env bash
# Solución e2e de red-dns-seguro (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh

# 1) En ns1: generar clave TSIG, firmar la zona, configurar y arrancar named
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
set -e
mkdir -p /etc/bind /run/named /var/cache/bind

cat > /etc/bind/db.lab.local <<'FIN'
$TTL 300
@       IN  SOA ns1.lab.local. admin.lab.local. (
                2026110101 3600 600 86400 300 )
        IN  NS  ns1.lab.local.
        IN  NS  ns2.lab.local.

ns1     IN  A   10.25.0.1
ns2     IN  A   10.25.0.2
www     IN  A   10.25.0.1
FIN

# Clave TSIG para transferencias
tsig-keygen transfer-key > /etc/bind/transfer.key
chown root:bind /etc/bind/transfer.key
chmod 640 /etc/bind/transfer.key

# Firmar la zona con DNSSEC
cd /etc/bind
KSK=$(dnssec-keygen -a ECDSAP256SHA256 -f KSK -q lab.local)
ZSK=$(dnssec-keygen -a ECDSAP256SHA256 -q lab.local)
dnssec-signzone -S -o lab.local db.lab.local >/dev/null

cat > /etc/bind/named.conf.options <<'FIN'
options {
    directory "/var/cache/bind";
    listen-on { any; };
    listen-on-v6 { none; };
    recursion yes;
    allow-recursion { 10.25.0.0/24; localhost; };
    dnssec-validation auto;
    version "no disponible";
};
FIN

cat > /etc/bind/named.conf.local <<'FIN'
include "/etc/bind/transfer.key";

zone "lab.local" {
    type primary;
    file "/etc/bind/db.lab.local.signed";
    allow-transfer { key transfer-key; };
    also-notify { 10.25.0.2; };
};
FIN

named-checkconf
named -4 -u bind -L /tmp/named.log
sleep 3
SOL

# 2) Copiar la transfer.key a ns2 y a pc
KEY_NS1=$("$RT" exec "$C_NS1" cat /etc/bind/transfer.key)
echo "$KEY_NS1" | "$RT" exec -i "$C_NS2" bash -c 'mkdir -p /etc/bind && cat > /etc/bind/transfer.key && chown root:bind /etc/bind/transfer.key && chmod 640 /etc/bind/transfer.key'
echo "$KEY_NS1" | "$RT" exec -i "$C_PC" bash -c 'cat > /root/transfer.key && chmod 600 /root/transfer.key'

# 3) En ns2: configurar secundario con TSIG y arrancar named
"$RT" exec -i "$C_NS2" bash -s <<'SOL'
set -e
cat > /etc/bind/named.conf.options <<'FIN'
options {
    directory "/var/cache/bind";
    listen-on { any; };
    listen-on-v6 { none; };
    recursion no;
    allow-transfer { none; };
};
FIN

cat > /etc/bind/named.conf.local <<'FIN'
include "/etc/bind/transfer.key";

server 10.25.0.1 {
    keys { transfer-key; };
};

zone "lab.local" {
    type secondary;
    primaries { 10.25.0.1; };
    file "/var/cache/bind/db.lab.local";
};
FIN

named-checkconf
named -4 -u bind -L /tmp/named.log

# esperar a que llegue la transferencia inicial
for i in $(seq 1 20); do
  dig @127.0.0.1 lab.local SOA +short 2>/dev/null | grep -q ns1.lab.local && break
  sleep 1
done
SOL
