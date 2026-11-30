#!/usr/bin/env bash
# Solución e2e de lpic2-sar-diagnostico (reto r200-sar-diagnostico); la ejecuta tests/e2e/probar.sh o tests/e2e/lpic_seco.sh
"$RT" exec -i --user root -w /home/alumno/retos/r200-sar-diagnostico "$C_LPIC" bash -s <<'SOL'
set -u
export RETO=/home/alumno/retos/r200-sar-diagnostico

# Detener culpable y relanzador
# (primero el vigilante, o resucitaría al culpable)
pkill -f '/usr/local/lib/mantenimiento/vigilar-indices'
pkill -f '/usr/local/lib/mantenimiento/compactar-indices'
sleep 1
pkill -9 -f '/usr/local/lib/mantenimiento/vigilar-indices' 2>/dev/null || true
pkill -9 -f '/usr/local/lib/mantenimiento/compactar-indices' 2>/dev/null || true

# Borrar fichero basura
rm -f /var/tmp/.indices/indice2.dat
rmdir /var/tmp/.indices 2>/dev/null || true

# Informe
cat > informe.txt <<'EOF'
recurso=disco
proceso=compactar-indices
relanzador=vigilar-indices
EOF

chown -R alumno:alumno "$RETO"
SOL
