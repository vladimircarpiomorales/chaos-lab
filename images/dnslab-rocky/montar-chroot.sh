#!/bin/bash
# Deja el named de Rocky preparado para funcionar con o sin chroot en un contenedor sin privilegios.
# /usr/libexec/setup-named-chroot.sh monta bind mounts y hace mknod: no funciona sin privilegios. En su lugar, los
# ficheros REALES de named viven dentro de /var/named/chroot y fuera quedan enlaces simbólicos con las rutas de
# siempre (/etc/named.conf, /etc/named/, /var/named/slaves…). Así named normal y named en chroot ven lo mismo.
set -euo pipefail
R=/var/named/chroot
install -d "$R/etc/named" "$R/etc/crypto-policies/back-ends" "$R/var/named" "$R/run/named" "$R/dev"
# /etc/rndc.key: el servicio real lo genera al arrancar; aquí se genera ya (640 root:named, si no rndc no conecta)
rndc-confgen -a -c /etc/rndc.key >/dev/null 2>&1
cp /etc/crypto-policies/back-ends/bind.config "$R/etc/crypto-policies/back-ends/"
for f in /etc/named.conf /etc/named.rfc1912.zones /etc/named.root.key /etc/rndc.key; do
    mv "$f" "$R$f"; ln -s "$R$f" "$f"
done
chown root:named "$R/etc/rndc.key"; chmod 640 "$R/etc/rndc.key"
chown root:named "$R/etc/named.conf" "$R/etc/named.rfc1912.zones" "$R/etc/named.root.key"
# /etc/named (carpeta de la clave TSIG) y todo /var/named (menos el propio chroot)
rmdir /etc/named 2>/dev/null || cp -a /etc/named/. "$R/etc/named/" && rm -rf /etc/named
ln -s "$R/etc/named" /etc/named
chown root:named "$R/etc/named"; chmod 750 "$R/etc/named"
for f in /var/named/*; do
    [ "$f" = "$R" ] && continue
    # named.ca, named.empty… son enlaces relativos a /etc y /usr/share: dentro del chroot no llegarían, se copia el fichero real
    if [ -L "$f" ]; then cp -L "$f" "$R/var/named/$(basename "$f")"; rm -f "$f"; else mv "$f" "$R/var/named/"; fi
    ln -s "$R/var/named/$(basename "$f")" "$f"
done
install -d -o named -g named -m 770 "$R/var/named/slaves" "$R/var/named/data" "$R/var/named/dynamic" "$R/run/named" /run/named
# /var/named tiene que ser escribible por named (si no, «directory '/var/named' is not writable»)
chown root:named "$R/var/named"; chmod 1770 "$R/var/named"
chown -R root:named "$R/var/named/named."*; chmod 640 "$R/var/named/named."*
chown -R named:named "$R/var/named/slaves" "$R/var/named/data" "$R/var/named/dynamic"
