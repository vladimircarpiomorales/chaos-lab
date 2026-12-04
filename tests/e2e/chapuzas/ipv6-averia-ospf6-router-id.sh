# Chapuzas típicas de ipv6-averia-ospf6-router-id: ninguna debe aprobar
CHAPUZAS=(rutas_estaticas redistribute_connected ipv4_en_r3 router_id_duplicado)

_esperar_vecino_r3() {
  local rid="$1"
  local i
  for i in $(seq 1 25); do
    if "$RT" exec "$C_R1" bash -c "timeout 5 vtysh -c 'show ipv6 ospf6 neighbor' 2>/dev/null | awk '\$1 == \"$rid\" && \$4 ~ /^Full\\//' | grep -q ." &&
       "$RT" exec "$C_R2" bash -c "timeout 5 vtysh -c 'show ipv6 ospf6 neighbor' 2>/dev/null | awk '\$1 == \"$rid\" && \$4 ~ /^Full\\//' | grep -q ."; then
      break
    fi
    sleep 1
  done
}

_limpiar_vecinos_r3_en_backbone() {
  "$RT" exec "$C_R1" vtysh -c "clear ipv6 ospf6 interface eth2" >/dev/null 2>&1 || true
  "$RT" exec "$C_R2" vtysh -c "clear ipv6 ospf6 interface eth1" >/dev/null 2>&1 || true
}

chapuza() {
  case "$1" in
  rutas_estaticas)
    # tapa el síntoma con rutas a mano: hay conectividad, pero sigue sin haber OSPFv3 válido ni rutas dinámicas
    "$RT" exec "$C_R1" bash -c 'ip -6 route replace 3fff:530:3:1::/64 via 3fff:530:0:13::3; ip -6 route replace 3fff:530::3/128 via 3fff:530:0:13::3'
    "$RT" exec "$C_R2" bash -c 'ip -6 route replace 3fff:530:3:1::/64 via 3fff:530:0:23::3; ip -6 route replace 3fff:530::3/128 via 3fff:530:0:23::3'
    "$RT" exec "$C_R3" bash -c 'ip -6 route replace 3fff:530:1:1::/64 via 3fff:530:0:13::1; ip -6 route replace 3fff:530::1/128 via 3fff:530:0:13::1'
    ;;
  redistribute_connected)
    # pone router-id pero saca la loopback por redistribución externa (E2) en vez de meter lo en el área 0
    "$RT" exec -i "$C_R3" bash -s <<'SOL'
vtysh \
  -c "conf t" \
  -c "router ospf6" \
  -c "ospf6 router-id 0.0.0.3" \
  -c "redistribute connected" \
  -c "end"
vtysh -c "clear ipv6 ospf6 process"
SOL
    _esperar_vecino_r3 "0.0.0.3"
    for i in $(seq 1 15); do
      "$RT" exec "$C_R1" bash -c "timeout 5 vtysh -c 'show ipv6 ospf6 route' 2>/dev/null | grep -q '3fff:530::3/128'" && break
      sleep 1
    done
    ;;
  ipv4_en_r3)
    # le añade una IPv4 global en lo para que ospf6d deduzca router-id solo: rompe la política solo-IPv6
    "$RT" exec -i "$C_R3" bash -s <<'SOL'
ip addr add 192.0.2.3/32 dev lo
vtysh \
  -c "conf t" \
  -c "interface lo" \
  -c "ipv6 ospf6 area 0" \
  -c "end"
vtysh -c "clear ipv6 ospf6 process"
SOL
    _esperar_vecino_r3 "192.0.2.3"
    for i in $(seq 1 15); do
      "$RT" exec "$C_R1" bash -c "ip -6 route show 3fff:530::3 2>/dev/null | grep -q 'proto ospf'" && break
      sleep 1
    done
    ;;
  router_id_duplicado)
    # copia el router-id de r1 (0.0.0.1) y mete lo en el área 0: colisión en el área
    "$RT" exec -i "$C_R3" bash -s <<'SOL'
vtysh \
  -c "conf t" \
  -c "interface lo" \
  -c "ipv6 ospf6 area 0" \
  -c "exit" \
  -c "router ospf6" \
  -c "ospf6 router-id 0.0.0.1" \
  -c "end"
vtysh -c "clear ipv6 ospf6 process"
SOL
    for i in $(seq 1 15); do
      "$RT" exec "$C_R2" bash -c "timeout 5 vtysh -c 'show ipv6 ospf6 neighbor' 2>/dev/null | awk '\$1 == \"0.0.0.1\" && \$6 ~ /^eth1\\[/ && \$4 ~ /^Full\\//' | grep -q ." && break
      sleep 1
    done
    ;;
  esac
}

limpia_chapuza() {
  case "$1" in
  rutas_estaticas)
    "$RT" exec "$C_R1" bash -c 'ip -6 route del 3fff:530:3:1::/64 via 3fff:530:0:13::3 2>/dev/null || true; ip -6 route del 3fff:530::3/128 via 3fff:530:0:13::3 2>/dev/null || true'
    "$RT" exec "$C_R2" bash -c 'ip -6 route del 3fff:530:3:1::/64 via 3fff:530:0:23::3 2>/dev/null || true; ip -6 route del 3fff:530::3/128 via 3fff:530:0:23::3 2>/dev/null || true'
    "$RT" exec "$C_R3" bash -c 'ip -6 route del 3fff:530:1:1::/64 via 3fff:530:0:13::1 2>/dev/null || true; ip -6 route del 3fff:530::1/128 via 3fff:530:0:13::1 2>/dev/null || true'
    ;;
  redistribute_connected)
    "$RT" exec "$C_R3" vtysh -c "conf t" -c "router ospf6" -c "no redistribute connected" -c "end" >/dev/null 2>&1 || true
    for i in $(seq 1 8); do
      "$RT" exec "$C_R1" vtysh -c "show ipv6 ospf6 database as-external detail" 2>/dev/null | grep -q "3fff:530::3/128" || break
      sleep 0.5
    done
    "$RT" exec -i "$C_R3" bash -s <<'SOL'
vtysh \
  -c "conf t" \
  -c "router ospf6" \
  -c "no ospf6 router-id" \
  -c "end"
vtysh -c "clear ipv6 ospf6 process"
SOL
    _limpiar_vecinos_r3_en_backbone
    ;;
  ipv4_en_r3)
    "$RT" exec -i "$C_R3" bash -s <<'SOL'
ip addr del 192.0.2.3/32 dev lo 2>/dev/null || true
vtysh \
  -c "conf t" \
  -c "interface lo" \
  -c "no ipv6 ospf6 area 0" \
  -c "end"
vtysh -c "clear ipv6 ospf6 process"
SOL
    _limpiar_vecinos_r3_en_backbone
    ;;
  router_id_duplicado)
    "$RT" exec -i "$C_R3" bash -s <<'SOL'
vtysh \
  -c "conf t" \
  -c "interface lo" \
  -c "no ipv6 ospf6 area 0" \
  -c "exit" \
  -c "router ospf6" \
  -c "no ospf6 router-id" \
  -c "end"
vtysh -c "clear ipv6 ospf6 process"
SOL
    _limpiar_vecinos_r3_en_backbone
    ;;
  esac
}
