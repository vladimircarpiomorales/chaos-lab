"""Esquema de red en SVG (chaos_lab/esquema.py + /api/lab/diagram.svg): todos los escenarios multinodo
se dibujan, el SVG es válido, salen todos los roles y nunca pistas (runs, look, solución)."""
import random
import xml.etree.ElementTree as ET

import pytest
from fastapi.testclient import TestClient

from chaos_lab import server
from chaos_lab.esquema import a_dict, svg_de, tipo_de
from chaos_lab.scenarios import SCENARIO_CATALOG

MULTI = []
for _sc in SCENARIO_CATALOG:
    _inst = _sc["builder"](random.Random(7))
    if len(_inst.get("nodes") or []) >= 2:
        MULTI.append((_sc["id"], _inst))


def test_hay_escenarios_multinodo():
    assert len(MULTI) >= 60


@pytest.mark.parametrize("sid,inst", MULTI, ids=[m[0] for m in MULTI])
def test_svg_valido_con_roles_y_sin_pistas(sid, inst):
    svg = svg_de(inst, tema="dark")
    root = ET.fromstring(svg)
    assert root.tag.endswith("svg")
    texto = " ".join(t for t in root.itertext())
    for n in inst["nodes"]:
        assert n["role"] in texto
    nodos_topo = ((inst.get("topology") or {}).get("nodes") or {})
    for info in nodos_topo.values():
        if info.get("runs") and len(info["runs"]) > 12:
            assert info["runs"] not in texto
        for x in info.get("look") or []:
            if len(x) > 12:
                assert x not in svg
    if inst.get("solution_summary") and len(inst["solution_summary"]) > 12:
        assert inst["solution_summary"] not in svg


def test_un_nodo_no_tiene_esquema():
    assert svg_de({"nodes": [{"role": "srv"}]}) is None


def test_redes_puertos_ips_y_disposicion():
    inst = {
        "networks": ["lan", "wan", "dmz"],
        "nodes": [
            {"role": "r1", "networks": ["lan", "wan"], "design_ips": {"lan": "10.0.0.1", "wan": "192.0.2.1"}},
            {"role": "pc", "networks": ["lan"], "design_ips": {"lan": "10.0.0.10"}},
            {"role": "web", "networks": ["wan"]},
        ],
    }
    d = a_dict(inst, runtime_ips={"web": {"wan": "192.0.2.80"}})
    nodos = {n["id"]: n for n in d["nodos"]}
    assert nodos["r1"]["tipo"] == "router"
    assert nodos["r1"]["ip"] == "eth0 10.0.0.1\neth1 192.0.2.1"
    assert nodos["pc"]["ip"] == "10.0.0.10"
    assert nodos["web"]["ip"] == "192.0.2.80"  # sin IPs de diseño: las del arranque
    assert {"de": "r1:eth0", "a": "pc:eth0"} in d["enlaces"]
    assert {"de": "r1:eth1", "a": "web:eth0"} in d["enlaces"]
    assert d["disposicion"] == "jerarquica"  # cadena sin ciclo


def test_segmento_y_anillo():
    # 3 routers en triángulo (malla) y una LAN con 3 nodos (switch con el nombre de la red)
    inst = {
        "networks": ["a", "b", "c", "lan"],
        "nodes": [
            {"role": "r1", "networks": ["a", "c", "lan"]},
            {"role": "r2", "networks": ["a", "b"]},
            {"role": "r3", "networks": ["b", "c"]},
            {"role": "h1", "networks": ["lan"]},
            {"role": "h2", "networks": ["lan"]},
        ],
    }
    d = a_dict(inst)
    assert any(n["id"] == "lan" and n["tipo"] == "switch" for n in d["nodos"])
    assert d["disposicion"] == "malla"


def test_tipos():
    assert tipo_de("fw") == "firewall"
    assert tipo_de("isp-a") == "router"
    assert tipo_de("bastion", 2) == "router"
    assert tipo_de("cli") == "pc"
    assert tipo_de("ns1") == "servidor"


class _Eng:
    def __init__(self, active):
        self.active = active


def test_endpoint(monkeypatch):
    sid, inst = next(m for m in MULTI if m[0] == "red-ospf-frr")
    nodes_runtime = [{"role": n["role"], "ip": "10.99.0.1", "ips": {}} for n in inst["nodes"]]
    monkeypatch.setattr(server, "engine", _Eng({"id": sid, "instance": inst, "nodes_runtime": nodes_runtime}))
    c = TestClient(server.app, base_url="http://127.0.0.1:7820")
    r = c.get("/api/lab/diagram.svg?theme=light")
    assert r.status_code == 200
    assert r.headers["content-type"].startswith("image/svg+xml")
    assert "#ffffff" in r.text  # tema claro
    assert "r1" in r.text


def test_endpoint_sin_lab_o_un_nodo(monkeypatch):
    c = TestClient(server.app, base_url="http://127.0.0.1:7820")
    monkeypatch.setattr(server, "engine", _Eng(None))
    assert c.get("/api/lab/diagram.svg").status_code == 400
    monkeypatch.setattr(server, "engine", _Eng({"instance": {"nodes": [{"role": "srv"}]},
                                                "nodes_runtime": [{"role": "srv", "ip": "1.1.1.1"}]}))
    assert c.get("/api/lab/diagram.svg").status_code == 404
