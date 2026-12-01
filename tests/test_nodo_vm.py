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
    assert engine.IMAGE_CANDIDATES["vm"] == ["localhost/chaos-vm:3"]


def test_consola_sin_credenciales_y_filtra_consultas():
    import pathlib, re, subprocess

    consola = pathlib.Path(__file__).resolve().parents[1] / "images" / "vm" / "consola"
    src = consola.read_text(encoding="utf-8")
    assert "root/root" not in src and "alumno/alumno" not in src

    m = re.search(r"perl -0777 -pe '([^']+)'", src)
    assert m, "consola debe filtrar consultas del terminal al reproducir el registro"
    muestra = (
        b"[\x1b[0;32m  OK  \x1b[0m] Started \x1b[0;1;39mserial-getty@ttyS0\x1b[0m.\r\n"
        b"\x1b[!p\x1b]104\x07\x1b[?7h\x1b[6n\x1b[32766;32766H\x1b[6n"
        b"\x1b[c\x1b[>0c\x1b[>q\x1b[?2004$p\x1b[18t\x1b[?u\x1b]10;?\x07\x1b]11;?\x1b\\\x1bP$qm\x1b\\\x1bZ"
        b"\r\nDebian GNU/Linux 13 debian-lab ttyS0\r\ndebian-lab login: "
    )
    out = subprocess.check_output(["perl", "-0777", "-pe", m.group(1)], input=muestra)
    # Colores y texto intactos
    assert b"\x1b[0;32m  OK  \x1b[0m" in out
    assert b"\x1b[0;1;39mserial-getty@ttyS0\x1b[0m" in out
    assert b"debian-lab login: " in out
    # Todas las consultas del terminal y el salto 32766;32766H eliminados
    for q in (b"\x1b[6n", b"\x1b[32766;32766H", b"\x1b[c", b"\x1b[>0c", b"\x1b[>q",
              b"\x1b[?2004$p", b"\x1b[18t", b"\x1b[?u", b"\x1b]10;?", b"\x1b]11;?", b"\x1bP$qm", b"\x1bZ"):
        assert q not in out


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
