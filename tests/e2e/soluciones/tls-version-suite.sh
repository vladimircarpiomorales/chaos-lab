#!/usr/bin/env bash
# Solución e2e de tls-version-suite (pack tls); la ejecuta tests/e2e/redes_seco.sh con PACK=tls
"$RT" exec -i "$C_WEB" bash -s <<'SOL'
set -e
sed -i 's#ssl_protocols .*#ssl_protocols TLSv1.2 TLSv1.3;#' /etc/nginx/sites-available/intranet
nginx -t
nginx -s reload
SOL
"$RT" exec -i "$C_CLI" bash -s <<'SOL'
set -e
sed -i 's#^CipherString.*#CipherString = ECDHE-RSA-AES256-GCM-SHA384:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-RSA-CHACHA20-POLY1305#' /etc/consulta/openssl.cnf
sleep 1
SOL
