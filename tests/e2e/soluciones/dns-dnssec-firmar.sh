#!/usr/bin/env bash
# Solución e2e de dns-dnssec-firmar (pack dnslab)

# 1) ns1: generar claves, subir serial, firmar y servir el .signed
"$RT" exec -i "$C_NS1" bash -s <<'SOL'
set -e
cd /etc/bind/zonas
mkdir -p claves
dnssec-keygen -K claves -a ECDSAP256SHA256 -n ZONE corp.lab >/dev/null 2>&1
dnssec-keygen -K claves -a ECDSAP256SHA256 -f KSK -n ZONE corp.lab >/dev/null 2>&1
perl -0pi -e 's/\b(20\d{8})\b/$1+1/e' db.corp.lab
dnssec-signzone -S -K claves -N keep -o corp.lab -f db.corp.lab.signed db.corp.lab >/dev/null 2>&1
chown -R root:bind /etc/bind/zonas
chmod 750 claves
cat > /etc/bind/named.conf.local <<'FIN'
include "/etc/bind/ns1-ns2.key";

view "interna" {
    match-clients { red-interna; };
    recursion yes;
    allow-recursion { red-interna; };

    include "/etc/bind/named.conf.root-hints";

    zone "corp.lab" {
        type primary;
        file "/etc/bind/zonas/db.corp.lab.signed";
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
named-checkconf -z
rndc reconfig
rndc reload >/dev/null
SOL

# 2) extraer la KSK como trust anchor
ANCLA=$("$RT" exec "$C_NS1" bash -c '
awk '\''/DNSKEY/ && !/^;/ {
    for (i=1; i<=NF; i++) if ($i == "DNSKEY") j = i;
    if ($(j+1) != 257) next;
    k = "";
    for (i=j+4; i<=NF; i++) k = k $i;
    printf "trust-anchors {\n    corp.lab. static-key %s %s %s \"%s\";\n};\n", $(j+1), $(j+2), $(j+3), k
}'\'' /etc/bind/zonas/claves/Kcorp.lab.*.key')

# 3) dev: trust anchor, quitar validate-except y reiniciar
printf '%s\n' "$ANCLA" | "$RT" exec -i "$C_DEV" install -o root -g bind -m 644 /dev/stdin /etc/bind/corp.lab.anchor
"$RT" exec -i "$C_DEV" bash -s <<'SOL'
set -e
cat > /etc/bind/named.conf.options <<'FIN'
include "/etc/bind/corp.lab.anchor";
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
};
FIN
named-checkconf
named-svc restart
SOL

# 4) cli: trust anchor para delv
printf '%s\n' "$ANCLA" | "$RT" exec -i "$C_CLI" install -m 644 /dev/stdin /etc/corp.lab.anchor

# 5) ns2: esperar a que llegue la zona firmada
"$RT" exec "$C_NS2" bash -c '
for i in $(seq 1 40); do grep -q RRSIG /var/named/slaves/db.corp.lab && exit 0; sleep 1; done
exit 1'
