#!/usr/bin/env bash
# Solución e2e de tls-pq-hibrido (pack tls); la ejecuta tests/e2e/redes_seco.sh con PACK=tls
"$RT" exec -i "$C_WEB" bash -s <<'SOL'
set -e
sed -i 's#ssl_ecdh_curve .*#ssl_ecdh_curve X25519MLKEM768:X25519:prime256v1;#' /etc/nginx/sites-available/pagos
nginx -t
nginx -s reload
sleep 1
SOL
