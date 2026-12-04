# Chapuzas típicas de ipv6-averia-rdnss-bind: ninguna debe aprobar
CHAPUZAS=(resucitar_viejo dos_rdnss dos_rdnss_mismo_bloque solo_rdnss)

chapuza() {
  case "$1" in
  resucitar_viejo)
    # Resucita el servidor DNS retirado asignando ::9 a dns Y activando IPv6 en BIND (pc resuelve contra ::9)
    "$RT" exec -i "$C_DNS" bash -s <<'SOL'
[ -f /tmp/named.conf.options.orig ] || cp /etc/bind/named.conf.options /tmp/named.conf.options.orig
ip -6 addr replace 3fff:570:0:53::9/64 dev eth0 nodad
sed -i 's/listen-on-v6 { none; };/listen-on-v6 { any; };/' /etc/bind/named.conf.options
rndc reload
for i in $(seq 1 20); do
  dig -6 +short +time=1 +tries=1 @3fff:570:0:53::9 AAAA intranet.lab.example 2>/dev/null | grep -qx '3fff:570:0:53::80' && break
  sleep 0.5
done
SOL
    ;;
  dos_rdnss)
    # Arregla BIND y anuncia dos bloques RDNSS (el nuevo y el viejo)
    "$RT" exec -i "$C_R" bash -s <<'SOL'
[ -f /tmp/radvd.conf.orig ] || cp /etc/radvd.conf /tmp/radvd.conf.orig
sed -i 's|RDNSS 3fff:570:0:53::9 {|RDNSS 3fff:570:0:53::35 {\n        AdvRDNSSLifetime 20;\n    };\n    RDNSS 3fff:570:0:53::9 {|' /etc/radvd.conf
pkill -x radvd 2>/dev/null || :
sleep 1
radvd -u radvd
for i in $(seq 1 20); do pgrep -x radvd >/dev/null && break; sleep 0.5; done
SOL
    "$RT" exec -i "$C_DNS" bash -s <<'SOL'
[ -f /tmp/named.conf.options.orig ] || cp /etc/bind/named.conf.options /tmp/named.conf.options.orig
sed -i 's/listen-on-v6 { none; };/listen-on-v6 { any; };/' /etc/bind/named.conf.options
rndc reload
for i in $(seq 1 20); do
  dig -6 +short +time=1 +tries=1 @3fff:570:0:53::35 AAAA intranet.lab.example 2>/dev/null | grep -qx '3fff:570:0:53::80' && break
  sleep 0.5
done
SOL
    ;;
  dos_rdnss_mismo_bloque)
    # Arregla BIND y mete las dos direcciones en un único bloque RDNSS
    "$RT" exec -i "$C_R" bash -s <<'SOL'
[ -f /tmp/radvd.conf.orig ] || cp /etc/radvd.conf /tmp/radvd.conf.orig
sed -i 's|RDNSS 3fff:570:0:53::9 {|RDNSS 3fff:570:0:53::35 3fff:570:0:53::9 {|' /etc/radvd.conf
pkill -x radvd 2>/dev/null || :
sleep 1
radvd -u radvd
for i in $(seq 1 20); do pgrep -x radvd >/dev/null && break; sleep 0.5; done
SOL
    "$RT" exec -i "$C_DNS" bash -s <<'SOL'
[ -f /tmp/named.conf.options.orig ] || cp /etc/bind/named.conf.options /tmp/named.conf.options.orig
sed -i 's/listen-on-v6 { none; };/listen-on-v6 { any; };/' /etc/bind/named.conf.options
rndc reload
for i in $(seq 1 20); do
  dig -6 +short +time=1 +tries=1 @3fff:570:0:53::35 AAAA intranet.lab.example 2>/dev/null | grep -qx '3fff:570:0:53::80' && break
  sleep 0.5
done
SOL
    ;;
  solo_rdnss)
    # Arregla solo el RDNSS del router y deja BIND sin escuchar en IPv6
    "$RT" exec -i "$C_R" bash -s <<'SOL'
[ -f /tmp/radvd.conf.orig ] || cp /etc/radvd.conf /tmp/radvd.conf.orig
sed -i 's/RDNSS 3fff:570:0:53::9 {/RDNSS 3fff:570:0:53::35 {/' /etc/radvd.conf
pkill -x radvd 2>/dev/null || :
sleep 1
radvd -u radvd
for i in $(seq 1 20); do pgrep -x radvd >/dev/null && break; sleep 0.5; done
SOL
    ;;
  esac
}

limpia_chapuza() {
  case "$1" in
  resucitar_viejo)
    "$RT" exec -i "$C_DNS" bash -s <<'SOL'
ip -6 addr del 3fff:570:0:53::9/64 dev eth0 2>/dev/null || true
[ -f /tmp/named.conf.options.orig ] && cp /tmp/named.conf.options.orig /etc/bind/named.conf.options
rndc reload
for i in $(seq 1 20); do
  dig -4 +short +time=1 +tries=1 @192.0.2.35 A intranet.lab.example 2>/dev/null | grep -qx '192.0.2.80' && break
  sleep 0.5
done
SOL
    ;;
  dos_rdnss|dos_rdnss_mismo_bloque)
    "$RT" exec -i "$C_R" bash -s <<'SOL'
[ -f /tmp/radvd.conf.orig ] && cp /tmp/radvd.conf.orig /etc/radvd.conf
pkill -x radvd 2>/dev/null || :
sleep 1
radvd -u radvd
for i in $(seq 1 20); do pgrep -x radvd >/dev/null && break; sleep 0.5; done
SOL
    "$RT" exec -i "$C_DNS" bash -s <<'SOL'
[ -f /tmp/named.conf.options.orig ] && cp /tmp/named.conf.options.orig /etc/bind/named.conf.options
rndc reload
for i in $(seq 1 20); do
  dig -4 +short +time=1 +tries=1 @192.0.2.35 A intranet.lab.example 2>/dev/null | grep -qx '192.0.2.80' && break
  sleep 0.5
done
SOL
    ;;
  solo_rdnss)
    "$RT" exec -i "$C_R" bash -s <<'SOL'
[ -f /tmp/radvd.conf.orig ] && cp /tmp/radvd.conf.orig /etc/radvd.conf
pkill -x radvd 2>/dev/null || :
sleep 1
radvd -u radvd
for i in $(seq 1 20); do pgrep -x radvd >/dev/null && break; sleep 0.5; done
SOL
    ;;
  esac
}
