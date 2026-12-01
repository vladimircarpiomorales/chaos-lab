#!/usr/bin/env bash
# Solución e2e de lpic2-vm-sysctl (nodo VM): se limpian los tres sitios que pisan los valores y se REINICIA para comprobar que
# persisten. Variantes (SOL=…):
#   chapuza    `sysctl -w` de los tres valores y nada más (valen en caliente, se pierden al reiniciar): no debe aprobar.
#   parcial    borra el fichero 99 y persiste ip_forward, pero deja `kernel.panic = 0` en /etc/sysctl.conf (que se lee el último): no debe aprobar.
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-ssh 'sysctl -w vm.swappiness=10 kernel.panic=10 net.ipv4.ip_forward=1'
    exit 0
fi
if [ "${SOL:-}" = parcial ]; then
    "$RT" exec "$C_VM" vm-ssh 'set -e; rm -f /etc/sysctl.d/99-herencia.conf; echo "net.ipv4.ip_forward = 1" >> /etc/sysctl.d/90-aula.conf; sysctl --system >/dev/null'
    exit 0
fi
"$RT" exec -i "$C_VM" vm-ssh 'bash -s' <<'FIX'
set -e
rm -f /etc/sysctl.d/99-herencia.conf
sed -i '/^kernel.panic/d' /etc/sysctl.conf
echo 'net.ipv4.ip_forward = 1' >> /etc/sysctl.d/90-aula.conf
sysctl --system >/dev/null
sync
FIX
"$RT" exec "$C_VM" vm-ssh 'systemctl reboot' || true
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 3
