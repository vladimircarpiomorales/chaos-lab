#!/usr/bin/env bash
# Solución e2e de lpic1-script-produccion-roto (reto r105-script-produccion); la ejecuta tests/e2e/probar.sh
"$RT" exec -i --user root -w /home/alumno/retos/r105-script-produccion "$C_LPIC" bash -s <<'SOL'
set -u
export RETO=/home/alumno/retos/r105-script-produccion

cat > archivar.sh <<'F'
#!/bin/bash
set -u
ORIGEN="${1:-}"
CONSERVAR="${2:-5}"

if [ -z "$ORIGEN" ] || [ ! -d "$ORIGEN" ]; then
    echo "error: el origen no existe o no es un directorio" >&2
    exit 1
fi

mkdir -p archivos

NOMBRE="backup-$(date +%Y%m%d%H%M%S)"

if ! tar -czf "archivos/$NOMBRE.tar.gz" -C "$ORIGEN" .; then
    echo "error: fallo al crear el archivo" >&2
    exit 1
fi

total=$(ls archivos/*.tar.gz | wc -l)
if [ "$total" -gt "$CONSERVAR" ]; then
    while [ "$total" -gt "$CONSERVAR" ]; do
        antiguo=$(ls -t archivos/*.tar.gz | tail -n 1)
        rm -f -- "$antiguo"
        total=$(ls archivos/*.tar.gz | wc -l)
    done
fi
exit 0
F
chmod +x archivar.sh

chown -R alumno:alumno "$RETO"
SOL
