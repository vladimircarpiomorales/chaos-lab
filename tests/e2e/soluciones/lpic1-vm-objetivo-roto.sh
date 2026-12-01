#!/usr/bin/env bash
# Solución e2e de lpic1-vm-objetivo-roto (nodo VM). La VM está en la shell de mantenimiento (sulogin), SIN SSH:
# se teclea por su consola serie (vm-teclear, a ciegas con pausas) y se reinicia, para comprobar que el arreglo PERSISTE.
# Variable SOL=default: en vez de reiniciar, `systemctl default` (sale del mantenimiento hacia el objetivo por defecto).
"$RT" exec "$C_VM" vm-teclear -d 3 \
    'root' \
    'systemctl set-default multi-user.target' \
    'systemctl unmask agenda-lab.service' \
    'systemctl enable agenda-lab.service' \
    'sync' \
    "$([ "${SOL:-}" = default ] && echo 'systemctl default' || echo 'systemctl reboot')"
# Tras reiniciar, SSH tarda en caer y volver: VM_ESPERA_CAIDA=1 evita dar por buena la VM vieja
"$RT" exec -e VM_ESPERA_CAIDA="$([ "${SOL:-}" = default ] && echo 0 || echo 1)" "$C_VM" vm-esperar 240
sleep 3
