#!/usr/bin/env bash
# Solución e2e de arranque-isolinux-cd (reto 3: CD con ISOLINUX)
"$RT" exec -i --user root -w /lab "$C_ARRANQUE" bash -s <<'SOL'
set -e; cd /lab; M=material
rm -rf iso; mkdir -p iso/isolinux iso/boot
cp /usr/lib/ISOLINUX/isolinux.bin /usr/lib/syslinux/modules/bios/ldlinux.c32 iso/isolinux/
cp $M/vmlinuz $M/initrd.gz iso/boot/
cat > iso/isolinux/isolinux.cfg <<FIN
SERIAL 0 115200
DEFAULT lpic2
TIMEOUT 20
LABEL lpic2
  KERNEL /boot/vmlinuz
  INITRD /boot/initrd.gz
  APPEND console=ttyS0 quiet reto=3
FIN
xorriso -as mkisofs -quiet -o cd.iso -V LPIC2 \
  -c isolinux/boot.cat -b isolinux/isolinux.bin -no-emul-boot -boot-load-size 4 -boot-info-table iso/
SOL
