#!/usr/bin/env bash
# Solución e2e de lpic2-vm-opciones-fs (nodo VM): entra como root por la consola serie (ttyS0), crea XFS con etiqueta y
# bloque de 2048 en /dev/vdb, monta por fstab con noatime,nodev,nosuid y REINICIA para comprobar que persiste. Variantes (SOL=…):
#   chapuza   monta a mano con las opciones y sin escribir en /etc/fstab (no persiste): no debe aprobar.
#   bloque    el XFS con el tamaño de bloque por defecto (4096) en vez de 2048: no debe aprobar.
for _ in $(seq 1 30); do "$RT" exec "$C_VM" tail -n 10 /run/vm/serial.log | grep -q 'login:' && break; sleep 1; done
case "${SOL:-}" in
    chapuza)
        "$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
            'mkfs.xfs -q -L PROYECTOS -b size=2048 /dev/vdb && mount -o noatime,nodev,nosuid /dev/vdb /srv/proyectos && echo __SOL_OK__'
        for _ in $(seq 1 30); do "$RT" exec "$C_VM" grep -q '__SOL_OK__' /run/vm/serial.log && break; sleep 1; done
        exit 0;;
    bloque)
        "$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
            'mkfs.xfs -q -L PROYECTOS /dev/vdb && echo "LABEL=PROYECTOS /srv/proyectos xfs defaults,noatime,nodev,nosuid 0 2" >> /etc/fstab && systemctl daemon-reload && mount /srv/proyectos && echo __SOL_OK__'
        for _ in $(seq 1 30); do "$RT" exec "$C_VM" grep -q '__SOL_OK__' /run/vm/serial.log && break; sleep 1; done
        exit 0;;
esac
"$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
    'mkfs.xfs -q -L PROYECTOS -b size=2048 /dev/vdb && echo "/dev/vdb /srv/proyectos xfs defaults,noatime,nodev,nosuid 0 2" >> /etc/fstab && systemctl daemon-reload && mount /srv/proyectos && sync && systemctl reboot'
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 5
