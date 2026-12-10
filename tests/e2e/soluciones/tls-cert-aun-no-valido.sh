#!/usr/bin/env bash
# Solución e2e de tls-cert-aun-no-valido (pack tls); la ejecuta tests/e2e/redes_seco.sh con PACK=tls
"$RT" exec -i "$C_WEB" bash -s <<'SOL'
set -e
cd /etc/ssl/lab-ca
openssl x509 -req -in portal.lab.csr -CA root.crt -CAkey root.key -CAcreateserial -out /etc/ssl/lab/portal.lab.crt -days 90 -extfile portal.lab.ext
nginx -t
nginx -s reload
sleep 1
SOL
