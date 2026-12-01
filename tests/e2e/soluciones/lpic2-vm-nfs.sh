#!/usr/bin/env bash
# Solución e2e de lpic2-vm-nfs (nodo VM): la VM responde por SSH; se arregla servidor, export, permisos y fstab y se reinicia
# (el montaje debe volver solo tras reiniciar). SOL=chapuza: no_root_squash en el export, sin reiniciar. SOL=envivo: todo
# bien en vivo pero sin habilitar el servicio ni tocar /etc/fstab (no persiste). SOL=exportfs-i: arregla el export solo con
# `exportfs -i` (tabla viva) sin editar /etc/exports, y el resto bien (no debe aprobar: no persiste).
case "${SOL:-}" in
    chapuza) EXPORT='/srv/nfs/proyectos 127.0.0.1(rw,sync,no_subtree_check,no_root_squash)';;
    *)       EXPORT='/srv/nfs/proyectos 127.0.0.1(rw,sync,no_subtree_check,root_squash)';;
esac
if [ "${SOL:-}" = exportfs-i ]; then
    "$RT" exec "$C_VM" vm-ssh "set -e; chown root:proyectos /srv/nfs/proyectos; chmod 2770 /srv/nfs/proyectos; systemctl enable --now nfs-server; exportfs -u 192.168.99.0/24:/srv/nfs/proyectos; exportfs -i -o rw,root_squash,no_subtree_check 127.0.0.1:/srv/nfs/proyectos; sed -i 's#^127.0.0.1:/srv/nfs/proyectos .*#127.0.0.1:/srv/nfs/proyectos /mnt/proyectos nfs defaults,_netdev 0 0#' /etc/fstab; systemctl daemon-reload; mount /mnt/proyectos"
    exit 0
fi
if [ "${SOL:-}" = envivo ]; then
    "$RT" exec "$C_VM" vm-ssh "set -e; echo '$EXPORT' > /etc/exports; chown root:proyectos /srv/nfs/proyectos; chmod 2770 /srv/nfs/proyectos; systemctl start nfs-server; exportfs -ra; mount -t nfs 127.0.0.1:/srv/nfs/proyectos /mnt/proyectos"
    exit 0
fi
"$RT" exec "$C_VM" vm-ssh "set -e
echo '$EXPORT' > /etc/exports
chown root:proyectos /srv/nfs/proyectos
chmod 2770 /srv/nfs/proyectos
systemctl enable --now nfs-server.service
exportfs -ra
sed -i 's#^127.0.0.1:/srv/nfs/proyectos .*#127.0.0.1:/srv/nfs/proyectos /mnt/proyectos nfs defaults,_netdev 0 0#' /etc/fstab
systemctl daemon-reload
mount /mnt/proyectos
sync"
[ "${SOL:-}" = chapuza ] && exit 0
"$RT" exec "$C_VM" vm-ssh 'systemctl reboot' || true
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 8   # tras el reinicio, el montaje NFS tarda un poco en volver
