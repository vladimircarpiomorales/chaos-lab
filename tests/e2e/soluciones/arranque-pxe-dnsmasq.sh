#!/usr/bin/env bash
# Solución e2e de arranque-pxe-dnsmasq (servidor PXE BIOS/UEFI con dnsmasq); la ejecuta tests/e2e/arranque_seco.sh o probar.sh
"$RT" exec -i --user root -w /lab "$C_ARRANQUE" bash -s <<'SOL'
set -e; cd /lab
red-lab >/dev/null
mkdir -p tftp/uefi tftp/grub
cp /opt/efi/shimx64.efi tftp/uefi/shim.efi
cp /opt/efi/grubnetx64.efi tftp/uefi/grubx64.efi
cp /opt/efi/grubnetx64.efi tftp/grubx64.efi
cat > tftp/grub/grub.cfg <<FIN
set timeout=2
menuentry "LPIC-2 por red (UEFI)" {
  linux (tftp)/vmlinuz console=ttyS0 quiet reto=6
  initrd (tftp)/initrd.gz
}
FIN
cat > /etc/dnsmasq.d/pxe.conf <<FIN
port=0
interface=labbr0
bind-interfaces
dhcp-range=10.202.0.100,10.202.0.150,255.255.255.0,1h
enable-tftp
tftp-root=/lab/tftp
dhcp-boot=pxelinux.0
dhcp-match=set:efi64,option:client-arch,7
dhcp-match=set:efi64,option:client-arch,9
dhcp-boot=tag:efi64,uefi/shim.efi
log-dhcp
log-facility=/var/log/dnsmasq.log
FIN
dnsmasq --test
kill $(pidof dnsmasq) 2>/dev/null || true; sleep 1
dnsmasq
SOL
