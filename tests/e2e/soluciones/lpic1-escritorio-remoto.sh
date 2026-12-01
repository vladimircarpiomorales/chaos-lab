#!/usr/bin/env bash
# Solución e2e de lpic1-escritorio-remoto (reto r106-escritorio-remoto); la ejecuta tests/e2e/probar.sh o tests/e2e/lpic_seco.sh
# Ejecuta como el alumno (bash --rcfile /etc/bash.bashrc -i, igual que la terminal web) usando sudo para cambios de sistema.
"$RT" exec -i --user alumno -w /home/alumno/retos/r106-escritorio-remoto "$C_LPIC" bash --rcfile /etc/bash.bashrc -i <<'SOL'
set -u
export RETO=/home/alumno/retos/r106-escritorio-remoto
# 0. comprobar que DISPLAY=:0 ya viene cargado en la terminal del alumno
[ "${DISPLAY:-}" = ":0" ] || { echo "ERROR: DISPLAY no está definido en la terminal del alumno"; exit 1; }
# 1. arreglar X11Forwarding en sshd y recargar
echo alumno | sudo -S sed -i 's/^X11Forwarding no/X11Forwarding yes/' /etc/ssh/sshd_config.d/10-no-x11.conf
echo alumno | sudo -S pkill -HUP -x sshd
sleep 1
# 2. comprobar que ssh -X funciona directamente desde la terminal del alumno
ssh -n -X -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o PasswordAuthentication=no diseno@localhost 'xdpyinfo >/dev/null' || exit 1
# 3. arreglar fichero de contraseña VNC de diseno
echo alumno | sudo -S chown diseno:diseno /home/diseno/.vnc/passwd
echo alumno | sudo -S chmod 600 /home/diseno/.vnc/passwd
# 4. reiniciar Xvnc como diseno con VncAuth (sin SecurityTypes None)
echo alumno | sudo -S pkill -u diseno -f 'Xvnc :2' || true
sleep 1
echo alumno | sudo -S -u diseno setsid nohup Xvnc :2 -geometry 1024x768 -rfbauth /home/diseno/.vnc/passwd -desktop "diseno" >/tmp/xvnc2-fixed.log 2>&1 </dev/null &
sleep 1
SOL
