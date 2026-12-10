#!/usr/bin/env bash
# Solución e2e de tls-endurecer (pack tls); la ejecuta tests/e2e/redes_seco.sh con PACK=tls
"$RT" exec -i "$C_WEB" bash -s <<'SOL'
set -e
cat > /etc/nginx/sites-available/tienda <<'EOT'
server {
    listen 80;
    server_name tienda.lab;
    return 301 https://$host$request_uri;
}

server {
    listen 443 ssl;
    server_name tienda.lab;
    ssl_certificate     /etc/ssl/lab/tienda.lab.crt;
    ssl_certificate_key /etc/ssl/lab/tienda.lab.key;

    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_ciphers ECDHE-RSA-AES256-GCM-SHA384:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-RSA-CHACHA20-POLY1305;
    add_header Strict-Transport-Security "max-age=31536000" always;

    root /var/www/tienda;

    location /estatico/ {
        add_header Cache-Control "public, max-age=3600";
        add_header Strict-Transport-Security "max-age=31536000" always;
    }
}
EOT
nginx -t
nginx -s reload
sleep 1
SOL
