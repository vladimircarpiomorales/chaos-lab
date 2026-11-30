#!/usr/bin/env bash
# Solución e2e de red-rpfilter-asimetrico (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh

# 1) h1: rp_filter en modo loose (2) para aceptar el retorno asimétrico sin desactivar la comprobación
"$RT" exec -i "$C_H1" bash -s <<'SOL'
sysctl -w net.ipv4.conf.all.rp_filter=2 >/dev/null
sysctl -w net.ipv4.conf.eth1.rp_filter=2 >/dev/null
SOL

# 2) r1: permitir el tráfico nuevo de h1 hacia el puerto 80 de srv
"$RT" exec -i "$C_R1" bash -s <<'SOL'
nft add rule inet filtro forward iifname eth0 oifname eth1 tcp dport 80 accept
SOL

# 3) r2: habilitar el reenvío de la vuelta
"$RT" exec "$C_R2" sysctl -w net.ipv4.ip_forward=1 >/dev/null
