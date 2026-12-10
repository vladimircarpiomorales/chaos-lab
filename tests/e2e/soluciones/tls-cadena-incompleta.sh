#!/usr/bin/env bash
# Solución e2e de tls-cadena-incompleta (pack tls); la ejecuta tests/e2e/redes_seco.sh con PACK=tls
"$RT" exec -i "$C_WEB" bash -s <<'SOL'
set -e
cat /etc/ssl/lab/portal.lab.crt /etc/ssl/lab/ca-intermedia.crt > /etc/ssl/lab/portal.lab.fullchain.pem
sed -i 's#ssl_certificate .*#ssl_certificate     /etc/ssl/lab/portal.lab.fullchain.pem;#' /etc/nginx/sites-available/portal
nginx -t
nginx -s reload
sleep 1
SOL
