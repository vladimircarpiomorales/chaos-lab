#!/usr/bin/env bash
# Solución e2e de tls-sni-default (pack tls); la ejecuta tests/e2e/redes_seco.sh con PACK=tls
"$RT" exec -i "$C_WEB" bash -s <<'SOL'
set -e
sed -i 's#server_name www.tienda.lab;#server_name tienda.lab www.tienda.lab;#' /etc/nginx/sites-available/tienda
nginx -t
nginx -s reload
sleep 1
SOL
"$RT" exec -i "$C_CLI" bash -s <<'SOL'
set -e
sed -i 's#openssl s_client -connect "$ip:443"#openssl s_client -connect "$ip:443" -servername "$n"#' /usr/local/bin/vigila-cert
grep -q -- '-servername "$n"' /usr/local/bin/vigila-cert
SOL
