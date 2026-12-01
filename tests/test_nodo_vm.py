"""Nodo VM (pack lpic1_vm, imagen `vm`): campos `terminal` y `requiere_kvm`, vista del catálogo y de la sesión activa."""
import os
import random

from chaos_lab import engine
from chaos_lab.packs import _builder_multi
from chaos_lab.scenarios import SCENARIO_CATALOG, instantiate_scenario

VM_IDS = [s["id"] for s in SCENARIO_CATALOG if s.get("requiere_kvm")]


def test_hay_al_menos_un_escenario_vm():
    assert "lpic1-vm-objetivo-roto" in VM_IDS


def test_el_pack_pasa_terminal_y_requiere_kvm():
    item = {
        "hints": ["a", "b", "c"], "solution_summary": "x",
        "nodos": [{"role": "n", "distro": "vm", "preparar": "true", "terminal": "consola"}],
        "comprobar": [{"node": "n", "script": "ok x"}],
    }
    assert _builder_multi(item)(random.Random(1))["nodes"][0]["terminal"] == "consola"
    for sid in VM_IDS:
        inst = instantiate_scenario(sid, 1)
        assert inst["requiere_kvm"] is True
        n = inst["nodes"][0]
        assert n["terminal"] == "consola" and n["distro"] == "vm" and "/dev/kvm" in n["devices"]
        assert n["memory"] and n["setup_timeout"] >= 300  # TCG (sin KVM) tarda


def test_la_imagen_vm_esta_registrada():
    assert engine.IMAGE_CANDIDATES["vm"] == ["localhost/chaos-vm:2"]


def test_catalogo_avisa_de_kvm(monkeypatch):
    real = os.access
    monkeypatch.setattr(os, "access", lambda p, m: False if p == "/dev/kvm" else real(p, m))
    view = engine.ChaosEngine().get_catalog_view()
    vm = [s for s in view["scenarios"] if s["id"] in VM_IDS]
    assert vm and all(s["requiere_kvm"] and s["kvm_disponible"] is False for s in vm)
    otros = [s for s in view["scenarios"] if s["id"] not in VM_IDS]
    assert all(s["requiere_kvm"] is False for s in otros)


def test_la_terminal_del_nodo_vm_lanza_su_comando():
    from chaos_lab.pty_bridge import build_exec_cmd

    cmd = build_exec_cmd({"container": "c", "default_user": "root", "terminal": "consola"}, "", ["consola"])
    assert cmd[-1] == "consola" and cmd[:3] == [engine.RUNTIME, "exec", "-it"]
