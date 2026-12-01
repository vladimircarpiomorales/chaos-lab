#!/usr/bin/env bash
# Solución e2e de lpic2-fuentes-compilar (reto r206-fuentes-compilar); la ejecuta tests/e2e/lpic_seco.sh
"$RT" exec -i --user root -w /home/alumno/retos/r206-fuentes-compilar "$C_LPIC" bash -s <<'SOL'
set -u
SRC=/home/alumno/src
cd "$SRC" || exit 1

rm -rf contador-1.2
tar -xjf contador-1.2.tar.bz2
cd contador-1.2

patch -p1 < ../contador-1.2-fix.patch
./configure --prefix=/opt/contador
make
make install

make -C ../contador-1.1 uninstall

ln -sf /opt/contador/bin/contador /usr/local/bin/contador

echo '/opt/contador/lib' > /etc/ld.so.conf.d/contador.conf
ldconfig

chown -R alumno:alumno "$SRC"
SOL
