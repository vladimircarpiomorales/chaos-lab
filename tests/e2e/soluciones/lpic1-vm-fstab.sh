#!/usr/bin/env bash
# Solución e2e de lpic1-vm-fstab (nodo VM): la VM está en la consola de emergencia (fstab con UUID inexistente y noexec).
# Se teclea por la consola serie y se reinicia (para comprobar que persiste). Variantes (SOL=…):
#   chapuza        «arreglar» con nofail (la VM arranca, pero el disco no se monta): no debe aprobar.
#   noexec         arregla solo el UUID, deja noexec en fstab y lo quita EN VIVO con remount,exec: no debe aprobar.
#   default        arregla fstab y sale de emergencia con `systemctl default` SIN daemon-reload.
#   default-reload igual, con `systemctl daemon-reload` antes.
UUID_LINEA='^UUID=aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee /srv/datos ext4 .*'
case "${SOL:-}" in
    chapuza) ARREGLO='sed -i "s#,x-systemd.device-timeout=10s#,nofail,x-systemd.device-timeout=10s#" /etc/fstab';;
    noexec)  ARREGLO="sed -i \"s#$UUID_LINEA#LABEL=DATOS /srv/datos ext4 defaults,noexec 0 2#\" /etc/fstab";;
    *)       ARREGLO="sed -i \"s#$UUID_LINEA#LABEL=DATOS /srv/datos ext4 defaults 0 2#\" /etc/fstab";;
esac
case "${SOL:-}" in
    default) FIN='systemctl default';;
    noexec|default-reload) FIN='systemctl daemon-reload; systemctl default';;
    *)              FIN='systemctl reboot';;
esac
"$RT" exec "$C_VM" vm-teclear -d 3 \
    'root' \
    'mount -o remount,rw /' \
    "$ARREGLO" \
    'sync' \
    "$FIN"
if [ "$FIN" = 'systemctl reboot' ]; then
    "$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
else
    "$RT" exec "$C_VM" vm-esperar 240
    [ "${SOL:-}" = noexec ] && "$RT" exec "$C_VM" vm-ssh 'mount /srv/datos 2>/dev/null; mount -o remount,exec /srv/datos'
fi
sleep 3
