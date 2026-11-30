#!/usr/bin/env bash
# Solución e2e de dns-primario-zonas (pack dnslab); la ejecuta tests/e2e/dnslab_seco.sh
# Escrita a mano (no con dnslab-fase 1): así el corrector se prueba contra una solución independiente.

# 1) ns1: opciones, zonas y arranque
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
set -e
mkdir -p /etc/bind/zonas
cat > /etc/bind/named.conf.options <<'FIN'
acl "red-interna" { 127.0.0.1; ::1; 10.10.10.0/24; fd00:10::/64; };
options {
    directory "/var/cache/bind";
    listen-on    { 127.0.0.1; 10.10.10.10; };
    listen-on-v6 { ::1; fd00:10::10; };
    allow-query { any; };
    recursion yes;
    allow-recursion { red-interna; };
    allow-transfer { none; };
    dnssec-validation auto;
    validate-except { "corp.lab"; };
};
FIN
cat > /etc/bind/named.conf.local <<'FIN'
zone "corp.lab" {
    type primary;
    file "/etc/bind/zonas/db.corp.lab";
};
zone "10.10.10.in-addr.arpa" {
    type primary;
    file "/etc/bind/zonas/db.10.10.10";
};
zone "0.0.0.0.0.0.0.0.0.1.0.0.0.0.d.f.ip6.arpa" {
    type primary;
    file "/etc/bind/zonas/db.fd00-10";
};
FIN
cat > /etc/bind/zonas/db.corp.lab <<'FIN'
$TTL 1h
$ORIGIN corp.lab.
@   IN  SOA ns1.corp.lab. hostmaster.corp.lab. ( 2026110301 1h 15m 1w 5m )
        IN  NS      ns1
        IN  NS      ns2
        IN  MX  10  correo
        IN  TXT     "v=spf1 mx -all"
ns1     IN  A       10.10.10.10
        IN  AAAA    fd00:10::10
ns2     IN  A       10.10.10.11
        IN  AAAA    fd00:10::11
cli     IN  A       10.10.10.100
        IN  AAAA    fd00:10::100
correo  IN  A       10.10.10.25
ldap    IN  A       10.10.10.30
portal  IN  A       10.10.10.50
intranet IN CNAME   portal
www     IN  CNAME   portal
_ldap._tcp  IN SRV  10 100 389 ldap
$GENERATE 101-120 pc-$ IN A 10.10.10.$
FIN
cat > /etc/bind/zonas/db.10.10.10 <<'FIN'
$TTL 1h
@   IN  SOA ns1.corp.lab. hostmaster.corp.lab. ( 2026110301 1h 15m 1w 5m )
        IN  NS  ns1.corp.lab.
        IN  NS  ns2.corp.lab.
10      IN  PTR ns1.corp.lab.
11      IN  PTR ns2.corp.lab.
25      IN  PTR correo.corp.lab.
30      IN  PTR ldap.corp.lab.
50      IN  PTR portal.corp.lab.
100     IN  PTR cli.corp.lab.
$GENERATE 101-120 $ IN PTR pc-$.corp.lab.
FIN
cat > /etc/bind/zonas/db.fd00-10 <<'FIN'
$TTL 1h
@   IN  SOA ns1.corp.lab. hostmaster.corp.lab. ( 2026110301 1h 15m 1w 5m )
        IN  NS  ns1.corp.lab.
        IN  NS  ns2.corp.lab.
0.1.0.0.0.0.0.0.0.0.0.0.0.0.0.0     IN  PTR ns1.corp.lab.
1.1.0.0.0.0.0.0.0.0.0.0.0.0.0.0     IN  PTR ns2.corp.lab.
0.0.1.0.0.0.0.0.0.0.0.0.0.0.0.0     IN  PTR cli.corp.lab.
FIN
chown -R root:bind /etc/bind/zonas
named-checkconf -z >/dev/null
named-svc start
SOL

# 2) cli: usar ns1 y completar con el dominio de búsqueda
"$RT" exec -i "$C_CLI" bash -s <<'SOL'
printf 'search corp.lab\nnameserver 10.10.10.10\n' > /etc/resolv.conf
SOL
