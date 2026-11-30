#!/usr/bin/env bash
# Solución e2e de arranque-iso-hibrida (reto 4: ISO híbrida BIOS/UEFI)
"$RT" exec -i --user root -w /lab "$C_ARRANQUE" bash -s <<'SOL'
set -e; cd /lab; M=material
rm -rf h efiboot.img; mkdir -p h/isolinux h/boot
cp /usr/lib/ISOLINUX/isolinux.bin /usr/lib/syslinux/modules/bios/ldlinux.c32 h/isolinux/
cp $M/vmlinuz $M/initrd.gz h/boot/
cat > h/isolinux/isolinux.cfg <<FIN
SERIAL 0 115200
DEFAULT lpic2
TIMEOUT 20
LABEL lpic2
  KERNEL /boot/vmlinuz
  INITRD /boot/initrd.gz
  APPEND console=ttyS0 quiet reto=4
FIN
printf 'default lpic2.conf\ntimeout 2\n' > loader.conf
printf 'title LPIC-2 UEFI\nlinux /vmlinuz\ninitrd /initrd.gz\noptions console=ttyS0 quiet reto=4\n' > lpic2.conf
truncate -s 20M efiboot.img; mkfs.vfat -n EFIBOOT efiboot.img >/dev/null
mmd -i efiboot.img ::/EFI ::/EFI/BOOT ::/loader ::/loader/entries
mcopy -i efiboot.img /usr/lib/systemd/boot/efi/systemd-bootx64.efi ::/EFI/BOOT/BOOTX64.EFI
mcopy -i efiboot.img loader.conf ::/loader/
mcopy -i efiboot.img lpic2.conf ::/loader/entries/
mcopy -i efiboot.img $M/vmlinuz $M/initrd.gz ::/
cp efiboot.img h/boot/
xorriso -as mkisofs -quiet -o hibrida.iso -V LPIC2 \
  -isohybrid-mbr /usr/lib/ISOLINUX/isohdpfx.bin \
  -c isolinux/boot.cat -b isolinux/isolinux.bin -no-emul-boot -boot-load-size 4 -boot-info-table \
  -eltorito-alt-boot -e boot/efiboot.img -no-emul-boot -isohybrid-gpt-basdat h/
SOL
