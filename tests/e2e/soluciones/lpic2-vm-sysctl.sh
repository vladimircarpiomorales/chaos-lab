#!/usr/bin/env bash
# Solución e2e de lpic2-vm-sysctl (nodo VM): entra como root por la consola serie (ttyS0), limpia los ficheros conflictivos
# y REINICIA para comprobar que los valores persisten. Variantes (SOL=…):
#   chapuza    `sysctl -w` de los tres valores y nada más (valen en caliente, se pierden al reiniciar): no debe aprobar.
#   parcial    borra 95-herencia y persiste ip_forward, pero deja `kernel.panic = 0` en 99-local.conf: no debe aprobar.
for _ in $(seq 1 30); do "$RT" exec "$C_VM" tail -n 10 /run/vm/serial.log | grep -q 'login:' && break; sleep 1; done
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
        'sysctl -w vm.swappiness=10 kernel.panic=10 net.ipv4.ip_forward=1 && echo __SOL_OK__'
    for _ in $(seq 1 30); do "$RT" exec "$C_VM" grep -q '__SOL_OK__' /run/vm/serial.log && break; sleep 1; done
    exit 0
fi
if [ "${SOL:-}" = parcial ]; then
    "$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
        'rm -f /etc/sysctl.d/95-herencia.conf && echo "net.ipv4.ip_forward = 1" >> /etc/sysctl.d/90-aula.conf && sysctl --system >/dev/null && echo __SOL_OK__'
    for _ in $(seq 1 30); do "$RT" exec "$C_VM" grep -q '__SOL_OK__' /run/vm/serial.log && break; sleep 1; done
    exit 0
fi
"$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
    'rm -f /etc/sysctl.d/95-herencia.conf /etc/sysctl.d/99-local.conf && echo "net.ipv4.ip_forward = 1" >> /etc/sysctl.d/90-aula.conf && sysctl --system >/dev/null && sync && systemctl reboot'
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 3
