#!/usr/bin/env bash
# Solución e2e de lpic2-vm-rescate (nodo VM): root bloqueado y alumno sin sudo. La recuperación real: se reinicia, en el menú de GRUB se abre la
# línea de órdenes (`c`) y se arranca el núcleo con init=/bin/bash; en esa shell se pone la contraseña de root, se devuelve alumno al grupo sudo y
# se continúa el arranque con `exec /sbin/init`. Variantes (SOL=…):
#   chapuza   por SSH (la clave de la imagen): contraseña de root + un fichero en sudoers.d para alumno, sin devolverlo al grupo sudo: no debe aprobar.
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-ssh 'echo "root:Recuperar2025!" | chpasswd; echo "alumno ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/alumno; sync'
    exit 0
fi
KV="6.12.118+deb13-cloud-amd64"
contar() { "$RT" exec "$C_VM" sh -c 'grep -c "GNU GRUB" /run/vm/serial.log'; }
n0=$(contar)
# Como hace el alumno: entra por la consola serie como alumno (sin sudo) y reinicia con systemctl reboot
"$RT" exec "$C_VM" vm-teclear -d 2 '' 'alumno' 'alumno'
"$RT" exec "$C_VM" vm-teclear -d 1 'systemctl reboot'
for _ in $(seq 1 180); do
    [ "$(contar)" -gt "$n0" ] && break
    sleep 0.5
done
"$RT" exec "$C_VM" vm-teclear -d 1 'c' \
    'set root=(hd0,gpt1)' \
    "linux /boot/vmlinuz-$KV root=/dev/vda1 ro console=tty0 console=ttyS0,115200n8 init=/bin/bash" \
    "initrd /boot/initrd.img-$KV" \
    'boot'
for _ in $(seq 1 60); do
    "$RT" exec "$C_VM" grep -qE 'bash-[0-9.]+#|root@\(none\):/#|:/#' /run/vm/serial.log 2>/dev/null && break
    sleep 1
done
sleep 2
"$RT" exec "$C_VM" vm-teclear -d 2 \
    'mount -o remount,rw /' \
    'echo "root:Recuperar2025!" | chpasswd' \
    'usermod -aG sudo alumno' \
    'sync' \
    'exec /sbin/init'
"$RT" exec "$C_VM" vm-esperar 240
sleep 3
