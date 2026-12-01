#!/usr/bin/env bash
# Solución e2e de lpic2-vm-raid (nodo VM): entra como root por la consola serie (ttyS0), lee el UUID real con
# `mdadm --examine --scan`, ensambla el RAID1, reincorpora vdb2, actualiza mdadm.conf e initramfs, persiste en fstab
# y REINICIA para comprobar que el array vuelve ensamblado solo. Variantes (SOL=…):
#   chapuza   ensambla, reañade y monta a mano, sin tocar mdadm.conf, initramfs ni fstab (no persiste): no debe aprobar.
for _ in $(seq 1 30); do "$RT" exec "$C_VM" tail -n 10 /run/vm/serial.log | grep -q 'login:' && break; sleep 1; done
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
        'mdadm --assemble --run /dev/md0 /dev/vdb1 && mdadm /dev/md0 --add /dev/vdb2 && { mdadm --wait /dev/md0 || true; } && mount /dev/md0 /srv/datos && sync && echo __SOL_OK__'
    for _ in $(seq 1 60); do "$RT" exec "$C_VM" grep -q '__SOL_OK__' /run/vm/serial.log && break; sleep 1; done
    exit 0
fi
"$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
    'mdadm --examine --scan > /tmp/arrays.conf && grep -q ^ARRAY /tmp/arrays.conf && printf "HOMEHOST <system>\nMAILADDR root\n" > /etc/mdadm/mdadm.conf && cat /tmp/arrays.conf >> /etc/mdadm/mdadm.conf && mdadm --assemble --scan --run && M=$(awk "/^md/{print \"/dev/\"\$1; exit}" /proc/mdstat) && test -n "$M" && mdadm "$M" --add /dev/vdb2 && { mdadm --wait "$M" || true; } && grep -q "\[UU\]" /proc/mdstat && update-initramfs -u && echo "LABEL=DATOS /srv/datos ext4 defaults 0 2" >> /etc/fstab && systemctl daemon-reload && mount /srv/datos && sync && systemctl reboot'
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 45   # mdadm-last-resort espera hasta 30 s si algún miembro tarda
