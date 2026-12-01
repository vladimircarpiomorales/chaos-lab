#!/usr/bin/env bash
# Solución e2e de lpic1-vm-grub (nodo VM): la VM está en `grub rescue>` (prefix en /boot/grub2, que no existe).
# Se arranca una vez desde el rescate (root, prefix, insmod normal, normal) y luego, por SSH, la solución persistente.
# SOL=chapuza: solo el arranque desde el rescate, sin reinstalar GRUB ni tocar el menú (nada persistente).
"$RT" exec "$C_VM" vm-teclear -d 2 \
    'set root=(hd0,gpt1)' \
    'set prefix=(hd0,gpt1)/boot/grub' \
    'insmod normal' \
    'normal'
"$RT" exec "$C_VM" vm-esperar 180
[ "${SOL:-}" = chapuza ] && exit 0
"$RT" exec "$C_VM" vm-ssh 'set -e
grub-install /dev/vda
sed -i "s/^GRUB_TIMEOUT=.*/GRUB_TIMEOUT=5/; s/^GRUB_TIMEOUT_STYLE=.*/GRUB_TIMEOUT_STYLE=menu/" /etc/default/grub.d/99-chaos.cfg
update-grub
sync
systemctl reboot'
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 3
