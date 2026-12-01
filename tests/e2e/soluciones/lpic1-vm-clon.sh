#!/usr/bin/env bash
# Solución e2e de lpic1-vm-clon (nodo VM): entra como root por la consola serie (ttyS0) y da identidad propia a la máquina.
# SOL=chapuza: solo cambia el nombre EN VIVO (`hostname`), sin /etc/hostname ni /etc/hosts, y nada más.
for _ in $(seq 1 30); do "$RT" exec "$C_VM" tail -n 10 /run/vm/serial.log | grep -q 'login:' && break; sleep 1; done
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' 'hostname aula-pc07 && echo __SOL_OK__'
    for _ in $(seq 1 30); do "$RT" exec "$C_VM" grep -q '__SOL_OK__' /run/vm/serial.log && break; sleep 1; done
    exit 0
fi
"$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
    'rm -f /etc/machine-id && systemd-machine-id-setup && rm -f /etc/ssh/ssh_host_* && ssh-keygen -A && systemctl restart ssh && hostnamectl set-hostname aula-pc07 && sed -i "s/plantilla-lab/aula-pc07/g" /etc/hosts && sync && echo __SOL_OK__'
for _ in $(seq 1 60); do "$RT" exec "$C_VM" grep -q '__SOL_OK__' /run/vm/serial.log && break; sleep 1; done
