#!/usr/bin/env bash
# Solución e2e de dns-secundario-tsig (pack dnslab)

# 1) ns1: clave TSIG y allow-transfer en las tres zonas
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
set -e
tsig-keygen -a hmac-sha256 ns1-ns2 > /etc/bind/ns1-ns2.key
chown root:bind /etc/bind/ns1-ns2.key
chmod 640 /etc/bind/ns1-ns2.key
cat > /etc/bind/named.conf.local <<'FIN'
include "/etc/bind/ns1-ns2.key";

zone "corp.lab" {
    type primary;
    file "/etc/bind/zonas/db.corp.lab";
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
FIN
named-checkconf
rndc reconfig
SOL

# 2) copiar la clave a ns2
"$RT" exec -i "$C_NS1" cat /etc/bind/ns1-ns2.key | "$RT" exec -i "$C_NS2" install -D -o root -g named -m 640 /dev/stdin /etc/named/ns1-ns2.key

# 3) ns2: named.conf de secundario, firewalld y arranque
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

include "/etc/named.rfc1912.zones";
include "/etc/named.root.key";
FIN
chown root:named /etc/named.conf
chmod 640 /etc/named.conf
rm -f /var/named/slaves/db.*
firewall-cmd -q --permanent --add-service=dns
firewall-cmd -q --reload
named-checkconf
named-svc start
for i in $(seq 1 40); do [ -s /var/named/slaves/db.fd00-10 ] && break; sleep 1; done
[ -s /var/named/slaves/db.fd00-10 ]
SOL

# 4) cli: usar también ns2
"$RT" exec -i "$C_CLI" bash -s <<'SOL'
printf 'search corp.lab\nnameserver 10.10.10.10\nnameserver 10.10.10.11\n' > /etc/resolv.conf
SOL
