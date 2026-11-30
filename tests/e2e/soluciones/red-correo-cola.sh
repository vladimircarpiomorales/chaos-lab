#!/usr/bin/env bash
# Solución e2e de red-correo-cola (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh

"$RT" exec -i "$C_MX" bash -s <<'SOL'
postconf -e "mynetworks = 127.0.0.0/8 10.34.1.0/24"
chown -R ana:ana /home/ana/Maildir
chown -R marta:marta /home/marta/Maildir
cat > /home/marta/.dovecot.sieve <<'EOF'
require ["fileinto", "mailbox"];
if header :contains "subject" "factura" {
    fileinto :create "Facturas";
}
EOF
chown marta:marta /home/marta/.dovecot.sieve
postfix reload
postqueue -f
SOL
