#!/usr/bin/env bash
# Prueba en seco de los escenarios «nodo VM» (packs chaos_lab/packs/lpic1_vm.json y lpic2_vm.json, imagen chaos-vm), SIN el servidor de Chaos Lab.
# Reutiliza redes_seco.sh (mismos comandos que el motor: run con --device /dev/kvm y memoria, setup_sh, check_script con su
# `timeout`), con contenedores propios vmseco-* (nunca chaoslab-*): por cada escenario el corrector debe dar ✘ nada más
# desplegar y todo ✔ tras la solución e2e (tests/e2e/soluciones/<id>.sh, que teclea por la consola serie y reinicia la VM).
# Uso: tests/e2e/vm_seco.sh [id …] [-v]       (sin ids: todos los del pack)
#      tests/e2e/vm_seco.sh --medir           solo mide: arranque en frío de la VM hasta que responde SSH
# Con /dev/kvm la VM arranca en segundos; sin él, QEMU usa TCG (minutos: el motor lo avisa en la UI).
AQUI="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
RT="${CHAOS_RUNTIME:-}"; [ -z "$RT" ] && { command -v podman >/dev/null 2>&1 && RT=podman || RT=docker; }
if [ "${1:-}" = "--medir" ]; then
    KVM=(); [ -w /dev/kvm ] && KVM=(--device /dev/kvm); [ "$RT" = podman ] && [ -w /dev/kvm ] && KVM+=(--group-add keep-groups)
    "$RT" rm -f vmseco-medida >/dev/null 2>&1
    "$RT" run -d --rm --name vmseco-medida --memory 1280m "${KVM[@]}" localhost/chaos-vm:3 sleep 600 >/dev/null || exit 2
    t0=$(date +%s.%N)
    "$RT" exec vmseco-medida vm-iniciar
    "$RT" exec vmseco-medida vm-esperar 300; rc=$?
    t1=$(date +%s.%N)
    echo "arranque en frío hasta SSH: $(echo "$t1 - $t0" | bc) s (rc=$rc, $([ -w /dev/kvm ] && echo con || echo sin) KVM)"
    "$RT" exec vmseco-medida vm-ssh 'systemd-analyze 2>/dev/null | head -1; free -m | sed -n 2p; df -h / | tail -1'
    "$RT" rm -f vmseco-medida >/dev/null 2>&1
    exit $rc
fi
export PFX=vmseco-
# Packs de nodos VM. Sin ids, recorre todos los escenarios de ambos; con ids, cada uno va con el pack que lo contiene.
PACKS=(lpic1_vm lpic2_vm)
VERB=(); IDS=()
for a in "$@"; do [ "$a" = "-v" ] && VERB=(-v) || IDS+=("$a"); done
PY="${PY:-$HOME/Proyectos/MiPanelControl/venv/bin/python}"; [ -x "$PY" ] || PY=python3
REPO="$(cd "$AQUI/../.." && pwd)"
t0=$(date +%s); rc=0
for P in "${PACKS[@]}"; do
    SEL=()
    if [ ${#IDS[@]} -gt 0 ]; then
        mapfile -t SEL < <(cd "$REPO" && "$PY" -I -c "
import json, sys
en = {i['id'] for i in json.load(open('chaos_lab/packs/$P.json'))}
[print(a) for a in sys.argv[1:] if a in en]" "${IDS[@]}")
        [ ${#SEL[@]} -gt 0 ] || continue
    fi
    echo "== pack $P =="
    PACK=$P "$AQUI/redes_seco.sh" "${SEL[@]}" "${VERB[@]}" || rc=1
done
echo "(packs ${PACKS[*]}: $(( $(date +%s) - t0 )) s en total, $([ -w /dev/kvm ] && echo con || echo sin) KVM)"
exit $rc
