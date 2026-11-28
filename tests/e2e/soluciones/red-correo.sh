#!/usr/bin/env bash
# Solución e2e de red-correo (pack redes); la ejecuta tests/e2e/probar.sh o tests/e2e/redes_seco.sh

"$RT" exec -i "$C_MX1" bash -s <<'SOL'
set -e
ip addr add 10.21.1.1/24 dev eth0 2>/dev/null || true
useradd -m ana 2>/dev/null || true
echo 'ana:clave' | chpasswd
useradd -m marta 2>/dev/null || true
echo 'marta:clave' | chpasswd
[ -f /etc/postfix/main.cf ] || cp /usr/share/postfix/main.cf.debian /etc/postfix/main.cf
postconf -e "myhostname = mx1.uno.lab"
postconf -e "mydomain = uno.lab"
postconf -e "myorigin = \$mydomain"
postconf -e "mydestination = \$myhostname, \$mydomain, localhost"
postconf -e "inet_interfaces = all"
postconf -e "inet_protocols = ipv4"
postconf -e "mynetworks = 127.0.0.0/8 10.21.1.0/24"
postconf -e "home_mailbox = Maildir/"
postconf -e "maillog_file = /var/log/mail.log"
echo "dos.lab smtp:[10.21.1.2]" > /etc/postfix/transport
postmap /etc/postfix/transport
postconf -e "transport_maps = hash:/etc/postfix/transport"
postconf -e "alias_maps = hash:/etc/aliases"
postconf -e "alias_database = hash:/etc/aliases"
[ -f /etc/aliases ] || echo "postmaster: root" > /etc/aliases
newaliases
cat > /etc/dovecot/conf.d/99-lab.conf <<'EOF'
mail_driver = maildir
mail_path = ~/Maildir
mail_inbox_path = ~/Maildir
auth_allow_cleartext = yes
ssl = no
EOF
cat > /etc/dovecot/conf.d/90-sieve.conf <<'EOF'
protocol lda {
  mail_plugins {
    sieve = yes
  }
}
sieve_script personal {
  driver = file
  path = ~/sieve
  active_path = ~/.dovecot.sieve
}
EOF
chmod 644 /etc/dovecot/conf.d/99-lab.conf /etc/dovecot/conf.d/90-sieve.conf
postconf -e 'mailbox_command = /usr/lib/dovecot/dovecot-lda -f "$SENDER" -a "$RECIPIENT"'
cat > /home/marta/.dovecot.sieve <<'EOF'
require ["fileinto", "mailbox"];
if header :contains "subject" "factura" {
    fileinto :create "Facturas";
}
EOF
chown marta:marta /home/marta/.dovecot.sieve
postfix start
dovecot
SOL

"$RT" exec -i "$C_MX2" bash -s <<'SOL'
set -e
ip addr add 10.21.1.2/24 dev eth0 2>/dev/null || true
useradd -m luis 2>/dev/null || true
echo 'luis:clave' | chpasswd
[ -f /etc/postfix/main.cf ] || cp /usr/share/postfix/main.cf.debian /etc/postfix/main.cf
postconf -e "myhostname = mx2.dos.lab"
postconf -e "mydomain = dos.lab"
postconf -e "myorigin = \$mydomain"
postconf -e "mydestination = \$myhostname, \$mydomain, localhost"
postconf -e "inet_interfaces = all"
postconf -e "inet_protocols = ipv4"
postconf -e "mynetworks = 127.0.0.0/8 10.21.1.0/24"
postconf -e "home_mailbox = Maildir/"
postconf -e "maillog_file = /var/log/mail.log"
echo "uno.lab smtp:[10.21.1.1]" > /etc/postfix/transport
postmap /etc/postfix/transport
postconf -e "transport_maps = hash:/etc/postfix/transport"
postconf -e "alias_maps = hash:/etc/aliases"
postconf -e "alias_database = hash:/etc/aliases"
[ -f /etc/aliases ] || echo "postmaster: root" > /etc/aliases
newaliases
postfix start
SOL
