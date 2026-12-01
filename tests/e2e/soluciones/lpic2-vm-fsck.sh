#!/usr/bin/env bash
# Solución e2e de lpic2-vm-fsck (nodo VM): entra como root por la consola serie (ttyS0), localiza un superbloque de
# respaldo con `mke2fs -n`, repara con e2fsck -b, ajusta con tune2fs, persiste en fstab y REINICIA. Variantes (SOL=…):
#   chapuza   formatear de nuevo la partición (el disco «funciona», pero se pierde la marca): no debe aprobar.
for _ in $(seq 1 30); do "$RT" exec "$C_VM" tail -n 10 /run/vm/serial.log | grep -q 'login:' && break; sleep 1; done
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
        'mkfs.ext4 -q -F -L DATOS /dev/vdb1 && tune2fs -m 10 -c 0 -i 0 /dev/vdb1 >/dev/null && echo "LABEL=DATOS /srv/datos ext4 defaults 0 2" >> /etc/fstab && systemctl daemon-reload && mount /srv/datos && sync && echo __SOL_OK__'
    for _ in $(seq 1 30); do "$RT" exec "$C_VM" grep -q '__SOL_OK__' /run/vm/serial.log && break; sleep 1; done
    exit 0
fi
"$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
    'B=$(mke2fs -n /dev/vdb1 2>/dev/null | awk "/^Superblock backups/{getline; gsub(/[ \t,]+/, \" \"); print \$1; exit}") && test -n "$B" && { e2fsck -b "$B" -y /dev/vdb1 || [ $? -le 1 ]; } && tune2fs -m 10 -c 0 -i 0 /dev/vdb1 && echo "LABEL=DATOS /srv/datos ext4 defaults 0 2" >> /etc/fstab && systemctl daemon-reload && mount /srv/datos && sync && systemctl reboot'
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 5
