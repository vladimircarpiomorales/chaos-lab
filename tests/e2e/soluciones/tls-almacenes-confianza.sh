#!/usr/bin/env bash
# Solución e2e de tls-almacenes-confianza (pack tls); la ejecuta tests/e2e/redes_seco.sh con PACK=tls
"$RT" exec -i "$C_CLI" bash -s <<'SOL'
set -e
cat /usr/local/share/ca-certificates/lab-root.crt >> /opt/consulta/cacert.pem
cat /usr/local/share/ca-certificates/lab-root.crt >> /etc/informes/ca.pem
SOL
