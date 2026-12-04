#!/usr/bin/env bash
# Solución e2e de ipv6-averia-ospf6-router-id (pack ipv6, redes manuales)
# Por defecto configura r3 con vtysh (router-id 0.0.0.3, area 0).
# SOL=id_alternativo prueba una variante válida: otro router-id (0.0.0.30), area 0.0.0.0 y carga desde /etc/frr/frr.conf.
set -euo pipefail

RID="0.0.0.3"
AREA="0"
if [ "${SOL:-}" = "id_alternativo" ]; then
  RID="0.0.0.30"
  AREA="0.0.0.0"
  "$RT" exec -i -e RID="$RID" -e AREA="$AREA" "$C_R3" bash -s <<'SOL'
cat > /etc/frr/frr.conf <<EOF
frr defaults traditional
hostname r3
log file /var/log/frr/frr.log
!
interface lo
 ipv6 ospf6 area ${AREA}
exit
!
interface eth0
 ipv6 ospf6 area ${AREA}
 ipv6 ospf6 network point-to-point
exit
!
interface eth1
 ipv6 ospf6 area ${AREA}
 ipv6 ospf6 network point-to-point
exit
!
interface eth2
 ipv6 ospf6 area ${AREA}
 ipv6 ospf6 passive
exit
!
router ospf6
 ospf6 router-id ${RID}
exit
!
EOF
vtysh -f /etc/frr/frr.conf
vtysh -c "clear ipv6 ospf6 process"
SOL
else
  "$RT" exec -i -e RID="$RID" -e AREA="$AREA" "$C_R3" bash -s <<'SOL'
vtysh \
  -c "conf t" \
  -c "interface lo" \
  -c "ipv6 ospf6 area ${AREA}" \
  -c "exit" \
  -c "router ospf6" \
  -c "ospf6 router-id ${RID}" \
  -c "end" \
  -c "write memory"
vtysh -c "clear ipv6 ospf6 process"
SOL
fi

# Espera a que r1 y r2 formen vecindad Full con el router-id nuevo y aprendan lan3 y la loopback de r3
for r in R1 R2; do
  C="C_$r"
  for i in $(seq 1 30); do
    if "$RT" exec "${!C}" bash -c "
      timeout 5 vtysh -c 'show ipv6 ospf6 neighbor' 2>/dev/null | awk '\$1 == \"$RID\" && \$4 ~ /^Full\\//' | grep -q . &&
      ip -6 route show 3fff:530:3:1::/64 2>/dev/null | grep -q 'proto ospf' &&
      ip -6 route show 3fff:530::3 2>/dev/null | grep -q 'proto ospf'
    "; then
      break
    fi
    sleep 1
  done
done

# Espera también a que r3 instale la ruta hacia lan1
for i in $(seq 1 20); do
  "$RT" exec "$C_R3" bash -c "ip -6 route show 3fff:530:1:1::/64 2>/dev/null | grep -q 'proto ospf'" && break
  sleep 1
done
