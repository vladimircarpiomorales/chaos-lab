#!/usr/bin/env bash
# Solución e2e de ipv6-averia-rdnss-bind
# SOL=dir prueba la alternativa válida: listen-on-v6 con la dirección concreta en lugar de any
# SOL=default_lft prueba la alternativa válida: RDNSS sin AdvRDNSSLifetime explícito (valor por defecto de radvd)
set -euo pipefail

if [ "${SOL:-any}" = "default_lft" ]; then
  "$RT" exec -i "$C_R" bash -s <<'SOL'
cat > /etc/radvd.conf <<'EOF'
interface eth0 {
    AdvSendAdvert on;
    MinRtrAdvInterval 3;
    MaxRtrAdvInterval 10;
    AdvDefaultLifetime 30;
    RDNSS 3fff:570:0:53::35 { };
    prefix 3fff:570:1:1::/64 {
        AdvOnLink on;
        AdvAutonomous on;
        AdvValidLifetime 300;
        AdvPreferredLifetime 150;
    };
};
EOF
pkill -x radvd 2>/dev/null || :
sleep 1
radvd -u radvd
for i in $(seq 1 20); do pgrep -x radvd >/dev/null && break; sleep 0.5; done
SOL
else
  "$RT" exec -i "$C_R" bash -s <<'SOL'
sed -i 's/RDNSS 3fff:570:0:53::9 {/RDNSS 3fff:570:0:53::35 {/' /etc/radvd.conf
pkill -x radvd 2>/dev/null || :
sleep 1
radvd -u radvd
for i in $(seq 1 20); do pgrep -x radvd >/dev/null && break; sleep 0.5; done
SOL
fi

if [ "${SOL:-any}" = "dir" ]; then
  LISTEN_VAL="3fff:570:0:53::35"
else
  LISTEN_VAL="any"
fi

"$RT" exec -i "$C_DNS" bash -s "$LISTEN_VAL" <<'SOL'
val="$1"
sed -i "s/listen-on-v6 { none; };/listen-on-v6 { ${val}; };/" /etc/bind/named.conf.options
rndc reload
for i in $(seq 1 20); do
  dig -6 +short +time=1 +tries=1 @3fff:570:0:53::35 AAAA intranet.lab.example 2>/dev/null | grep -qx '3fff:570:0:53::80' && break
  sleep 0.5
done
SOL

"$RT" exec -i "$C_PC" bash -s <<'SOL'
for i in $(seq 1 15); do
  rdisc6 -1 -w 2500 eth0 2>/dev/null | grep -qi 'Recursive DNS server.*3fff:570:0:53::35' && break
  sleep 1
done
SOL
