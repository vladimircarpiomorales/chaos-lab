#!/usr/bin/env bash
# Solución e2e de lpic2-vm-copias (nodo VM): copias con tar, sfdisk y dd, y regla de udev para el readahead de vdb; se REINICIA para comprobar que
# la regla persiste. Variantes (SOL=…):
#   chapuza   las tres copias bien, pero el readahead solo en vivo con `blockdev --setra` (se pierde al reiniciar): no debe aprobar.
COPIAS='set -e
tar -C /srv -cpf /srv/backups/datos.tar datos
sfdisk -d /dev/vdb > /srv/backups/vdb.sfdisk
dd if=/dev/vdb of=/srv/backups/vdb.mbr bs=512 count=1 status=none'
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-ssh "$COPIAS; blockdev --setra 2048 /dev/vdb; sync"
    exit 0
fi
"$RT" exec "$C_VM" vm-ssh "$COPIAS
echo 'SUBSYSTEM==\"block\", KERNEL==\"vdb\", ACTION==\"add|change\", ATTR{queue/read_ahead_kb}=\"1024\"' > /etc/udev/rules.d/60-readahead.rules
udevadm control --reload
udevadm trigger --subsystem-match=block --action=change
udevadm settle
sync"
"$RT" exec "$C_VM" vm-ssh 'systemctl reboot' || true
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 5
