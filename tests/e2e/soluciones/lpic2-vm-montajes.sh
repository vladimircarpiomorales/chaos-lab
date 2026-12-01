#!/usr/bin/env bash
# Solución e2e de lpic2-vm-montajes (nodo VM): entra como root por la consola serie (ttyS0), corrige srv-archivo.mount,
# arregla permisos y cabecera de /swapfile y REINICIA para comprobar que ambos vuelven solos. Variantes (SOL=…):
#   chapuza   montar la partición a mano en /srv/archivo y activar la swap sin tocar la unidad ni los permisos: no debe aprobar.
for _ in $(seq 1 30); do "$RT" exec "$C_VM" tail -n 10 /run/vm/serial.log | grep -q 'login:' && break; sleep 1; done
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
        'mount /dev/vdb1 /srv/archivo && mkswap /swapfile && swapon /swapfile && echo __SOL_OK__'
    for _ in $(seq 1 30); do "$RT" exec "$C_VM" grep -q '__SOL_OK__' /run/vm/serial.log && break; sleep 1; done
    exit 0
fi
"$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
    'sed -i "s#^What=.*#What=/dev/disk/by-label/ARCHIVO#" /etc/systemd/system/srv-archivo.mount && systemctl daemon-reload && systemctl restart srv-archivo.mount && chmod 600 /swapfile && mkswap /swapfile && swapon -a && sync && systemctl reboot'
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 5
