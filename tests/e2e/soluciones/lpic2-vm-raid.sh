#!/usr/bin/env bash
# Solución e2e de lpic2-vm-raid (nodo VM): el array RAID1 está parado, falta un disco y mdadm.conf/initramfs son de otro array. Se lee el UUID real
# con `mdadm --examine --scan`, se ensambla, se reincorpora vdb2, se espera la sincronización, se actualiza mdadm.conf e initramfs, se persiste en fstab
# y se REINICIA para comprobar que el array vuelve ensamblado solo. Variantes (SOL=…):
#   chapuza   ensambla, reañade y monta a mano, sin tocar mdadm.conf, initramfs ni fstab (no persiste): no debe aprobar.
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-ssh 'set -e; mdadm --assemble --run /dev/md0 /dev/vdb1; mdadm /dev/md0 --add /dev/vdb2; mdadm --wait /dev/md0 || true; mount /dev/md0 /srv/datos; sync'
    exit 0
fi
"$RT" exec -i "$C_VM" vm-ssh 'bash -s' <<'FIX'
set -e
mdadm --examine --scan | tee /tmp/arrays.conf
grep -q ^ARRAY /tmp/arrays.conf
printf 'HOMEHOST <system>\nMAILADDR root\n' > /etc/mdadm/mdadm.conf
cat /tmp/arrays.conf >> /etc/mdadm/mdadm.conf
mdadm --assemble --scan --run
mdadm --detail --scan
M=$(awk '/^md/{print "/dev/"$1; exit}' /proc/mdstat)
test -n "$M"
mdadm "$M" --add /dev/vdb2
mdadm --wait "$M" || true
grep -q '\[UU\]' /proc/mdstat
update-initramfs -u
echo 'LABEL=DATOS /srv/datos ext4 defaults 0 2' >> /etc/fstab
systemctl daemon-reload
mount /srv/datos
sync
FIX
"$RT" exec "$C_VM" vm-ssh 'systemctl reboot' || true
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 45   # mdadm-last-resort espera hasta 30 s si algún miembro tarda
