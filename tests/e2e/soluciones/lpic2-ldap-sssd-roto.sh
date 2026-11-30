#!/usr/bin/env bash
# Solución e2e de lpic2-ldap-sssd-roto (reto ldap11); la ejecuta tests/e2e/probar.sh o tests/e2e/ldap_seco.sh
"$RT" exec -i --user root "$C_LDAP_CLI" bash -s <<'SOL'
sed -i -E 's/^passwd:.*/passwd: files systemd sss/; s/^group:.*/group: files systemd sss/' /etc/nsswitch.conf
sed -i 's#^ldap_tls_cacert[[:space:]]*=.*#ldap_tls_cacert = /etc/ldap/tls/ca.crt#' /etc/sssd/sssd.conf
sed -i 's#^ldap_search_base[[:space:]]*=.*#ldap_search_base = dc=lpic,dc=lab#' /etc/sssd/sssd.conf
pkill sssd || true
sleep 1
sssd -D
sss_cache -E
SOL
