#!/usr/bin/env bash
# Solución e2e de lpic1-vm-fstab (nodo VM): la VM está en la consola de emergencia (fstab con UUID inexistente y noexec).
# Se teclea por la consola serie y se reinicia (para comprobar que persiste).
# SOL=chapuza: «arreglar» con nofail (la VM arranca, pero el disco no se monta): no debe aprobar.
if [ "${SOL:-}" = chapuza ]; then
    ARREGLO='sed -i "s#,x-systemd.device-timeout=10s#,nofail,x-systemd.device-timeout=10s#" /etc/fstab'
else
    ARREGLO='sed -i "s#^UUID=aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee /srv/datos ext4 .*#LABEL=DATOS /srv/datos ext4 defaults 0 2#" /etc/fstab'
fi
"$RT" exec "$C_VM" vm-teclear -d 3 \
    'root' \
    'mount -o remount,rw /' \
    "$ARREGLO" \
    'sync' \
    'systemctl reboot'
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 3
