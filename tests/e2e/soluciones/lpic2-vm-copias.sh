#!/usr/bin/env bash
# Solución e2e de lpic2-vm-copias (nodo VM): entra como root por la consola serie (ttyS0), hace las copias con tar, sfdisk
# y dd, crea la regla udev para el readahead de vdb y REINICIA para comprobar que persiste. Variantes (SOL=…):
#   chapuza   las tres copias bien, pero el readahead solo en vivo con `blockdev --setra` (se pierde al reiniciar): no debe aprobar.
for _ in $(seq 1 30); do "$RT" exec "$C_VM" tail -n 10 /run/vm/serial.log | grep -q 'login:' && break; sleep 1; done
COPIAS='tar -C /srv -cpf /srv/backups/datos.tar datos && sfdisk -d /dev/vdb > /srv/backups/vdb.sfdisk && dd if=/dev/vdb of=/srv/backups/vdb.mbr bs=512 count=1 status=none'
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
        "$COPIAS && blockdev --setra 2048 /dev/vdb && sync && echo __SOL_OK__"
    for _ in $(seq 1 30); do "$RT" exec "$C_VM" grep -q '__SOL_OK__' /run/vm/serial.log && break; sleep 1; done
    exit 0
fi
"$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
    "$COPIAS && echo 'SUBSYSTEM==\"block\", KERNEL==\"vdb\", ACTION==\"add|change\", ATTR{queue/read_ahead_kb}=\"1024\"' > /etc/udev/rules.d/60-readahead.rules && udevadm control --reload && udevadm trigger --subsystem-match=block --action=change && udevadm settle && sync && systemctl reboot"
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 5
