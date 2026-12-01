#!/usr/bin/env bash
# Construye las imágenes propias de Chaos Lab (herramientas de serie en cada nodo).
# Uso: ./images/construir.sh            -> construye todas
#      ./images/construir.sh nginx      -> solo una
# Si no existen, Chaos Lab usa las imágenes oficiales (sin nano/vim/ss/dig).
set -euo pipefail
DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# Versión de cada imagen: images/<nombre>/VERSION (si no existe, 1). Subirla obliga a reconstruir en arrancar.sh.
ver() { cat "${DIR}/$1/VERSION" 2>/dev/null || echo 1; }
# Motor de contenedores: CHAOS_RUNTIME=podman|docker, o el primero que haya (podman → docker)
RT="${CHAOS_RUNTIME:-}"
[ -z "$RT" ] && { command -v podman >/dev/null 2>&1 && RT=podman || RT=docker; }
# Enlaza cada imagen con el repo (GHCR la asocia al publicarla desde el CI)
LBL=(--label "org.opencontainers.image.source=https://github.com/vladimircarpiomorales/chaos-lab")
# ldap-srv y ldap-cli comparten una CA de laboratorio que se genera en cada construcción (en un directorio
# temporal, nunca en el repo): por eso se construyen siempre juntas, aunque se pida solo una.
construir_ldap() {
    local ctx; ctx="$(mktemp -d)"
    trap 'rm -rf "$ctx"' RETURN
    "${DIR}/ldap-pki.sh" "${ctx}/pki"
    cp -r "${DIR}/ldap-srv" "${DIR}/ldap-cli" "$ctx/"
    for n in ldap-srv ldap-cli; do
        echo "→ localhost/chaos-${n}:$(ver "$n")"
        "$RT" build "${LBL[@]}" -f "${DIR}/${n}/Containerfile" -t "localhost/chaos-${n}:$(ver "$n")" "$ctx"
    done
}
# dnslab-deb y dnslab-rocky (laboratorio DNS) comparten la clave TSIG y las claves DNSSEC de corp.lab, que se generan en
# cada construcción en un directorio temporal (nunca en el repo, ver dnslab-claves.sh): también se construyen siempre
# juntas. dnslab-deb parte de chaos-redes, que se construye antes si falta.
construir_dnslab() {
    local ctx n base; ctx="$(mktemp -d)"
    trap 'rm -rf "$ctx"' RETURN
    base="localhost/chaos-redes:$(ver redes)"
    "$RT" image inspect "$base" >/dev/null 2>&1 || { echo "→ $base (base de dnslab-deb)"; "$RT" build "${LBL[@]}" -f "${DIR}/redes/Containerfile" -t "$base" "${DIR}/redes"; }
    "${DIR}/dnslab-claves.sh" "${ctx}/claves" "$base" "$RT"
    cp -r "${DIR}/dnslab-comun" "${DIR}/dnslab-deb" "${DIR}/dnslab-rocky" "$ctx/"
    for n in dnslab-deb dnslab-rocky; do
        echo "→ localhost/chaos-${n}:$(ver "$n")"
        "$RT" build "${LBL[@]}" -f "${DIR}/${n}/Containerfile" -t "localhost/chaos-${n}:$(ver "$n")" "$ctx"
    done
}
LDAP_HECHO=0
DNSLAB_HECHO=0
for nombre in "${@:-debian lpic-debian lpic-fedora rocky nginx redis ldap-srv redes dnslab-deb dnslab-rocky arranque vm}"; do
    for n in $nombre; do
        case "$n" in
            ldap-srv|ldap-cli|ldap)
                [ "$LDAP_HECHO" = 1 ] || construir_ldap
                LDAP_HECHO=1;;
            dnslab-deb|dnslab-rocky|dnslab)
                [ "$DNSLAB_HECHO" = 1 ] || construir_dnslab
                DNSLAB_HECHO=1;;
            *)
                echo "→ localhost/chaos-${n}:$(ver "$n")"
                "$RT" build "${LBL[@]}" -f "${DIR}/${n}/Containerfile" -t "localhost/chaos-${n}:$(ver "$n")" "${DIR}/${n}";;
        esac
    done
done
