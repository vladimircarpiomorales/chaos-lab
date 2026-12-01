#!/usr/bin/env bash
# Solución e2e de lpic2-vm-avisos (nodo VM): escribe el aviso en issue, issue.net y motd, corrige el Banner de sshd
# (10-aula.conf tenía Banner none, que gana por ir antes que sshd_config), recarga ssh y programa el reinicio.
# Variantes (SOL=…):
#   chapuza   añade `Banner /etc/issue.net` al final de /etc/ssh/sshd_config sin quitar `Banner none` de 10-aula.conf: no debe aprobar.
TEXTO='Aviso de mantenimiento del aula: sábado 02:00-04:00 UTC'
MSG='Aula en mantenimiento: se reiniciará en 30 minutos'
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec -i "$C_VM" vm-ssh 'bash -s' <<FIX
set -e
printf '%s\n' '$TEXTO' > /etc/issue
printf '%s\n' '$TEXTO' > /etc/issue.net
printf '%s\n' '$TEXTO' > /etc/motd
printf '\nBanner /etc/issue.net\n' >> /etc/ssh/sshd_config
systemctl reload ssh
shutdown -r +30 "$MSG"
sync
FIX
    exit 0
fi
"$RT" exec -i "$C_VM" vm-ssh 'bash -s' <<FIX
set -e
printf '%s\n' '$TEXTO' > /etc/issue
printf '%s\n' '$TEXTO' > /etc/issue.net
printf '%s\n' '$TEXTO' > /etc/motd
sed -i 's/^Banner.*/Banner \/etc\/issue.net/' /etc/ssh/sshd_config.d/10-aula.conf
systemctl reload ssh
shutdown -r +30 "$MSG"
sync
FIX
