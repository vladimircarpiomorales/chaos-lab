#!/usr/bin/env bash
# Genera las claves FIJAS del laboratorio DNS de Chaos Lab (pack «dnslab») en el directorio que se le pase:
#   ns1-ns2.key                             clave TSIG de las transferencias ns1 -> ns2
#   claves/Kcorp.lab.+013+*.{key,private}   KSK y ZSK de la zona corp.lab (ECDSAP256SHA256)
#   corp.lab.anchor                         ancla de confianza (la KSK) para dev y cli
# La llama construir.sh en un directorio temporal: ninguna clave se guarda en el repo. Se generan UNA vez por
# construcción y las dos imágenes (dnslab-deb y dnslab-rocky) se construyen siempre juntas con las mismas claves.
# Las claves DNSSEC se crean dentro de un contenedor (chaos-redes, que ya trae dnssec-keygen): el equipo no necesita BIND.
set -euo pipefail
OUT="${1:?uso: dnslab-claves.sh <directorio de salida> <imagen con dnssec-keygen> [motor de contenedores]}"
IMG="${2:?falta la imagen con dnssec-keygen}"
RT="${3:-podman}"
mkdir -p "$OUT/claves"; OUT="$(cd "$OUT" && pwd)"
# TSIG hmac-sha256: 32 bytes aleatorios en base64 (es lo que hace tsig-keygen)
printf 'key "ns1-ns2" {\n\talgorithm hmac-sha256;\n\tsecret "%s";\n};\n' "$(openssl rand -base64 32)" > "$OUT/ns1-ns2.key"
# DNSSEC: ZSK y KSK de corp.lab, como root dentro del contenedor (en rootless = tu usuario fuera)
"$RT" run --rm -v "$OUT/claves:/claves" "$IMG" sh -c '
  cd /claves
  dnssec-keygen -K . -a ECDSAP256SHA256 -n ZONE corp.lab >/dev/null 2>&1
  dnssec-keygen -K . -a ECDSAP256SHA256 -f KSK -n ZONE corp.lab >/dev/null 2>&1
  chmod 644 *'
# ancla de confianza en el formato de BIND: la KSK (flags 257) en una sola pieza base64
awk '/DNSKEY/ && !/^;/ { for (i=1; i<=NF; i++) if ($i == "DNSKEY") j = i
      if ($(j+1) != 257) next
      k = ""; for (i=j+4; i<=NF; i++) k = k $i
      printf "trust-anchors {\n    corp.lab. static-key %s %s %s \"%s\";\n};\n", $(j+1), $(j+2), $(j+3), k }' \
    "$OUT"/claves/Kcorp.lab.*.key > "$OUT/corp.lab.anchor"
[ -s "$OUT/corp.lab.anchor" ] || { echo "no se pudo generar el ancla de confianza" >&2; exit 1; }
chmod 644 "$OUT/ns1-ns2.key" "$OUT/corp.lab.anchor"
