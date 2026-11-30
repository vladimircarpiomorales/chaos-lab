#!/usr/bin/env bash
# Prueba en seco del pack dnslab (chaos_lab/packs/dnslab.json), SIN el servidor de Chaos Lab. Dos partes:
#   1) cada escenario del pack (con redes_seco.sh): el corrector empieza con algún ✘ y, tras la solución
#      (tests/e2e/soluciones/<id>.sh), acaba todo en ✔.
#   2) «dnslab-fase N» (N = 1..5) en los 5 nodos del laboratorio completo: tras preparar la fase N, tienen que pasar
#      TODAS las comprobaciones de las fases 1..N (el comprobar() del dns-lab original traducido a sondas por efecto,
#      sin systemctl/resolvectl/netplan ni Internet). Sobre esas fases se apoyan los retos del pack.
# Contenedores y redes propios (dnsseco-*, nunca chaoslab-*); se borran al terminar.
# Uso: tests/e2e/dnslab_seco.sh [-v] [escenarios|fases]      sin argumentos: las dos partes
#      tests/e2e/dnslab_seco.sh escenarios [id …]   |   tests/e2e/dnslab_seco.sh fases [N …]
set -uo pipefail
AQUI="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
RT="${CHAOS_RUNTIME:-}"; [ -z "$RT" ] && { command -v podman >/dev/null 2>&1 && RT=podman || RT=docker; }
export CHAOS_RUNTIME="$RT" PACK=dnslab PFX=dnsseco-
VERBOSE=""; ARGS=()
for a in "$@"; do [ "$a" = "-v" ] && VERBOSE=-v || ARGS+=("$a"); done
PARTE="${ARGS[0]:-todo}"; RESTO=("${ARGS[@]:1}")
rc_total=0

# ------------------------------------------------------------------------------------------------ parte 1
if [ "$PARTE" = todo ] || [ "$PARTE" = escenarios ]; then
    echo "== Escenarios del pack dnslab"
    "$AQUI/redes_seco.sh" $VERBOSE "${RESTO[@]}" || rc_total=1
fi
[ "$PARTE" = todo ] || [ "$PARTE" = fases ] || exit $rc_total

# ------------------------------------------------------------------------------------------------ parte 2
limpiar() {
    "$RT" ps -aq --filter "name=^${PFX}" 2>/dev/null | xargs -r "$RT" rm -f >/dev/null 2>&1
    "$RT" network ls --format '{{.Name}}' 2>/dev/null | grep "^${PFX}" | xargs -r "$RT" network rm -f >/dev/null 2>&1
}
trap limpiar EXIT

# sondas: sonda FASE ROL "etiqueta" 'orden'   (se ejecutan en ese nodo; cada una reintenta unos segundos, como el original)
FASES=(); ROLES_S=(); ETIQ=(); ORD=()
sonda() { FASES+=("$1"); ROLES_S+=("$2"); ETIQ+=("$3"); ORD+=("$4"); }
D="dig +time=2 +tries=1"

# ---- fase 1
sonda 1 ns1 "named-checkconf y named-checkzone dan OK" 'named-checkconf && named-checkzone corp.lab /etc/bind/zonas/db.corp.lab'
sonda 1 cli "ns1 contesta portal.corp.lab = 10.10.10.50 con aa" "$D @10.10.10.10 portal.corp.lab | grep -q 'flags: qr aa' && [ \"\$($D +short @10.10.10.10 portal.corp.lab)\" = 10.10.10.50 ]"
sonda 1 cli "inversa IPv4: 10.10.10.25 -> correo.corp.lab." "[ \"\$($D +short @10.10.10.10 -x 10.10.10.25)\" = correo.corp.lab. ]"
sonda 1 cli "inversa IPv6: fd00:10::100 -> cli.corp.lab." "[ \"\$($D +short @10.10.10.10 -x fd00:10::100)\" = cli.corp.lab. ]"
sonda 1 cli "GENERATE: pc-115 y su PTR" "[ \"\$($D +short @10.10.10.10 pc-115.corp.lab)\" = 10.10.10.115 ] && [ \"\$($D +short @10.10.10.10 -x 10.10.10.115)\" = pc-115.corp.lab. ]"
sonda 1 cli "MX de corp.lab = 10 correo.corp.lab." "[ \"\$($D +short @10.10.10.10 corp.lab MX)\" = '10 correo.corp.lab.' ]"
# (el original pedía www.debian.org: sin Internet se comprueba el flag ra, «recursion available», que solo sale a quien tiene recursión)
sonda 1 cli "ns1 ofrece recursión a la LAN (flag ra)" "$D @10.10.10.10 portal.corp.lab | grep -q 'flags: qr aa rd ra'"
sonda 1 cli "cli usa ns1 con «search corp.lab» (getent hosts portal)" "getent hosts portal | grep -q 10.10.10.50"
# ---- fase 2
sonda 2 ns2 "ns2: named activo y firewalld deja pasar dns" "{ named-svc status || named-chroot status; } >/dev/null && firewall-cmd --list-services | grep -qw dns"
sonda 2 ns2 "ns2 tiene las zonas copiadas en /var/named/slaves (texto)" "grep -q portal /var/named/slaves/db.corp.lab && ls /var/named/slaves/db.10.10.10 /var/named/slaves/db.fd00-10"
sonda 2 cli "ns2 contesta portal.corp.lab con aa desde cli" "$D @10.10.10.11 portal.corp.lab | grep -q 'flags: qr aa'"
sonda 2 cli "mismo serial en ns1 y ns2" "[ \"\$($D +short @10.10.10.10 corp.lab SOA | cut -d' ' -f3)\" = \"\$($D +short @10.10.10.11 corp.lab SOA | cut -d' ' -f3)\" ]"
sonda 2 cli "AXFR SIN clave desde cli: rechazado" "$D @10.10.10.10 corp.lab AXFR | grep -q 'Transfer failed'"
sonda 2 ns2 "AXFR SIN clave desde ns2: rechazado (manda la clave, no la IP)" "$D @10.10.10.10 corp.lab AXFR | grep -q 'Transfer failed'"
sonda 2 ns2 "AXFR CON la clave TSIG desde ns2: funciona" "$D @10.10.10.10 corp.lab AXFR -k /etc/named/ns1-ns2.key | grep -q 'XFR size'"
# ---- fase 3
sonda 3 cli "ns1 sin recursión devuelve la DELEGACIÓN (NS + glue), sin aa" "o=\$($D @10.10.10.10 git.dev.corp.lab +norecurse); echo \"\$o\" | grep -q 'AUTHORITY: 1' && echo \"\$o\" | grep -q 172.16.20.20 && ! echo \"\$o\" | grep -q 'flags: qr aa'"
sonda 3 cli "cli resuelve git.dev.corp.lab = 172.16.20.31" "[ \"\$($D +short git.dev.corp.lab)\" = 172.16.20.31 ]"
sonda 3 dev "dev es autoritativo de dev.corp.lab (aa)" "$D @172.16.20.20 jenkins.dev.corp.lab | grep -q 'flags: qr aa'"
sonda 3 dev "dev resuelve portal.corp.lab reenviando a ns1" "[ \"\$($D +short @127.0.0.1 portal.corp.lab)\" = 10.10.10.50 ]"
sonda 3 cli "ns2 también resuelve git.dev.corp.lab (forward hacia ns1)" "[ \"\$($D +short @10.10.10.11 git.dev.corp.lab)\" = 172.16.20.31 ]"
sonda 3 cli "inversa de la DMZ: 172.16.20.20 -> ns1.dev.corp.lab." "[ \"\$($D +short @10.10.10.11 -x 172.16.20.20)\" = ns1.dev.corp.lab. ]"
# ---- fase 4
sonda 4 cli "desde la LAN, portal.corp.lab = 10.10.10.50 (vista interna)" "[ \"\$($D +short @10.10.10.10 portal.corp.lab)\" = 10.10.10.50 ]"
sonda 4 ext "desde la DMZ, portal.corp.lab = 203.0.113.50 (vista externa)" "[ \"\$($D +short @172.16.20.10 portal.corp.lab)\" = 203.0.113.50 ]"
sonda 4 dev "dev (en la ACL) ve la vista interna" "[ \"\$($D +short @172.16.20.10 portal.corp.lab)\" = 10.10.10.50 ]"
sonda 4 ext "desde fuera no se ve ldap (NXDOMAIN)" "$D @172.16.20.10 ldap.corp.lab | grep -q 'status: NXDOMAIN'"
sonda 4 ext "desde fuera NO hay recursión: www.debian.org -> REFUSED" "$D @172.16.20.10 www.debian.org | grep -q 'status: REFUSED'"
sonda 4 ext "desde fuera NO se lleva la zona (AXFR fallido)" "$D @172.16.20.10 corp.lab AXFR | grep -q 'Transfer failed'"
sonda 4 cli "versión oculta en ns1 y ns2" "$D +short @10.10.10.10 version.bind chaos txt | grep -q 'no disponible' && $D +short @10.10.10.11 version.bind chaos txt | grep -q 'no disponible'"
sonda 4 ns1 "las consultas quedan en /var/log/named/consultas.log" "grep -q '172.16.20.100#.*portal.corp.lab' /var/log/named/consultas.log"
# (el original miraba systemctl is-active named-chroot y /proc/PID/root; aquí /proc/PID/root no se puede leer: se mira la orden)
sonda 4 ns2 "ns2 corre en chroot (named -t /var/named/chroot)" "ps -o args= -C named | grep -q -- '-t /var/named/chroot'"
sonda 4 cli "ns2 sigue copiando de la vista interna (portal = 10.10.10.50 con aa)" "o=\$($D @10.10.10.11 portal.corp.lab); echo \"\$o\" | grep -q 'flags: qr aa' && echo \"\$o\" | grep -qE 'IN[[:space:]]+A[[:space:]]+10.10.10.50'"
sonda 4 ext "ext usa /etc/resolv.conf clásico y resuelve portal" "[ -f /etc/resolv.conf ] && [ ! -L /etc/resolv.conf ] && getent hosts portal | grep -q 203.0.113.50"
# ---- fase 5
sonda 5 cli "corp.lab tiene 2 DNSKEY (KSK 257 + ZSK 256)" "[ \"\$($D +short @10.10.10.10 corp.lab DNSKEY | awk '{print \$1}' | sort | tr '\\n' ' ')\" = '256 257 ' ]"
sonda 5 cli "ns1 devuelve firmas RRSIG con +dnssec" "$D @10.10.10.10 portal.corp.lab +dnssec | grep -q RRSIG"
sonda 5 ns2 "ns2 recibió la zona firmada por AXFR" "grep -q RRSIG /var/named/slaves/db.corp.lab"
sonda 5 dev "dev valida: respuesta con flag ad" "$D @127.0.0.1 portal.corp.lab +dnssec | grep -qE 'flags: qr rd ra ad'"
sonda 5 cli "delv en cli con el ancla: fully validated" "delv -a /etc/corp.lab.anchor +root=corp.lab @10.10.10.10 portal.corp.lab 2>&1 | grep -q 'fully validated'"
sonda 5 ns1 "existe el dsset" "grep -q ' DS ' /etc/bind/zonas/dsset-corp.lab."

levantar() {  # los 5 nodos con los mismos flags que el motor (redes manuales sin IPAM)
    limpiar
    local n; for n in lan dmz; do "$RT" network create --internal --ipam-driver none "${PFX}$n" >/dev/null || return 1; done
    local rol img red2
    for rol in ns1 ns2 dev cli ext; do
        case "$rol" in ns2) img=dnslab-rocky;; *) img=dnslab-deb;; esac
        case "$rol" in ns1|cli|ns2) red=${PFX}lan;; *) red=${PFX}dmz;; esac
        "$RT" run -d --rm --user root --name "${PFX}$rol" --hostname "$rol" --memory 384m --network "$red" --network-alias "$rol" \
            --cap-add NET_ADMIN --cap-add NET_RAW "localhost/chaos-${img}:1" sh -c 'trap : TERM INT; while true; do sleep 30; done' >/dev/null || return 1
        [ "$rol" = ns1 ] && { "$RT" network connect --alias ns1 "${PFX}dmz" "${PFX}ns1" || return 1; }
    done
    return 0
}

echo "== dnslab-fase N en los 5 nodos (comprobar() de las fases 1..N)"
FASES_PEDIDAS=("${RESTO[@]}"); [ ${#FASES_PEDIDAS[@]} -eq 0 ] && FASES_PEDIDAS=(1 2 3 4 5)
for N in "${FASES_PEDIDAS[@]}"; do
    levantar || { echo "FALLA fase $N: no se pudieron crear los nodos"; rc_total=1; continue; }
    t0=$(date +%s); ok=1
    for rol in ns1 ns2 dev cli ext; do
        salida=$("$RT" exec "${PFX}$rol" dnslab-fase "$N" "$rol" 2>&1) || { echo "FALLA fase $N: dnslab-fase $N $rol: $salida"; ok=0; break; }
        "$RT" exec "${PFX}$rol" test -e /usr/local/share/dnslab && { echo "FALLA fase $N: en $rol sigue /usr/local/share/dnslab (solución a la vista)"; ok=0; break; }
    done
    [ $ok = 1 ] || { rc_total=1; continue; }
    t1=$(date +%s); bien=0; mal=0; malas=()
    for i in "${!FASES[@]}"; do
        [ "${FASES[$i]}" -le "$N" ] || continue
        r=1
        for _ in 1 2 3 4 5; do
            "$RT" exec -i "${PFX}${ROLES_S[$i]}" bash -c "${ORD[$i]}" >/dev/null 2>&1 && { r=0; break; }; sleep 1
        done
        if [ $r = 0 ]; then bien=$((bien+1)); [ -n "$VERBOSE" ] && echo "  ✔ ${ETIQ[$i]}"
        else mal=$((mal+1)); malas+=("${FASES[$i]}·${ROLES_S[$i]}: ${ETIQ[$i]}"); fi
    done
    if [ $mal -eq 0 ]; then echo "OK    fase $N  ✔$bien de $bien sondas de las fases 1..$N  (preparar los 5 nodos: $((t1 - t0)) s)"
    else echo "FALLA fase $N  ✔$bien/✘$mal"; printf '   ✘ %s\n' "${malas[@]}"; rc_total=1; fi
done
exit $rc_total
