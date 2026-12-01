#!/usr/bin/env bash
# Solución e2e de lpic2-vm-lvm (nodo VM): el filtro de lvm.conf oculta /dev/vdb2. Se corrige el filtro (sin sustituir el fichero), se crea el PV, se añade
# al grupo, se amplía el volumen a 600 MiB con el sistema de ficheros en caliente (-r) y se crea la instantánea de 80 MiB; se REINICIA para comprobar
# que todo sigue. Variantes (SOL=…):
#   chapuza   pvcreate/vgextend saltándose el filtro con --config y el filtro sin corregir (LVM de verdad no ve la partición): no debe aprobar.
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-ssh 'set -e; C="devices { filter = [ \"a|.*|\" ] }"; pvcreate -q --config "$C" /dev/vdb2; vgextend --config "$C" aula /dev/vdb2; lvextend --config "$C" -r -L 600M aula/datos; lvcreate --config "$C" -s -L 80M -n datos-snap aula/datos; sync'
    exit 0
fi
"$RT" exec -i "$C_VM" vm-ssh 'bash -s' <<'FIX'
set -e
sed -i '/^[[:space:]]*filter = \[ "a|^\/dev\/vda|"/d' /etc/lvm/lvm.conf
pvcreate -q /dev/vdb2
vgextend aula /dev/vdb2
lvextend -r -L 600M aula/datos
lvcreate -s -L 80M -n datos-snap aula/datos
sync
FIX
"$RT" exec "$C_VM" vm-ssh 'systemctl reboot' || true
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 8
