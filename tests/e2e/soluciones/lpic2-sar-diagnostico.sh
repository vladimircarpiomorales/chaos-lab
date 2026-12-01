#!/usr/bin/env bash
# Solución e2e de lpic2-sar-diagnostico (reto r200-sar-diagnostico); la ejecuta tests/e2e/probar.sh o tests/e2e/lpic_seco.sh
"$RT" exec -i --user alumno -w /home/alumno/retos/r200-sar-diagnostico "$C_LPIC" bash -s <<'SOL'
set -u
export RETO=/home/alumno/retos/r200-sar-diagnostico

# Verificar diagnóstico con sudo pidstat -d (como alumno, /proc/<pid>/io de root requiere sudo)
echo alumno | sudo -S pidstat -d 1 1 | grep -q 'compactar-indic' || true

# Detener culpable y relanzador (primero el vigilante, o resucitaría al culpable)
echo alumno | sudo -S pkill -f '[/]usr/local/lib/mantenimiento/vigilar-indices'
echo alumno | sudo -S pkill -f '[/]usr/local/lib/mantenimiento/compactar-indices'
sleep 1
echo alumno | sudo -S pkill -9 -f '[/]usr/local/lib/mantenimiento/vigilar-indices' 2>/dev/null || true
echo alumno | sudo -S pkill -9 -f '[/]usr/local/lib/mantenimiento/compactar-indices' 2>/dev/null || true

# Borrar fichero basura
echo alumno | sudo -S rm -f /var/tmp/.indices/indice2.dat
echo alumno | sudo -S rmdir /var/tmp/.indices 2>/dev/null || true

# Informe
cat > informe.txt <<'EOF'
recurso=disco
proceso=compactar-indices
relanzador=vigilar-indices
EOF
SOL
