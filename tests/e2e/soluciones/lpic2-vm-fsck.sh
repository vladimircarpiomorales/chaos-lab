#!/usr/bin/env bash
# Solución e2e de lpic2-vm-fsck (nodo VM): superbloque principal de /dev/vdb1 destruido. Se localiza una copia con `mke2fs -n` (no escribe nada),
# se repara con e2fsck -b, se ajusta con tune2fs y se persiste en fstab; se REINICIA para comprobar que monta solo. Variantes (SOL=…):
#   chapuza   formatear de nuevo la partición (el disco «funciona», pero se pierde la marca): no debe aprobar.
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-ssh 'set -e; mkfs.ext4 -q -F -L DATOS /dev/vdb1; tune2fs -m 10 -c 0 -i 0 /dev/vdb1 >/dev/null; echo "LABEL=DATOS /srv/datos ext4 defaults 0 2" >> /etc/fstab; systemctl daemon-reload; mount /srv/datos; sync'
    exit 0
fi
"$RT" exec -i "$C_VM" vm-ssh 'bash -s' <<'FIX'
set -e
B=$(mke2fs -n /dev/vdb1 2>/dev/null | awk '/^Superblock backups/{getline; gsub(/[ \t,]+/, " "); print $1; exit}')
test -n "$B"
e2fsck -b "$B" -y /dev/vdb1 || [ $? -le 1 ]
tune2fs -m 10 -c 0 -i 0 /dev/vdb1
echo 'LABEL=DATOS /srv/datos ext4 defaults 0 2' >> /etc/fstab
systemctl daemon-reload
mount /srv/datos
sync
FIX
"$RT" exec "$C_VM" vm-ssh 'systemctl reboot' || true
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 5
