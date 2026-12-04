#!/usr/bin/env bash
# Solución e2e de ipv6-averia-dos-routers
# SOL=r1_high prueba la alternativa válida: subir preferencia en r1 a high en lugar de bajar r2 a low
set -euo pipefail

if [ "${SOL:-r2_low}" = "r1_high" ]; then
  "$RT" exec -i "$C_R1" bash -s <<'SOL'
sed -i 's/AdvDefaultPreference medium;/AdvDefaultPreference high;/' /etc/radvd.conf
pkill -x radvd 2>/dev/null || :
sleep 1
radvd -u radvd
for i in $(seq 1 20); do pgrep -x radvd >/dev/null && break; sleep 1; done
SOL
else
  "$RT" exec -i "$C_R2" bash -s <<'SOL'
sed -i 's/AdvDefaultPreference medium;/AdvDefaultPreference low;/' /etc/radvd.conf
pkill -x radvd 2>/dev/null || :
sleep 1
radvd -u radvd
for i in $(seq 1 20); do pgrep -x radvd >/dev/null && break; sleep 1; done
SOL
fi

for r in PC1 PC2; do
  C="C_$r"
  "$RT" exec -i "${!C}" bash -s <<'SOL'
for i in $(seq 1 10); do
  rdisc6 -r 1 -w 2500 eth0 >/dev/null 2>&1 || :
  ip -6 route get 2001:db8:ffff::80 2>/dev/null | grep -q 'via fe80::ff:fe00:4201 ' && break
  sleep 1
done
SOL
done
