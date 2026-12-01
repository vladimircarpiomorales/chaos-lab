#!/usr/bin/env bash
# Solución e2e de lpic2-vm-lvm (nodo VM): entra como root por la consola serie (ttyS0), corrige el filtro de lvm.conf,
# crea el PV, amplía aula/datos a 600 MiB en caliente (-r), crea la instantánea de 80 MiB y REINICIA. Variantes (SOL=…):
#   chapuza   pvcreate/vgextend saltándose el filtro con --config y el filtro sin corregir: no debe aprobar.
for _ in $(seq 1 30); do "$RT" exec "$C_VM" tail -n 10 /run/vm/serial.log | grep -q 'login:' && break; sleep 1; done
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
        'C="devices { filter = [ \"a|.*|\" ] }" && pvcreate -q --config "$C" /dev/vdb2 && vgextend --config "$C" aula /dev/vdb2 && lvextend --config "$C" -r -L 600M aula/datos && lvcreate --config "$C" -s -L 80M -n datos-snap aula/datos && sync && echo __SOL_OK__'
    for _ in $(seq 1 60); do "$RT" exec "$C_VM" grep -q '__SOL_OK__' /run/vm/serial.log && break; sleep 1; done
    exit 0
fi
"$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
    'sed -i "/^[[:space:]]*filter = \[ \"a|\^\/dev\/vda|\"/d" /etc/lvm/lvm.conf && pvcreate -q /dev/vdb2 && vgextend aula /dev/vdb2 && lvextend -r -L 600M aula/datos && lvcreate -s -L 80M -n datos-snap aula/datos && sync && systemctl reboot'
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 8
