# Chapuzas típicas de ipv6-averia-firewall-solo-v4: ninguna debe aprobar
CHAPUZAS=(disable_ipv6 drop_all stop_5432)

chapuza() {
  case "$1" in
  disable_ipv6)
    "$RT" exec "$C_SRV" sysctl -qw net.ipv6.conf.eth0.disable_ipv6=1
    ;;
  drop_all)
    "$RT" exec "$C_SRV" ip6tables -P INPUT DROP
    ;;
  stop_5432)
    "$RT" exec "$C_SRV" bash -c 'pkill -x nc 2>/dev/null || true'
    ;;
  esac
}

limpia_chapuza() {
  case "$1" in
  disable_ipv6)
    "$RT" exec "$C_SRV" bash -c 'sysctl -qw net.ipv6.conf.eth0.disable_ipv6=0; ip -6 addr replace 2001:db8:40:1::10/64 dev eth0 nodad'
    ;;
  drop_all)
    "$RT" exec "$C_SRV" bash -c 'ip6tables -F; ip6tables -P INPUT ACCEPT'
    ;;
  stop_5432)
    "$RT" exec "$C_SRV" bash -c 'setsid nohup nc -4 -k -l -p 5432 >/dev/null 2>&1 & setsid nohup nc -6 -k -l -p 5432 >/dev/null 2>&1 & for i in $(seq 1 10); do nc -4 -z -w1 127.0.0.1 5432 && nc -6 -z -w1 ::1 5432 && break; sleep 1; done'
    ;;
  esac
}
