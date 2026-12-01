#!/bin/bash
# Etapa «disco» de images/vm/Containerfile: descarga la imagen oficial Debian 13 genericcloud, comprueba su SHA512,
# la arranca UNA vez con un seed cloud-init NoCloud (user-data.in) que la deja preparada, y la prueba (SSH por clave).
# Sin KVM (el build no lo tiene): QEMU en TCG, unos minutos. Salida: /out/base.qcow2 y /out/chaos_vm (clave privada).
set -euo pipefail
# Para actualizar el disco base: cambia estas dos líneas (URL con fecha fija + su SHA512 de SHA512SUMS) y sube VERSION
URL=https://cloud.debian.org/images/cloud/trixie/20261130-2678/debian-13-genericcloud-amd64-20261130-2678.qcow2
SHA512=f5bb8e84eb2b99de53f38b2cfaad68364bdcebace3007235c367678f03b628d18b09fc20ee214c25c85a6f3e6eb4cdb68fce9978337e8939ca1f35d76ecf8407
W=/build; mkdir -p "$W" /out; cd "$W"
curl -fsSL -o base.qcow2 "$URL"
echo "$SHA512  base.qcow2" | sha512sum -c -
ssh-keygen -q -t ed25519 -N '' -C chaos-vm -f /out/chaos_vm
sed "s|@PUBKEY@|$(cat /out/chaos_vm.pub)|" /build-ctx/user-data.in > user-data
printf 'instance-id: chaos-vm-base\nlocal-hostname: debian-lab\n' > meta-data
xorriso -as mkisofs -quiet -o seed.iso -V cidata -J -r user-data meta-data
ACEL=(); [ -w /dev/kvm ] && ACEL=(-enable-kvm)
echo "== primer arranque (cloud-init) =="
# La MISMA tarjeta (virtio-net, red user) que en ejecución: cloud-init fija la red a partir de la del primer arranque
timeout 1500 qemu-system-x86_64 "${ACEL[@]}" -m 1024 -smp 2 -display none -serial file:primer-arranque.log \
    -nic user,model=virtio-net-pci -drive file=base.qcow2,if=virtio,format=qcow2 \
    -drive file=seed.iso,media=cdrom,readonly=on \
    || { tail -n 60 primer-arranque.log; exit 1; }
echo "== comprobación: segundo arranque (sobre una capa desechable), SSH por clave =="
qemu-img create -q -f qcow2 -F qcow2 -b "$W/base.qcow2" prueba.qcow2
qemu-system-x86_64 "${ACEL[@]}" -m 1024 -smp 2 -display none -serial file:prueba.log \
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2299-:22 -drive file=prueba.qcow2,if=virtio,format=qcow2 &
QP=$!
SSH=(ssh -i /out/chaos_vm -p 2299 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5 -o BatchMode=yes root@127.0.0.1)
ok=0
for _ in $(seq 1 120); do timeout 15 "${SSH[@]}" true 2>/dev/null && { ok=1; break; }; sleep 3; done
[ $ok = 1 ] || { tail -n 60 prueba.log; kill $QP; exit 1; }
"${SSH[@]}" 'set -e; test -f /etc/cloud/cloud-init.disabled; grep -q "console=ttyS0" /boot/grub/grub.cfg; grep -q "systemd.tty.rows.ttyS0=28" /boot/grub/grub.cfg; grep -q "serial --speed" /boot/grub/grub.cfg; test -f /etc/polkit-1/rules.d/50-serial-reboot.rules; id alumno; command -v sudo; hostname; systemctl is-system-running || true; ip -4 -br a'
"${SSH[@]}" 'sync; poweroff' || true
wait $QP || true
# Se guarda solo el disco base (sin la capa de prueba), recomprimido: se quitan los bloques sueltos
qemu-img convert -c -O qcow2 base.qcow2 /out/base.qcow2
qemu-img info /out/base.qcow2 | head -5
