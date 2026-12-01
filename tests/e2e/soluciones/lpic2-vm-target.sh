#!/usr/bin/env bash
# Solución e2e de lpic2-vm-target (nodo VM): entra como root por la consola serie (ttyS0), pone multi-user por defecto,
# quita el drop-in, ajusta aula-inicio.service tras la red y REINICIA para comprobar que persiste. Variantes (SOL=…):
#   chapuza   modo multiusuario y ejecuta el script A MANO (la marca existe, pero la unidad sigue rota): no debe aprobar.
for _ in $(seq 1 30); do "$RT" exec "$C_VM" tail -n 10 /run/vm/serial.log | grep -q 'login:' && break; sleep 1; done
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
        'systemctl set-default multi-user.target && /usr/local/bin/aula-inicio && sync && echo __SOL_OK__'
    for _ in $(seq 1 30); do "$RT" exec "$C_VM" grep -q '__SOL_OK__' /run/vm/serial.log && break; sleep 1; done
    exit 0
fi
"$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
    'systemctl set-default multi-user.target && rm -rf /etc/systemd/system/aula-inicio.service.d && systemctl disable aula-inicio.service && sed -i "s/^WantedBy=.*/WantedBy=multi-user.target/; s/^After=.*/After=network-online.target\nWants=network-online.target/" /etc/systemd/system/aula-inicio.service && rm -f /var/lib/aula/inicio && systemctl daemon-reload && systemctl enable --now aula-inicio.service && rm -f /var/lib/aula/inicio && sync && systemctl reboot'
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 5
