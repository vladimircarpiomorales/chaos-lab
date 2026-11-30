#!/usr/bin/env bash
# Solución e2e de lpic1-escritorio-remoto (reto r106-escritorio-remoto); la ejecuta tests/e2e/probar.sh o tests/e2e/lpic_seco.sh
"$RT" exec -i --user root -w /home/alumno/retos/r106-escritorio-remoto "$C_LPIC" bash -s <<'SOL'
set -u
export RETO=/home/alumno/retos/r106-escritorio-remoto
# 1. arreglar X11Forwarding en sshd y reiniciar
sed -i 's/^X11Forwarding no/X11Forwarding yes/' /etc/ssh/sshd_config.d/10-no-x11.conf
# sin systemd en el contenedor: se recarga el demonio con SIGHUP (se vuelve a ejecutar con la configuración nueva)
pkill -HUP -x sshd
sleep 1
# 2. arreglar fichero de contraseña VNC de diseno
chown diseno:diseno /home/diseno/.vnc/passwd
chmod 600 /home/diseno/.vnc/passwd
# 3. reiniciar Xvnc con VncAuth (sin SecurityTypes None)
pkill -u diseno -f 'Xvnc :2' || true
sleep 1
runuser -u diseno -- setsid nohup Xvnc :2 -geometry 1024x768 -rfbauth /home/diseno/.vnc/passwd -desktop "diseno" >/tmp/xvnc2-fixed.log 2>&1 &
chown -R alumno:alumno "$RETO"
SOL
