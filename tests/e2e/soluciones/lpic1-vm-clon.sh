#!/usr/bin/env bash
# Solución e2e de lpic1-vm-clon (nodo VM): la VM responde por SSH; solo hay que darle identidad propia.
# SOL=chapuza: solo cambia el nombre EN VIVO (`hostname`), sin /etc/hostname ni /etc/hosts, y nada más.
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-ssh 'hostname aula-pc07'
    exit 0
fi
"$RT" exec "$C_VM" vm-ssh 'set -e
rm -f /etc/machine-id
systemd-machine-id-setup
rm -f /etc/ssh/ssh_host_*
ssh-keygen -A
systemctl restart ssh
hostnamectl set-hostname aula-pc07
sed -i "s/plantilla-lab/aula-pc07/g" /etc/hosts
sync'
