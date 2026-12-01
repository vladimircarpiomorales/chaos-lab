#!/usr/bin/env bash
# Solución e2e de lpic2-vm-avisos (nodo VM): entra como root por la consola serie (ttyS0), escribe el aviso en issue,
# issue.net y motd, corrige el Banner de sshd (10-aula.conf tenía Banner none), recarga ssh y programa el reinicio.
# Variantes (SOL=…):
#   chapuza   añade `Banner /etc/issue.net` al final de /etc/ssh/sshd_config sin quitar `Banner none` de 10-aula.conf: no debe aprobar.
TEXTO='Aviso de mantenimiento del aula: sábado 02:00-04:00 UTC'
MSG='Aula en mantenimiento: se reiniciará en 30 minutos'
for _ in $(seq 1 30); do "$RT" exec "$C_VM" tail -n 10 /run/vm/serial.log | grep -q 'login:' && break; sleep 1; done
if [ "${SOL:-}" = chapuza ]; then
    "$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
        "printf '%s\n' '$TEXTO' | tee /etc/issue /etc/issue.net /etc/motd >/dev/null && printf '\nBanner /etc/issue.net\n' >> /etc/ssh/sshd_config && systemctl reload ssh && shutdown -r +30 '$MSG' && sync && echo __SOL_OK__"
    for _ in $(seq 1 30); do "$RT" exec "$C_VM" grep -q '__SOL_OK__' /run/vm/serial.log && break; sleep 1; done
    exit 0
fi
"$RT" exec "$C_VM" vm-teclear -d 2 '' 'root' 'root' \
    "printf '%s\n' '$TEXTO' | tee /etc/issue /etc/issue.net /etc/motd >/dev/null && sed -i 's/^Banner.*/Banner \/etc\/issue.net/' /etc/ssh/sshd_config.d/10-aula.conf && systemctl reload ssh && shutdown -r +30 '$MSG' && sync && echo __SOL_OK__"
for _ in $(seq 1 30); do "$RT" exec "$C_VM" grep -q '__SOL_OK__' /run/vm/serial.log && break; sleep 1; done
