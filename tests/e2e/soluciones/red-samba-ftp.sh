#!/usr/bin/env bash
# Solución e2e de red-samba-ftp (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh
"$RT" exec -i "$C_SRV" bash -s <<'SOL'
set -e
ip addr add 10.20.1.1/24 dev eth0 2>/dev/null || true
useradd -m ana 2>/dev/null || true
echo 'ana:clave' | chpasswd
mkdir -p /srv/samba/publico /srv/samba/equipo /srv/ftp /var/run/vsftpd/empty
echo "hola a todos" > /srv/samba/publico/leeme.txt
echo "fichero publico" > /srv/ftp/info.txt
chown ana:ana /srv/samba/equipo
cat > /etc/samba/smb.conf <<'EOF'
[global]
    workgroup = LAB
    server string = Servidor del lab
    server role = standalone server
    map to guest = Bad User
    log file = /var/log/samba/log.%m
    interfaces = eth0
    bind interfaces only = yes

[publico]
    path = /srv/samba/publico
    guest ok = yes
    read only = yes

[equipo]
    path = /srv/samba/equipo
    valid users = ana
    read only = no
    create mask = 0640
EOF
printf 'clave\nclave\n' | smbpasswd -a -s ana
smbd -D
cat > /etc/vsftpd.conf <<'EOF'
listen=YES
listen_ipv6=NO
background=YES

anonymous_enable=YES
anon_root=/srv/ftp

local_enable=YES
write_enable=YES
local_umask=022
chroot_local_user=YES
allow_writeable_chroot=YES

pasv_enable=YES
pasv_min_port=40000
pasv_max_port=40010
xferlog_enable=YES
secure_chroot_dir=/var/run/vsftpd/empty
pam_service_name=vsftpd
EOF
vsftpd /etc/vsftpd.conf &
SOL
