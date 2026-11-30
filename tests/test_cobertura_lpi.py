"""Mapa de cobertura LPI: datos oficiales de objetivos y su cruce con el catálogo."""

import json
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from chaos_lab import server
from chaos_lab.scenarios import SCENARIO_CATALOG

DATOS = json.loads((Path(server.__file__).parent / "objetivos_lpi.json").read_text(encoding="utf-8"))
OBJ = {o["id"]: o for e in DATOS["examenes"] for t in e["temas"] for o in t["objetivos"]}


def test_83_objetivos_sin_duplicados():
    todos = [o["id"] for e in DATOS["examenes"] for t in e["temas"] for o in t["objetivos"]]
    assert len(todos) == 83 and len(set(todos)) == 83


@pytest.mark.parametrize("examen", [e["id"] for e in DATOS["examenes"]])
def test_cada_examen_suma_60(examen):
    e = next(x for x in DATOS["examenes"] if x["id"] == examen)
    assert sum(o["peso"] for t in e["temas"] for o in t["objetivos"]) == 60


def test_textos_completos_y_objetivo_dentro_de_su_tema():
    for e in DATOS["examenes"]:
        for t in e["temas"]:
            assert t["en"].strip() and t["es"].strip()
            for o in t["objetivos"]:
                assert o["id"].startswith(t["id"] + ".")
                assert o["peso"] > 0 and o["en"].strip() and o["es"].strip()


def test_objetivos_de_los_escenarios_existen():
    # Los retos de Linux Essentials (010-160) usan objetivos de una sola cifra («2.1»): no son LPIC y quedan fuera del mapa.
    malos = [
        (s["id"], o)
        for s in SCENARIO_CATALOG
        for o in s.get("objetivos_lpi", [])
        if o not in OBJ and "Linux Essentials" not in s.get("certs", [])
    ]
    assert not malos, malos


def test_endpoint():
    c = TestClient(server.app, base_url="http://127.0.0.1:7820")
    r = c.get("/api/lpi-objectives")
    assert r.status_code == 200 and r.json() == DATOS
    assert c.get("/api/lpi-objectives", headers={"Origin": "http://evil.example"}).status_code == 403


def test_objetivos_sin_repetir_y_certs_coherentes():
    # Sin objetivos repetidos; un objetivo LPIC (NNN.N) siempre existe, aunque el escenario sea de Linux Essentials;
    # y certs coherente (GUIA_AGENTES.md): solo 1xx → LPIC-1; algún 2xx → LPIC-2.
    malos = []
    for s in SCENARIO_CATALOG:
        objs = s.get("objetivos_lpi", [])
        certs = s.get("certs", [])
        if len(objs) != len(set(objs)):
            malos.append((s["id"], "repetidos"))
        lpic = [o for o in objs if len(o.split(".")[0]) == 3]
        malos += [(s["id"], o) for o in lpic if o not in OBJ]
        if lpic and all(o.startswith("1") for o in lpic) and "LPIC-1" not in certs:
            malos.append((s["id"], "falta LPIC-1"))
        if any(o.startswith("2") for o in lpic) and "LPIC-2" not in certs:
            malos.append((s["id"], "falta LPIC-2"))
    assert not malos, malos
