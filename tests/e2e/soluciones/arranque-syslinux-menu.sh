#!/usr/bin/env bash
# Solución e2e de arranque-syslinux-menu (reto 2: menú SYSLINUX)
"$RT" exec -i --user root -w /lab "$C_ARRANQUE" bash -s <<'SOL'
set -e; cd /lab; M=material
truncate -s 64M menu.img
echo 'label: dos
start=2048, type=c, bootable' | sfdisk -q menu.img
mkfs.vfat -F 32 -n LPICMENU --offset 2048 menu.img $((63*1024)) >/dev/null
mmd -i menu.img@@1M ::/syslinux
syslinux --offset $((2048*512)) --directory /syslinux --install menu.img
dd if=/usr/lib/syslinux/mbr/mbr.bin of=menu.img bs=440 count=1 conv=notrunc status=none
cat > menu.cfg <<FIN
SERIAL 0 115200
UI menu.c32
MENU TITLE LPIC-2 arranque
DEFAULT normal
TIMEOUT 50
LABEL normal
  MENU LABEL Linux normal
  LINUX /vmlinuz
  INITRD /initrd.gz
  APPEND console=ttyS0 quiet reto=2
LABEL rescate
  MENU LABEL Modo rescate
  LINUX /vmlinuz
  INITRD /initrd.gz
  APPEND console=ttyS0 quiet single
FIN
mcopy -o -i menu.img@@1M menu.cfg ::/syslinux/syslinux.cfg
mcopy -o -i menu.img@@1M /usr/lib/syslinux/modules/bios/{menu,libutil}.c32 ::/syslinux/
mcopy -o -i menu.img@@1M $M/vmlinuz $M/initrd.gz ::/
SOL
