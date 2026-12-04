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
    for h in inst.get("hints") or []:
        if len(h) > 12:
            assert h not in svg
    for c in inst.get("checks") or []:
        if len(c.get("label", "")) > 12:
            assert c["label"] not in svg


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


# ---- Fase 2: colores del corrector (node:<rol> / link:<n>) ----

_LAN = {
    "networks": ["lan", "wan"],
    "topology": {"links": [{"from": "pc", "to": "web"}, {"from": "pc", "to": "r1"}]},
    "nodes": [
        {"role": "r1", "networks": ["lan", "wan"]},
        {"role": "pc", "networks": ["lan"]},
        {"role": "pc2", "networks": ["lan"]},
        {"role": "web", "networks": ["wan"]},
    ],
}


def test_estado_nodo_y_camino_de_enlace():
    from chaos_lab.esquema import estados_de
    d = a_dict(_LAN)
    est = estados_de(_LAN, d, {"node:web": "bad", "link:0": "ok"})
    assert est["nodos"] == {"web": "bad"}
    # pc → web pasa por el switch «lan» y por r1: pc–lan, r1–lan y r1–web
    tramos = {(d["enlaces"][i]["de"].split(":")[0], d["enlaces"][i]["a"].split(":")[0]) for i in est["enlaces"]}
    assert tramos == {("pc", "lan"), ("r1", "lan"), ("r1", "web")}
    assert all(v == "ok" for v in est["enlaces"].values())


def test_estado_bad_gana_y_basura_ignorada():
    from chaos_lab.esquema import estados_de
    d = a_dict(_LAN)
    est = estados_de(_LAN, d, {"link:0": "ok", "link:1": "bad", "link:9": "bad", "node:nadie": "ok",
                               "node:pc": "rojo", "entry": "ok"})
    pc_lan = next(i for i, e in enumerate(d["enlaces"]) if e["de"].startswith("pc:"))
    assert est["enlaces"][pc_lan] == "bad"  # compartido por link:0 (ok) y link:1 (bad)
    assert est["nodos"] == {}


def test_svg_con_colores():
    svg = svg_de(_LAN, tema="dark", estado={"node:web": "bad", "link:1": "ok"})
    ET.fromstring(svg)
    assert 'data-estado="bad"' in svg and "#ef4444" in svg
    assert 'data-estado="ok"' in svg and "#22c55e" in svg
    assert "data-estado" not in svg_de(_LAN, tema="dark")


def test_endpoint_con_estado(monkeypatch):
    nr = [{"role": n["role"], "ip": "10.0.0.1", "ips": {}} for n in _LAN["nodes"]]
    monkeypatch.setattr(server, "engine", _Eng({"instance": _LAN, "nodes_runtime": nr}))
    c = TestClient(server.app, base_url="http://127.0.0.1:7820")
    r = c.get("/api/lab/diagram.svg", params={"theme": "light", "estado": "node:web=bad,link:1=ok,x=<script>"})
    assert r.status_code == 200
    assert "#dc2626" in r.text and "#16a34a" in r.text
    assert "<script>" not in r.text


# ---- Vista previa del catálogo (sin desplegar) ----

def test_catalogo_diagrama():
    c = TestClient(server.app, base_url="http://127.0.0.1:7820")
    r = c.get("/api/catalog/red-ospf-frr/diagram.svg?theme=dark")
    assert r.status_code == 200 and r.headers["content-type"].startswith("image/svg+xml")
    ET.fromstring(r.text)
    assert "r1" in r.text and "data-estado" not in r.text
    assert c.get("/api/catalog/no-existe/diagram.svg").status_code == 404
    uno = next(sc["id"] for sc in SCENARIO_CATALOG if len(sc["builder"](random.Random(1)).get("nodes") or []) < 2)
    assert c.get(f"/api/catalog/{uno}/diagram.svg").status_code == 404


# ---- Revisión de Neon (05-dic) ----

def test_endpoint_clasico_muestra_ips_de_chaoslab_net(monkeypatch):
    # Sin `networks`: el motor devuelve ips = {"net": ...} (nombre corto de chaoslab-net)
    inst = {"nodes": [{"role": "web"}, {"role": "db"}]}
    nr = [{"role": "web", "ip": "10.89.0.2", "ips": {"net": "10.89.0.2"}},
          {"role": "db", "ip": "10.89.0.3", "ips": {}}]
    monkeypatch.setattr(server, "engine", _Eng({"instance": inst, "nodes_runtime": nr}))
    r = TestClient(server.app, base_url="http://127.0.0.1:7820").get("/api/lab/diagram.svg")
    assert r.status_code == 200
    assert "10.89.0.2" in r.text and "10.89.0.3" in r.text


def test_red_de_un_nodo_y_colision_de_nombres():
    inst = {"networks": ["lan", "solo"], "nodes": [
        {"role": "lan", "networks": ["lan"]}, {"role": "red-lan", "networks": ["lan"]},
        {"role": "pc", "networks": ["lan", "solo"]}]}
    d = a_dict(inst)
    ids = [n["id"] for n in d["nodos"]]
    assert len(ids) == len(set(ids))
    assert "red-red-lan" in ids
    ET.fromstring(svg_de(inst))  # la red «solo» (1 nodo) no rompe nada


def test_estado_raro_no_rompe(monkeypatch):
    from chaos_lab.esquema import estados_de
    d = a_dict(_LAN)
    est = estados_de(_LAN, d, {"link:²": "ok", "link:-1": "bad", "node:lan": "bad"})
    assert est == {"nodos": {}, "enlaces": {}}  # «lan» es un switch de red, no un nodo
    nr = [{"role": n["role"], "ip": "10.0.0.1", "ips": {}} for n in _LAN["nodes"]]
    monkeypatch.setattr(server, "engine", _Eng({"instance": _LAN, "nodes_runtime": nr}))
    c = TestClient(server.app, base_url="http://127.0.0.1:7820")
    r = c.get("/api/lab/diagram.svg", params={"estado": "link:²=ok,node:web=bad,node:web=ok"})
    assert r.status_code == 200
    assert 'data-id="web" data-tipo="servidor" data-estado="bad"' in r.text  # repetida: gana bad


def test_cabeceras_svg_y_tema_claro_catalogo():
    c = TestClient(server.app, base_url="http://127.0.0.1:7820")
    r = c.get("/api/catalog/red-ospf-frr/diagram.svg?theme=light")
    assert "#ffffff" in r.text
    assert "default-src 'none'" in r.headers["content-security-policy"]
    assert r.headers["x-content-type-options"] == "nosniff"
    assert "content-security-policy" not in c.get("/").headers  # la página principal no
