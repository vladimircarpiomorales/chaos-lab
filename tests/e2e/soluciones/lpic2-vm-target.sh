#!/usr/bin/env bash
# Solución e2e de lpic2-vm-target (nodo VM, responde por SSH): modo multiusuario por defecto, drop-in fuera, unidad bajo multi-user
# tras la red, y se REINICIA para comprobar que persiste (la unidad debe ejecutarse sola). Variantes (SOL=…):
#   chapuza   modo multiusuario y ejecuta el script A MANO (la marca existe, pero la unidad sigue rota): no debe aprobar.
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-ssh 'systemctl set-default multi-user.target; /usr/local/bin/aula-inicio; sync'
    exit 0
fi
"$RT" exec -i "$C_VM" vm-ssh 'bash -s' <<'FIX'
set -e
systemctl set-default multi-user.target
rm -rf /etc/systemd/system/aula-inicio.service.d
systemctl disable aula-inicio.service
sed -i 's/^WantedBy=.*/WantedBy=multi-user.target/; s/^After=.*/After=network-online.target\nWants=network-online.target/' /etc/systemd/system/aula-inicio.service
rm -f /var/lib/aula/inicio
systemctl daemon-reload
systemctl enable --now aula-inicio.service
sync
FIX
"$RT" exec "$C_VM" vm-ssh 'rm -f /var/lib/aula/inicio; systemctl reboot' || true
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 5
