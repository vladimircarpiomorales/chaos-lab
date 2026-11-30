#!/usr/bin/env bash
# Solución e2e de red-apache-tls-roto (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh

"$RT" exec -i "$C_WEB" bash -s <<'SOL'
set -e
a2enmod ssl
a2ensite a.lab-ssl

cat > /etc/apache2/sites-available/a.lab.conf <<'EOF'
<VirtualHost *:80>
    ServerName a.lab
    Redirect permanent / https://a.lab/
</VirtualHost>
EOF

cat > /etc/apache2/sites-available/a.lab-ssl.conf <<'EOF'
<VirtualHost *:443>
    ServerName a.lab
    DocumentRoot /var/www/a.lab
    SSLEngine on
    SSLCertificateFile /etc/ssl/lab/a.lab.crt
    SSLCertificateKeyFile /etc/ssl/lab/a.lab.key
    <Directory /var/www/a.lab>
        Require all granted
    </Directory>
</VirtualHost>
EOF

apachectl configtest
apachectl graceful
sleep 1
SOL
