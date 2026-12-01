#!/usr/bin/env bash
# Solución e2e de lpic2-vm-opciones-fs (nodo VM): XFS con etiqueta y bloque de 2048 en /dev/vdb, montado por fstab con noatime,nodev,nosuid;
# se REINICIA para comprobar que monta solo. Variantes (SOL=…):
#   chapuza   monta a mano con las opciones y sin escribir en /etc/fstab (no persiste): no debe aprobar.
#   bloque    el XFS con el tamaño de bloque por defecto (4096) en vez de 2048: no debe aprobar.
case "${SOL:-}" in
    chapuza)
        "$RT" exec "$C_VM" vm-ssh 'set -e; mkfs.xfs -q -L PROYECTOS -b size=2048 /dev/vdb; mount -o noatime,nodev,nosuid /dev/vdb /srv/proyectos'
        exit 0;;
    bloque)
        "$RT" exec "$C_VM" vm-ssh 'set -e; mkfs.xfs -q -L PROYECTOS /dev/vdb; echo "LABEL=PROYECTOS /srv/proyectos xfs defaults,noatime,nodev,nosuid 0 2" >> /etc/fstab; systemctl daemon-reload; mount /srv/proyectos'
        exit 0;;
esac
"$RT" exec -i "$C_VM" vm-ssh 'bash -s' <<'FIX'
set -e
mkfs.xfs -q -L PROYECTOS -b size=2048 /dev/vdb
echo '/dev/vdb /srv/proyectos xfs defaults,noatime,nodev,nosuid 0 2' >> /etc/fstab
systemctl daemon-reload
mount /srv/proyectos
sync
FIX
"$RT" exec "$C_VM" vm-ssh 'systemctl reboot' || true
"$RT" exec -e VM_ESPERA_CAIDA=1 "$C_VM" vm-esperar 240
sleep 5
