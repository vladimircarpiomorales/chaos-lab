#!/usr/bin/env bash
# Solución e2e de lpic1-vm-arranque-kernel (nodo VM): la VM está en el shell `(initramfs)` (root=/dev/vdz inexistente).
# `reboot -f` vuelve a GRUB; se espera a un menú NUEVO y se pulsa `c` (línea de órdenes de GRUB) para arrancar a mano con la
# raíz buena (el camino `e` + Ctrl+x es el del alumno; a ciegas no hay forma fiable de navegar por la entrada). Una vez
# arrancada, el alumno entra como root por la consola serie (ttyS0), aplica el arreglo persistente y reinicia.
# SOL=chapuza: solo arranque a mano + chmod en vivo, sin tocar GRUB en disco ni reiniciar.
# SOL=comentar: en vez de borrar el fichero de grub.d, comenta su línea (arreglo válido: debe aprobar).
KV="6.12.118+deb13-cloud-amd64"   # versión del núcleo del disco base (images/vm/construir-disco.sh); súbela si se actualiza
contar() { "$RT" exec "$C_VM" sh -c 'grep -c "GNU GRUB" /run/vm/serial.log'; }
n0=$(contar)
"$RT" exec "$C_VM" vm-teclear -d 2 'reboot -f'
for _ in $(seq 1 120); do [ "$(contar)" -gt "$n0" ] && break; sleep 1; done
"$RT" exec "$C_VM" vm-teclear -d 1 'c' \
    'set root=(hd0,gpt1)' \
    "linux /boot/vmlinuz-$KV root=/dev/vda1 ro console=tty0 console=ttyS0,115200n8" \
    "initrd /boot/initrd.img-$KV" \
    'boot'
"$RT" exec "$C_VM" vm-esperar 180
for _ in $(seq 1 30); do "$RT" exec "$C_VM" tail -n 10 /run/vm/serial.log | grep -q 'login:' && break; sleep 1; done
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
        'chmod +x /usr/local/bin/arranque-lab && systemctl start arranque-lab && echo __SOL_OK__'
    for _ in $(seq 1 30); do "$RT" exec "$C_VM" grep -q '__SOL_OK__' /run/vm/serial.log && break; sleep 1; done
    exit 0
fi
if [ "${SOL:-}" = comentar ]; then
    GRUB_FIX='sed -i "s/^/#/" /etc/default/grub.d/99-root-roto.cfg'
else
    GRUB_FIX='rm -f /etc/default/grub.d/99-root-roto.cfg'
fi
"$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
    "journalctl -u arranque-lab -b | grep -iq 'permission denied' && $GRUB_FIX && update-grub && chmod +x /usr/local/bin/arranque-lab && systemctl start arranque-lab && sync && systemctl reboot"
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 3
