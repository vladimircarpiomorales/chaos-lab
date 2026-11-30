#!/usr/bin/env bash
# Solución e2e de la avería lpic1-claves-ssh; la ejecuta tests/e2e/probar.sh o tests/e2e/lpic_seco.sh
"$RT" exec -i --user root -w /home/alumno/retos/r102-claves-ssh "$C_LPIC" bash -s <<'SOL'
set -u
chown ina:ina /home/ina /home/ina/.ssh /home/ina/.ssh/authorized_keys
chmod 755 /home/ina
chmod 700 /home/ina/.ssh
chmod 600 /home/ina/.ssh/authorized_keys
cat > /etc/ssh/sshd_config.d/99-chaos-claves.conf <<'FIN'
PubkeyAuthentication yes
AuthorizedKeysFile .ssh/authorized_keys
FIN
/usr/sbin/sshd -t
pkill sshd || true
/usr/sbin/sshd
SOL
