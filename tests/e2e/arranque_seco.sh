#!/usr/bin/env bash
# Prueba en seco del pack «arranque» (chaos_lab/packs/arranque.json, LPIC-2 202.3), SIN el servidor de Chaos Lab.
# Reutiliza redes_seco.sh (mismos comandos que el motor: run con caps y --device, setup_sh, check_script con su
# `timeout`), con contenedores propios arranqueseco-* (nunca chaoslab-*): por cada escenario el corrector debe
# dar ✘ sin hacer nada y todo ✔ tras la solución (tests/e2e/soluciones/<id>.sh). Borra lo que crea al terminar.
# Uso: tests/e2e/arranque_seco.sh [id …] [-v]        (sin ids: todos los del pack)
# Con /dev/kvm el PC virtual va rápido; sin él, QEMU usa TCG (más lento, pero los tiempos del pack lo toleran).
AQUI="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
export PACK=arranque PFX=arranqueseco-
t0=$(date +%s)
"$AQUI/redes_seco.sh" "$@"; rc=$?
echo "(${PACK}: $(( $(date +%s) - t0 )) s en total, $([ -w /dev/kvm ] && echo con || echo sin) KVM)"
exit $rc
