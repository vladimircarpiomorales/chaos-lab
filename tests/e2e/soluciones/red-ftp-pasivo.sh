#!/usr/bin/env bash
# Solución e2e de red-ftp-pasivo (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh

"$RT" exec -i "$C_FTP" bash -s <<'SOL'
set -e
sed -i 's/^allow_writeable_chroot=NO$/allow_writeable_chroot=YES/' /etc/vsftpd.conf
pkill vsftpd || true
sleep 1
vsftpd /etc/vsftpd.conf &

# nft exige el handle para borrar una regla
h=$(nft -a list chain inet filtro input | grep 'dport 40000-40010 drop' | sed -n 's/.*# handle \([0-9]*\).*/\1/p')
nft delete rule inet filtro input handle "$h"

sleep 1
SOL
