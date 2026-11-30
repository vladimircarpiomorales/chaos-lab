#!/usr/bin/env bash
# Solución e2e de red-ssh-tuneles (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh
set -e

# 1) ~/.ssh/config en cliente (las opciones de Host * también valen para el salto de ProxyJump; -o no se hereda)
"$RT" exec "$C_CLIENTE" sh -c 'mkdir -p /root/.ssh && chmod 700 /root/.ssh && cat > /root/.ssh/config <<"EOF"
Host bastion
    HostName 10.27.1.1
    User ana
Host interno
    HostName 10.27.2.10
    User ana
    ProxyJump bastion
Host *
    StrictHostKeyChecking no
    UserKnownHostsFile /dev/null
    LogLevel ERROR
EOF
chmod 600 /root/.ssh/config
[ -f /root/.ssh/id_ed25519 ] || ssh-keygen -q -t ed25519 -N "" -f /root/.ssh/id_ed25519'

# 2) Clave en bastion (con contraseña) y luego en interno (el salto ya va con clave; solo interno pide contraseña)
"$RT" exec "$C_CLIENTE" sh -c 'sshpass -p clave ssh-copy-id bastion >/dev/null 2>&1'
"$RT" exec "$C_CLIENTE" sh -c 'sshpass -p clave ssh interno "mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys" < /root/.ssh/id_ed25519.pub'

# 3) Endurecer sshd en bastion e interno
for C in "$C_BASTION" "$C_INTERNO"; do
"$RT" exec "$C" sh -c 'cat > /etc/ssh/sshd_config.d/lab.conf <<"EOF"
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
AllowUsers ana
AllowTcpForwarding yes
EOF
sshd -t && kill -HUP $(cat /run/sshd.pid)'
done
sleep 1

# 4) Túneles en segundo plano
"$RT" exec "$C_CLIENTE" sh -c 'ssh -f -N -o ExitOnForwardFailure=yes -L 9000:127.0.0.1:8080 interno'
"$RT" exec "$C_CLIENTE" sh -c 'ssh -f -N -o ExitOnForwardFailure=yes -R 9100:127.0.0.1:8081 interno'
sleep 1
