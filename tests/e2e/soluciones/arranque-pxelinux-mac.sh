#!/usr/bin/env bash
# Solución e2e de arranque-pxelinux-mac (PXELINUX con config por MAC); la ejecuta tests/e2e/arranque_seco.sh o probar.sh
"$RT" exec -i --user root -w /lab "$C_ARRANQUE" bash -s <<'SOL'
set -e; cd /lab; M=material
mkdir -p tftp/pxelinux.cfg
cp /usr/lib/PXELINUX/pxelinux.0 /usr/lib/syslinux/modules/bios/ldlinux.c32 "$M"/vmlinuz "$M"/initrd.gz tftp/
printf 'SERIAL 0 115200\nDEFAULT d\nLABEL d\n  KERNEL vmlinuz\n  INITRD initrd.gz\n  APPEND console=ttyS0 quiet origen=default\n' > tftp/pxelinux.cfg/default
printf 'SERIAL 0 115200\nDEFAULT d\nLABEL d\n  KERNEL vmlinuz\n  INITRD initrd.gz\n  APPEND console=ttyS0 quiet reto=5\n' > tftp/pxelinux.cfg/01-52-54-00-12-34-56
SOL
