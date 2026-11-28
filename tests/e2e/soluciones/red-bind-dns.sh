#!/usr/bin/env bash
# Solución e2e de red-bind-dns (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh
# Primario: zona directa e inversa y allow-transfer solo para el secundario
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
cat > /etc/bind/db.lab.local <<'FIN'
$TTL 300
@       IN  SOA ns1.lab.local. admin.lab.local. (
                2026110101 3600 600 86400 300 )
        IN  NS  ns1.lab.local.
        IN  NS  ns2.lab.local.
        IN  MX  10 mail.lab.local.

ns1     IN  A   10.18.1.1
ns2     IN  A   10.18.1.2
pc      IN  A   10.18.1.10
www     IN  A   10.18.1.1
mail    IN  A   10.18.1.1
intranet IN CNAME www
FIN
cat > /etc/bind/db.10.18.1 <<'FIN'
$TTL 300
@       IN  SOA ns1.lab.local. admin.lab.local. (
                2026110101 3600 600 86400 300 )
        IN  NS  ns1.lab.local.
        IN  NS  ns2.lab.local.

1       IN  PTR ns1.lab.local.
2       IN  PTR ns2.lab.local.
10      IN  PTR pc.lab.local.
FIN
cat > /etc/bind/named.conf.local <<'FIN'
zone "lab.local" {
    type primary;
    file "/etc/bind/db.lab.local";
    allow-transfer { 10.18.1.2; };
    also-notify { 10.18.1.2; };
};

zone "1.18.10.in-addr.arpa" {
    type primary;
    file "/etc/bind/db.10.18.1";
    allow-transfer { 10.18.1.2; };
    also-notify { 10.18.1.2; };
};
FIN
named-checkconf
named-checkzone lab.local /etc/bind/db.lab.local
named-checkzone 1.18.10.in-addr.arpa /etc/bind/db.10.18.1
named -4 -u bind -L /tmp/named.log
sleep 2
SOL

# Secundario: copia las dos zonas del primario
"$RT" exec -i "$C_NS2" bash -s <<'SOL'
cat > /etc/bind/named.conf.local <<'FIN'
zone "lab.local" {
    type secondary;
    primaries { 10.18.1.1; };
    file "/var/cache/bind/db.lab.local";
};

zone "1.18.10.in-addr.arpa" {
    type secondary;
    primaries { 10.18.1.1; };
    file "/var/cache/bind/db.10.18.1";
};
FIN
named-checkconf
named -4 -u bind -L /tmp/named.log
# la primera transferencia puede tardar unos segundos
for i in $(seq 1 20); do
  dig +short @127.0.0.1 www.lab.local 2>/dev/null | grep -qx 10.18.1.1 && break
  sleep 1
done
SOL
