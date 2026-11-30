#!/usr/bin/env bash
# Solución e2e de dns-delegacion-glue (pack dnslab)

# 1) ns1: delegación + glue, zona inversa de la DMZ, forwarders vacíos en corp.lab
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
set -e
cat > /etc/bind/zonas/db.corp.lab <<'FIN'
$TTL 1h
$ORIGIN corp.lab.
@   IN  SOA ns1.corp.lab. hostmaster.corp.lab. ( 2026110302 1h 15m 1w 5m )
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
_ldap._tcp  IN  SRV 10 100 389 ldap
$GENERATE 101-120 pc-$ IN A 10.10.10.$
dev     IN  NS  ns1.dev
ns1.dev IN  A   172.16.20.20
FIN
cat > /etc/bind/zonas/db.172.16.20 <<'FIN'
$TTL 1h
@   IN  SOA ns1.corp.lab. hostmaster.corp.lab. ( 2026110301 1h 15m 1w 5m )
        IN  NS  ns1.corp.lab.
        IN  NS  ns2.corp.lab.
10      IN  PTR ns1.corp.lab.
20      IN  PTR ns1.dev.corp.lab.
FIN
cat > /etc/bind/named.conf.local <<'FIN'
include "/etc/bind/ns1-ns2.key";

zone "corp.lab" {
    type primary;
    file "/etc/bind/zonas/db.corp.lab";
    forwarders { };
    allow-transfer { key "ns1-ns2"; };
};

zone "10.10.10.in-addr.arpa" {
    type primary;
    file "/etc/bind/zonas/db.10.10.10";
    allow-transfer { key "ns1-ns2"; };
};

zone "0.0.0.0.0.0.0.0.0.1.0.0.0.0.d.f.ip6.arpa" {
    type primary;
    file "/etc/bind/zonas/db.fd00-10";
    allow-transfer { key "ns1-ns2"; };
};

zone "20.16.172.in-addr.arpa" {
    type primary;
    file "/etc/bind/zonas/db.172.16.20";
    allow-transfer { key "ns1-ns2"; };
};
FIN
named-checkconf -z
rndc reconfig
rndc reload corp.lab >/dev/null
SOL

# 2) ns2: zona DMZ esclava + forward dev.corp.lab
"$RT" exec -i "$C_NS2" bash -s <<'SOL'
set -e
cat > /etc/named.conf <<'FIN'
acl "red-interna" { 127.0.0.1; ::1; 10.10.10.0/24; fd00:10::/64; };

include "/etc/named/ns1-ns2.key";

options {
	listen-on port 53 { 127.0.0.1; 10.10.10.11; };
	listen-on-v6 port 53 { ::1; fd00:10::11; };
	directory 	"/var/named";
	dump-file 	"/var/named/data/cache_dump.db";
	statistics-file "/var/named/data/named_stats.txt";
	memstatistics-file "/var/named/data/named_mem_stats.txt";
	secroots-file	"/var/named/data/named.secroots";
	recursing-file	"/var/named/data/named.recursing";

	allow-query     { any; };
	recursion yes;
	allow-recursion { red-interna; };
	allow-transfer  { none; };

	forwarders { 1.1.1.1; 9.9.9.9; };

	dnssec-validation yes;
	validate-except { "corp.lab"; };

	managed-keys-directory "/var/named/dynamic";
	geoip-directory "/usr/share/GeoIP";

	pid-file "/run/named/named.pid";
	session-keyfile "/run/named/session.key";

	include "/etc/crypto-policies/back-ends/bind.config";
};

logging {
        channel default_debug {
                file "data/named.run";
                severity dynamic;
        };
};

zone "." IN {
	type hint;
	file "named.ca";
};

zone "corp.lab" IN {
	type slave;
	masters { 10.10.10.10 key "ns1-ns2"; fd00:10::10 key "ns1-ns2"; };
	file "slaves/db.corp.lab";
	masterfile-format text;
};

zone "10.10.10.in-addr.arpa" IN {
	type slave;
	masters { 10.10.10.10 key "ns1-ns2"; fd00:10::10 key "ns1-ns2"; };
	file "slaves/db.10.10.10";
	masterfile-format text;
};

zone "0.0.0.0.0.0.0.0.0.1.0.0.0.0.d.f.ip6.arpa" IN {
	type slave;
	masters { 10.10.10.10 key "ns1-ns2"; fd00:10::10 key "ns1-ns2"; };
	file "slaves/db.fd00-10";
	masterfile-format text;
};

zone "20.16.172.in-addr.arpa" IN {
	type slave;
	masters { 10.10.10.10 key "ns1-ns2"; fd00:10::10 key "ns1-ns2"; };
	file "slaves/db.172.16.20";
	masterfile-format text;
};

zone "dev.corp.lab" IN {
	type forward;
	forward only;
	forwarders { 10.10.10.10; };
};

include "/etc/named.rfc1912.zones";
include "/etc/named.root.key";
FIN
chown root:named /etc/named.conf
chmod 640 /etc/named.conf
named-checkconf
rndc reconfig
for i in $(seq 1 40); do [ -s /var/named/slaves/db.172.16.20 ] && grep -q ns1.dev /var/named/slaves/db.corp.lab && break; sleep 1; done
[ -s /var/named/slaves/db.172.16.20 ] && grep -q ns1.dev /var/named/slaves/db.corp.lab
SOL

# 3) dev: servidor del subdominio
"$RT" exec -i "$C_DEV" bash -s <<'SOL'
set -e
mkdir -p /etc/bind/zonas
cat > /etc/bind/named.conf.options <<'FIN'
acl "dmz" { 127.0.0.1; ::1; 172.16.20.0/24; };

options {
    directory "/var/cache/bind";
    listen-on    { 127.0.0.1; 172.16.20.20; };
    listen-on-v6 { ::1; };

    allow-query { any; };
    recursion yes;
    allow-recursion { dmz; };
    allow-transfer { none; };

    dnssec-validation auto;
    validate-except { "corp.lab"; };
};
FIN
cat > /etc/bind/named.conf.local <<'FIN'
zone "dev.corp.lab" {
    type primary;
    file "/etc/bind/zonas/db.dev.corp.lab";
};

zone "corp.lab" {
    type forward;
    forward only;
    forwarders { 172.16.20.10; };
};
FIN
cat > /etc/bind/zonas/db.dev.corp.lab <<'FIN'
$TTL 1h
$ORIGIN dev.corp.lab.
@   IN  SOA ns1.dev.corp.lab. hostmaster.dev.corp.lab. ( 2026110301 1h 15m 1w 5m )
        IN  NS  ns1
ns1     IN  A   172.16.20.20
git     IN  A   172.16.20.31
jenkins IN  A   172.16.20.32
wiki    IN  CNAME git
FIN
chown -R root:bind /etc/bind/zonas
named-checkconf -z
named-svc start
SOL
