#!/usr/bin/env bash
# Solución e2e de lpic1-vm-grub (nodo VM): la VM está en `grub rescue>` (prefix en /boot/grub2, que no existe).
# Se arranca una vez desde el rescate (root, prefix, insmod normal, normal) y luego, por la consola serie como root,
# la solución persistente y reinicio.
# SOL=chapuza: solo el arranque desde el rescate, sin reinstalar GRUB ni tocar el menú (nada persistente).
"$RT" exec "$C_VM" vm-teclear -d 2 \
    'set root=(hd0,gpt1)' \
    'set prefix=(hd0,gpt1)/boot/grub' \
    'insmod normal' \
    'normal'
"$RT" exec "$C_VM" vm-esperar 180
[ "${SOL:-}" = chapuza ] && exit 0
for _ in $(seq 1 30); do "$RT" exec "$C_VM" tail -n 10 /run/vm/serial.log | grep -q 'login:' && break; sleep 1; done
"$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
    'grub-install /dev/vda && sed -i "s/^GRUB_TIMEOUT=.*/GRUB_TIMEOUT=5/; s/^GRUB_TIMEOUT_STYLE=.*/GRUB_TIMEOUT_STYLE=menu/" /etc/default/grub.d/99-chaos.cfg && update-grub && sync && systemctl reboot'
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 3
