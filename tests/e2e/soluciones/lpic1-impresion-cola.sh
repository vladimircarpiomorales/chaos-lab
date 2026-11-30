#!/usr/bin/env bash
# Solución e2e de lpic1-impresion-cola (reto r108-impresion-cola); la ejecuta tests/e2e/probar.sh o tests/e2e/lpic_seco.sh
"$RT" exec -i --user root -w /home/alumno/retos/r108-impresion-cola "$C_LPIC" bash -s <<'SOL'
set -u
export RETO=/home/alumno/retos/r108-impresion-cola
# 1. cancelar los trabajos viejos ANTES de habilitar la cola (si no, se imprimen)
cancel -a oficina
# 2. habilitar y aceptar la cola oficina
cupsenable oficina
cupsaccept oficina
# 3. cambiar el destino por defecto a oficina
lpadmin -d oficina
chown -R alumno:alumno "$RETO"
SOL
