#!/usr/bin/env bash
# Solución e2e de red-samba-permisos (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh

"$RT" exec -i "$C_SRV" bash -s <<'SOL'
set -e
cat > /etc/samba/smb.conf <<'EOF'
[global]
    workgroup = LAB
    server string = Servidor del lab
    server role = standalone server
    log file = /var/log/samba/log.%m
    interfaces = eth0
    bind interfaces only = yes

[finanzas]
    path = /srv/samba/finanzas
    valid users = @finanzas
    read only = no
EOF
pkill smbd || true
sleep 1
smbd -D
SOL
