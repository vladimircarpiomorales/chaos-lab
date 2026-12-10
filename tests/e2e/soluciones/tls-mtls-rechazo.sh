#!/usr/bin/env bash
# Solución e2e de tls-mtls-rechazo (pack tls); la ejecuta tests/e2e/redes_seco.sh con PACK=tls
"$RT" exec -i "$C_WEB" bash -s <<'SOL'
set -e
sed -i 's#ssl_client_certificate .*#ssl_client_certificate /etc/ssl/lab/ca-clientes.crt;#' /etc/nginx/sites-available/api
nginx -t
nginx -s reload
sed -i 's#^extendedKeyUsage.*#extendedKeyUsage = clientAuth#' /root/ca-clientes/cliente.ext
cd /root/ca-clientes
openssl x509 -req -in solicitudes/cliente.csr -CA ca-clientes.crt -CAkey ca-clientes.key -CAcreateserial -out /srv/ca-pub/cliente.crt -days 365 -extfile cliente.ext
sleep 1
SOL
"$RT" exec -i "$C_CLI" bash -s <<'SOL'
set -e
curl -s -m5 -f -o /etc/cliente-api/cliente.crt http://10.44.1.11:8080/cliente.crt
SOL
