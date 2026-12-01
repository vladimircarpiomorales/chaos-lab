"""Campo `devices` de un nodo (--device en Podman y Docker), `memory` y `timeout` de los bloques del corrector."""
import os

from chaos_lab import engine
from chaos_lab.engine import _build_run_cmd, _check_timeout, _device_args


def _pares(cmd, flag):
    return [cmd[i + 1] for i, c in enumerate(cmd) if c == flag]


def _existen(monkeypatch, *rutas, escribibles=None):
    monkeypatch.setattr(os.path, "exists", lambda p: p in rutas)
    ok = rutas if escribibles is None else escribibles
    monkeypatch.setattr(os, "access", lambda p, m: p in ok)


def test_sin_devices_no_hay_device_ni_keep_groups():
    cmd = _build_run_cmd({"role": "a"}, "c", "img", [])
    assert "--device" not in cmd and "--group-add" not in cmd


def test_devices_existentes_se_pasan(monkeypatch):
    _existen(monkeypatch, "/dev/kvm", "/dev/net/tun")
    monkeypatch.setattr(engine, "RUNTIME", "docker")
    cmd = _build_run_cmd({"role": "a", "devices": ["/dev/kvm", "/dev/net/tun"]}, "c", "img", [])
    assert _pares(cmd, "--device") == ["/dev/kvm", "/dev/net/tun"]
    assert "--group-add" not in cmd  # Docker no lleva keep-groups


def test_kvm_en_podman_anade_keep_groups(monkeypatch):
    _existen(monkeypatch, "/dev/kvm")
    monkeypatch.setattr(engine, "RUNTIME", "podman")
    cmd = _build_run_cmd({"role": "a", "devices": ["/dev/kvm"]}, "c", "img", [])
    assert _pares(cmd, "--group-add") == ["keep-groups"]


def test_dispositivo_ausente_se_omite_con_aviso(monkeypatch, caplog):
    _existen(monkeypatch, "/dev/net/tun")
    monkeypatch.setattr(engine, "RUNTIME", "podman")
    with caplog.at_level("WARNING"):
        cmd = _build_run_cmd({"role": "a", "devices": ["/dev/kvm", "/dev/net/tun"]}, "c", "img", [])
    assert _pares(cmd, "--device") == ["/dev/net/tun"]
    assert "--group-add" not in cmd  # sin /dev/kvm no hace falta keep-groups
    assert "/dev/kvm" in caplog.text


def test_devices_no_duplica_tun(monkeypatch):
    _existen(monkeypatch, "/dev/net/tun")
    cmd = _build_run_cmd({"role": "a", "tun": True, "devices": ["/dev/net/tun"]}, "c", "img", [])
    assert _pares(cmd, "--device") == ["/dev/net/tun"]
    assert _device_args(["/dev/net/tun", "/dev/net/tun"], "docker") == ["--device", "/dev/net/tun"]


def test_memoria_por_nodo():
    assert _pares(_build_run_cmd({"role": "a"}, "c", "img", []), "--memory") == ["384m"]
    assert _pares(_build_run_cmd({"role": "a", "memory": "768m"}, "c", "img", []), "--memory") == ["768m"]


def test_timeout_del_corrector():
    assert _check_timeout({}) == engine.CHECK_SCRIPT_TIMEOUT == 60
    assert _check_timeout({"timeout": 400}) == 400
    assert _check_timeout({"timeout": 10**6}) == engine.CHECK_SCRIPT_TIMEOUT_MAX
    for malo in (0, -5, "90", None, True, 1.5):
        assert _check_timeout({"timeout": malo}) == 60


def test_pack_pasa_devices_memory_y_timeout():
    from chaos_lab.packs import _builder_multi

    item = {
        "hints": ["a", "b", "c"], "solution_summary": "x",
        "nodos": [{"role": "n", "distro": "arranque", "preparar": "true", "devices": ["/dev/kvm"], "memory": "768m"}],
        "comprobar": [{"node": "n", "script": "ok x", "timeout": 120}],
    }
    import random

    b = _builder_multi(item)(random.Random(1))
    assert b["nodes"][0]["devices"] == ["/dev/kvm"] and b["nodes"][0]["memory"] == "768m"
    assert b["check_script"][0]["timeout"] == 120


def test_dispositivo_sin_permiso_de_escritura_se_omite(monkeypatch, caplog):
    _existen(monkeypatch, "/dev/kvm", "/dev/net/tun", escribibles=("/dev/net/tun",))
    monkeypatch.setattr(engine, "RUNTIME", "podman")
    with caplog.at_level("WARNING"):
        cmd = _build_run_cmd({"role": "a", "devices": ["/dev/kvm", "/dev/net/tun"]}, "c", "img", [])
    assert _pares(cmd, "--device") == ["/dev/net/tun"] and "--group-add" not in cmd
    assert "sin permiso" in caplog.text
