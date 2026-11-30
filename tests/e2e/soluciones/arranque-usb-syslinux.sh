#!/usr/bin/env bash
# Solución e2e de arranque-usb-syslinux (reto 1: USB con SYSLINUX); la ejecuta tests/e2e/arranque_seco.sh o probar.sh
"$RT" exec -i --user root -w /lab "$C_ARRANQUE" bash -s <<'SOL'
set -e; cd /lab; M=material
truncate -s 64M usb.img
echo 'label: dos
start=2048, type=c, bootable' | sfdisk -q usb.img
mkfs.vfat -F 32 -n LPICUSB --offset 2048 usb.img $((63*1024)) >/dev/null
mmd -i usb.img@@1M ::/syslinux
syslinux --offset $((2048*512)) --directory /syslinux --install usb.img
dd if=/usr/lib/syslinux/mbr/mbr.bin of=usb.img bs=440 count=1 conv=notrunc status=none
cat > syslinux.cfg <<FIN
SERIAL 0 115200
DEFAULT lpic2
TIMEOUT 20
LABEL lpic2
  LINUX /vmlinuz
  INITRD /initrd.gz
  APPEND console=ttyS0 quiet reto=1
FIN
mcopy -o -i usb.img@@1M syslinux.cfg ::/syslinux/
mcopy -o -i usb.img@@1M $M/vmlinuz $M/initrd.gz ::/
SOL
