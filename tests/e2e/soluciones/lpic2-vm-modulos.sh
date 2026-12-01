#!/usr/bin/env bash
# Solución e2e de lpic2-vm-modulos (nodo VM): entra como root por la consola serie (ttyS0), arregla el bloqueo de loop,
# fija max_part=4 y la carga al arrancar, y REINICIA para comprobar que persiste. Variantes (SOL=…):
#   chapuza      cargar el módulo a pelo con insmod (con el parámetro) sin tocar nada de la configuración: no debe aprobar.
#   sinopciones  quita el bloqueo y carga loop al arrancar, pero sin la opción max_part: no debe aprobar.
for _ in $(seq 1 30); do "$RT" exec "$C_VM" tail -n 10 /run/vm/serial.log | grep -q 'login:' && break; sleep 1; done
case "${SOL:-}" in
    chapuza)
        "$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
            'insmod "$(modinfo -n loop)" max_part=4 && uname -r > /root/kernel.txt && sync && echo __SOL_OK__'
        for _ in $(seq 1 30); do "$RT" exec "$C_VM" grep -q '__SOL_OK__' /run/vm/serial.log && break; sleep 1; done
        exit 0;;
    sinopciones)
        "$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
            'rm -f /etc/modprobe.d/aula-bloqueos.conf && echo loop > /etc/modules-load.d/loop.conf && modprobe loop && uname -r > /root/kernel.txt && sync && echo __SOL_OK__'
        for _ in $(seq 1 30); do "$RT" exec "$C_VM" grep -q '__SOL_OK__' /run/vm/serial.log && break; sleep 1; done
        exit 0;;
esac
"$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
    'rm -f /etc/modprobe.d/aula-bloqueos.conf && echo "options loop max_part=4" > /etc/modprobe.d/loop.conf && echo loop > /etc/modules-load.d/loop.conf && modprobe loop && uname -r > /root/kernel.txt && sync && systemctl reboot'
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 3
