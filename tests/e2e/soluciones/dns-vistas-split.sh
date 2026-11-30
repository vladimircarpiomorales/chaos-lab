#!/usr/bin/env bash
# Solución e2e de dns-vistas-split (pack dnslab)

# 1) ns1: vistas, logging, versión oculta y zona externa
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
set -e
cat > /etc/bind/named.conf.options <<'FIN'
acl "red-interna" { 127.0.0.1; ::1; 10.10.10.0/24; fd00:10::/64; 172.16.20.20; };

options {
    directory "/var/cache/bind";
    listen-on    { 127.0.0.1; 10.10.10.10; 172.16.20.10; };
    listen-on-v6 { ::1; fd00:10::10; };

    allow-query { any; };
    allow-transfer { none; };

    forwarders { 1.1.1.1; 9.9.9.9; };
    forward first;

    dnssec-validation auto;
    validate-except { "corp.lab"; };

    version "no disponible";
    hostname none;
    server-id none;
};

logging {
    channel consultas {
        file "/var/log/named/consultas.log" versions 3 size 5m;
        severity info;
        print-time yes;
        print-category yes;
    };
    channel transferencias {
        file "/var/log/named/transferencias.log" versions 3 size 5m;
        severity info;
        print-time yes;
    };
    category queries   { consultas; };
    category xfer-out  { transferencias; };
    category notify    { transferencias; };
};
FIN
cat > /etc/bind/named.conf <<'FIN'
include "/etc/bind/named.conf.options";
include "/etc/bind/named.conf.local";
FIN
cat > /etc/bind/named.conf.local <<'FIN'
include "/etc/bind/ns1-ns2.key";

view "interna" {
    match-clients { red-interna; };
    recursion yes;
    allow-recursion { red-interna; };

    include "/etc/bind/named.conf.root-hints";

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
};

view "externa" {
    match-clients { any; };
    recursion no;

    zone "corp.lab" {
        type primary;
        file "/etc/bind/zonas/db.corp.lab.externa";
        allow-transfer { none; };
    };
};
FIN
cat > /etc/bind/zonas/db.corp.lab.externa <<'FIN'
$TTL 1h
$ORIGIN corp.lab.
@   IN  SOA ns1.corp.lab. hostmaster.corp.lab. ( 2026110301 1h 15m 1w 5m )
        IN  NS      ns1
        IN  MX  10  correo
        IN  TXT     "v=spf1 mx -all"
ns1     IN  A       172.16.20.10
correo  IN  A       203.0.113.25
portal  IN  A       203.0.113.50
www     IN  CNAME   portal
FIN
named-checkconf -z
named-svc restart
SOL

# 2) ns2: versión oculta + pasar a chroot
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
	version "no disponible";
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
named-svc stop >/dev/null
rm -f /var/named/slaves/db.*
named-chroot start
for i in $(seq 1 40); do [ -s /var/named/slaves/db.172.16.20 ] && break; sleep 1; done
[ -s /var/named/slaves/db.172.16.20 ]
SOL

# 3) ext: resolv.conf clásico
"$RT" exec -i "$C_EXT" bash -s <<'SOL'
printf 'nameserver 172.16.20.10\nsearch corp.lab\noptions timeout:2 attempts:2 ndots:1\n' > /etc/resolv.conf
SOL
