#!/usr/bin/env bash
# Solución e2e de lpic2-vm-rescate (nodo VM): root bloqueado y alumno sin sudo. La recuperación real: se reinicia, en el menú de GRUB se abre la
# línea de órdenes (`c`) y se arranca el núcleo con init=/bin/bash; en esa shell se pone la contraseña de root, se devuelve alumno al grupo sudo y
# se continúa el arranque con `exec /sbin/init`. Variantes (SOL=…):
#   chapuza   por SSH (la clave de la imagen): contraseña de root + un fichero en sudoers.d para alumno, sin devolverlo al grupo sudo: no debe aprobar.
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-ssh 'echo "root:Recuperar2025!" | chpasswd; echo "alumno ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/alumno; sync'
    exit 0
fi
GRUBS="$("$RT" exec "$C_VM" grep -c 'GNU  GRUB' /run/vm/serial.log)"
"$RT" exec "$C_VM" vm-reiniciar
for _ in $(seq 1 90); do
    [ "$("$RT" exec "$C_VM" grep -c 'GNU  GRUB' /run/vm/serial.log)" -gt "$GRUBS" ] && break
    sleep 1
done
sleep 2
"$RT" exec "$C_VM" bash -c 'printf c | socat - UNIX-CONNECT:/run/vm/serial.sock'
sleep 2
K="$("$RT" exec "$C_VM" vm-ssh 'ls /boot/vmlinuz-*' 2>/dev/null)"   # (ya no hay SSH: se sabe por la versión del núcleo de la VM)
"$RT" exec "$C_VM" vm-teclear -d 2 \
    'set root=(hd0,gpt1)' \
    'linux /boot/vmlinuz-6.12.118+deb13-cloud-amd64 root=/dev/vda1 rw console=tty0 console=ttyS0,115200n8 init=/bin/bash' \
    'boot'
sleep 20
"$RT" exec "$C_VM" vm-teclear -d 3 \
    'mount -o remount,rw /' \
    'echo "root:Recuperar2025!" | chpasswd' \
    'usermod -aG sudo alumno' \
    'sync' \
    'exec /sbin/init'
"$RT" exec "$C_VM" vm-esperar 240
sleep 5
