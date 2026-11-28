#!/usr/bin/env bash
# Solución e2e de red-web-proxy (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh
# Apache con dos virtual host por nombre y zona privada con autenticación básica
"$RT" exec -i "$C_WEB1" bash -s <<'SOL'
mkdir -p /var/www/a.lab/privado /var/www/b.lab /var/run/apache2
echo "sitio A" > /var/www/a.lab/index.html
echo "zona privada" > /var/www/a.lab/privado/index.html
echo "sitio B" > /var/www/b.lab/index.html
cat > /etc/apache2/sites-available/a.lab.conf <<'FIN'
<VirtualHost *:80>
    ServerName a.lab
    DocumentRoot /var/www/a.lab

    <Directory /var/www/a.lab/privado>
        AuthType Basic
        AuthName "Zona privada"
        AuthUserFile /etc/apache2/.htpasswd
        Require valid-user
    </Directory>
</VirtualHost>
FIN
cat > /etc/apache2/sites-available/b.lab.conf <<'FIN'
<VirtualHost *:80>
    ServerName b.lab
    DocumentRoot /var/www/b.lab
</VirtualHost>
FIN
htpasswd -bc /etc/apache2/.htpasswd ana clave
a2ensite a.lab b.lab
apachectl configtest
apachectl start
sleep 2
SOL

# nginx como proxy inverso y balanceador delante de los dos backends
"$RT" exec -i "$C_PX" bash -s <<'SOL'
cat > /etc/nginx/conf.d/tienda.conf <<'FIN'
upstream backends {
    zone backends 64k;
    server 10.19.1.11;
    server 10.19.1.12;
}

server {
    listen 80;
    server_name tienda.lab;

    location / {
        proxy_pass http://backends;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }
}
FIN
nginx -t
nginx
sleep 1
SOL
