#!/usr/bin/env bash
# Solución e2e de lpic2-vm-montajes (nodo VM): la unidad .mount apunta a una partición inexistente y la swap en fichero no tiene cabecera de swap
# (ni permisos seguros). Se arregla y se REINICIA para comprobar que ambos vuelven solos. Variantes (SOL=…):
#   chapuza   montar la partición a mano en /srv/archivo y activar la swap sin tocar la unidad ni los permisos: no debe aprobar.
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-ssh 'mount /dev/vdb1 /srv/archivo; mkswap /swapfile; swapon /swapfile'
    exit 0
fi
"$RT" exec -i "$C_VM" vm-ssh 'bash -s' <<'FIX'
set -e
sed -i 's#^What=.*#What=/dev/disk/by-label/ARCHIVO#' /etc/systemd/system/srv-archivo.mount
systemctl daemon-reload
systemctl restart srv-archivo.mount
chmod 600 /swapfile
mkswap /swapfile
swapon -a
sync
FIX
"$RT" exec "$C_VM" vm-ssh 'systemctl reboot' || true
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 5
