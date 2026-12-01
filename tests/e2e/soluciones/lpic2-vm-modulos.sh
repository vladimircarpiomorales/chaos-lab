#!/usr/bin/env bash
# Solución e2e de lpic2-vm-modulos (nodo VM): loop está en lista negra y con `install … /bin/false`. Se arregla, se pone la opción
# max_part y la carga en cada arranque, y se REINICIA para comprobar que persiste. Variantes (SOL=…):
#   chapuza      cargar el módulo a pelo con insmod (con el parámetro) sin tocar nada de la configuración: no debe aprobar.
#   sinopciones  quita el bloqueo y carga loop al arrancar, pero sin la opción max_part: no debe aprobar.
case "${SOL:-}" in
    chapuza)
        "$RT" exec "$C_VM" vm-ssh 'insmod "$(modinfo -n loop)" max_part=4; uname -r > /root/kernel.txt; sync'
        exit 0;;
    sinopciones)
        "$RT" exec "$C_VM" vm-ssh 'rm -f /etc/modprobe.d/aula-bloqueos.conf; echo loop > /etc/modules-load.d/loop.conf; modprobe loop; uname -r > /root/kernel.txt; sync'
        exit 0;;
esac
"$RT" exec -i "$C_VM" vm-ssh 'bash -s' <<'FIX'
set -e
rm -f /etc/modprobe.d/aula-bloqueos.conf
echo 'options loop max_part=4' > /etc/modprobe.d/loop.conf
echo loop > /etc/modules-load.d/loop.conf
modprobe loop
uname -r > /root/kernel.txt
sync
FIX
"$RT" exec "$C_VM" vm-ssh 'systemctl reboot' || true
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 3
