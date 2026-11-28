#!/usr/bin/env bash
# Solución e2e de red-vlan-trunk (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh
# 1) r1: una interfaz etiquetada por VLAN, con la IP de puerta de enlace de cada red y levantada
"$RT" exec "$C_R1" sh -c 'ip link add link eth0 name eth0.10 type vlan id 10
ip link add link eth0 name eth0.20 type vlan id 20
ip addr add 10.16.10.1/24 dev eth0.10
ip addr add 10.16.20.1/24 dev eth0.20
ip link set eth0.10 up
ip link set eth0.20 up'
# 2) sw: el puerto de pcB pasa de la VLAN 10 a la VLAN 20 (acceso, sin etiqueta)
"$RT" exec "$C_SW" sh -c 'bridge vlan del dev eth1 vid 10
bridge vlan add dev eth1 vid 20 pvid untagged'
# 3) pcB: dirección y ruta de la VLAN 20
"$RT" exec "$C_PCB" sh -c 'ip addr del 10.16.10.12/24 dev eth0
ip addr add 10.16.20.12/24 dev eth0
ip route replace 10.16.0.0/16 via 10.16.20.1'
