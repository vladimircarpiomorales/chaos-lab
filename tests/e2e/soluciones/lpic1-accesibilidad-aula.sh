#!/usr/bin/env bash
# Solución e2e de lpic1-accesibilidad-aula (reto r106-accesibilidad-aula); la ejecuta tests/e2e/probar.sh o tests/e2e/lpic_seco.sh
"$RT" exec -i --user root -w /home/alumno/retos/r106-accesibilidad-aula "$C_LPIC" bash -s <<'SOL'
set -u
export RETO=/home/alumno/retos/r106-accesibilidad-aula
mkdir -p /etc/dconf/profile /etc/dconf/db/local.d/locks
# perfil correcto: lee la base de datos del sistema local
cat > /etc/dconf/profile/user <<'F'
user-db:user
system-db:local
F
# keyfile con los valores pedidos (elimina cualquier viejo)
cat > /etc/dconf/db/local.d/00-accesibilidad <<'F'
[org/gnome/desktop/interface]
text-scaling-factor=1.5

[org/gnome/desktop/a11y/interface]
high-contrast=true

[org/gnome/desktop/a11y/keyboard]
stickykeys-enable=true
slowkeys-enable=true
slowkeys-delay=300

[org/gnome/desktop/a11y/applications]
screen-reader-enabled=true
F
# elimina el fichero viejo que desactivaba el alto contraste
rm -f /etc/dconf/db/local.d/99-viejo
# bloquea escalado y alto contraste
cat > /etc/dconf/db/local.d/locks/00-accesibilidad <<'F'
/org/gnome/desktop/interface/text-scaling-factor
/org/gnome/desktop/a11y/interface/high-contrast
F
# compila las bases de datos dconf
dconf update
# notas.txt
cat > notas.txt <<'F'
Orca es el lector de pantalla de GNOME.
Un dispositivo braille permite leer la pantalla con celdas de puntos.
Las teclas de ratón se controlan desde el teclado numérico (mouse keys).
F
chown -R alumno:alumno "$RETO"
SOL
