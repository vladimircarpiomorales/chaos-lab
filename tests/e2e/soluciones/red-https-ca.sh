#!/usr/bin/env bash
# Solución e2e de red-https-ca (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh

# En web1: crear CA, firmar certificado, activar Apache SSL y redirect
"$RT" exec -i "$C_WEB1" bash -s <<'SOL'
set -e
mkdir -p /etc/ssl/lab
cd /etc/ssl/lab
openssl req -x509 -newkey rsa:2048 -nodes -keyout ca.key -out ca.crt -days 365 -subj "/CN=CA del lab" >/dev/null 2>&1
openssl req -newkey rsa:2048 -nodes -keyout a.lab.key -out a.lab.csr -subj "/CN=a.lab" >/dev/null 2>&1
printf "subjectAltName=DNS:a.lab\n" > san.ext
openssl x509 -req -in a.lab.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out a.lab.crt -days 90 -extfile san.ext >/dev/null 2>&1

cat > /etc/apache2/sites-available/a.lab.conf <<'FIN'
<VirtualHost *:80>
    ServerName a.lab
    Redirect permanent / https://a.lab/
</VirtualHost>
FIN

cat > /etc/apache2/sites-available/a.lab-ssl.conf <<'FIN'
<VirtualHost *:443>
    ServerName a.lab
    DocumentRoot /var/www/a.lab
    SSLEngine on
    SSLCertificateFile /etc/ssl/lab/a.lab.crt
    SSLCertificateKeyFile /etc/ssl/lab/a.lab.key
</VirtualHost>
FIN

a2enmod ssl >/dev/null
a2ensite a.lab a.lab-ssl >/dev/null
apachectl configtest
apachectl start
sleep 1
SOL

# Copiar el certificado de la CA al cliente y ejecutar update-ca-certificates
CA_CRT=$("$RT" exec "$C_WEB1" cat /etc/ssl/lab/ca.crt)
echo "$CA_CRT" | "$RT" exec -i "$C_PC" bash -c 'mkdir -p /usr/local/share/ca-certificates && cat > /usr/local/share/ca-certificates/lab-ca.crt && update-ca-certificates >/dev/null'
