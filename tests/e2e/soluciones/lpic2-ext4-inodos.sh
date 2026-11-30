#!/usr/bin/env bash
# Solución e2e de lpic2-ext4-inodos (reto r203-ext4-inodos); la ejecuta tests/e2e/lpic_seco.sh
"$RT" exec -i --user root -w /home/alumno/retos/r203-ext4-inodos "$C_LPIC" bash -s <<'SOL'
set -u
export RETO=/home/alumno/retos/r203-ext4-inodos

# Reparar metadatos y etiqueta
e2fsck -fy datos.img
e2label datos.img DATOS

# Liberar inodos: borrar caché de sesiones
debugfs -R "ls /cache" logs.img 2>/dev/null | awk '/^[[:space:]]*[0-9]+/ {print $NF}' > /tmp/cache_borrar.txt
: > /tmp/cache_ordenes.txt
while read -r f; do
    [ -n "$f" ] && echo "rm /cache/$f" >> /tmp/cache_ordenes.txt
done < /tmp/cache_borrar.txt
debugfs -w -f /tmp/cache_ordenes.txt logs.img >/dev/null 2>&1

# Comprobación: guardar-log debe funcionar
./guardar-log >/tmp/guardar_salida.txt
rc=$?
if [ $rc -ne 0 ]; then
    echo "guardar-log sigue fallando"
    exit 1
fi
cat /tmp/guardar_salida.txt

chown -R alumno:alumno "$RETO"
SOL
