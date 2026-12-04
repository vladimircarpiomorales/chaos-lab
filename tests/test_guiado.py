"""Tercer tipo de escenario, `guiado` (tutorial por pasos): carga del pack, validación del formato, comprobar un paso,
rendirse en un paso, completar el laboratorio (XP o sin XP), progreso que sobrevive a recargar, filtrado sin spoilers
(pasos bloqueados, solución solo tras rendirse), inglés, Guardia y endpoints. Sin contenedores: el motor usa un
`_run_cmd` falso que contesta a cada corrector según el fichero que comprueba."""
import copy
import json

import pytest
from fastapi.testclient import TestClient

from chaos_lab import engine as engine_mod
from chaos_lab import server
from chaos_lab.engine import ChaosEngine
from chaos_lab import packs
from chaos_lab.packs import _bloques_paso, load_pack, validar_guiado
from chaos_lab.scenarios import SCENARIO_CATALOG, SCENARIOS_BY_ID, instantiate_scenario

ORIGEN = {"Origin": "http://127.0.0.1:7820"}
SID = "guiado-ejemplo"
FIXTURES = engine_mod.Path(__file__).resolve().parent / "fixtures"
# Guiado de ejemplo propio de los tests (tests/fixtures/guiado_ejemplo.json + en/): ningún pack público depende de él
PACK = json.loads((FIXTURES / "guiado_ejemplo.json").read_text(encoding="utf-8"))[0]

# Qué fichero comprueba cada paso del pack (para que el corrector falso sepa de qué paso le hablan)
MARCA = {"direccion": "/root/mi-ipv6.txt", "vecino": "/root/vecinos.txt", "ruta": "/root/ruta.txt"}


@pytest.fixture(autouse=True, scope="module")
def _registrar_ejemplo():
    """Mete el guiado de ejemplo en el catálogo mientras dura este módulo (cargado con load_pack, como un pack más)."""
    orig = packs.PACKS_DIR
    packs.PACKS_DIR = FIXTURES
    try:
        entrada = load_pack("guiado_ejemplo")[0]
    finally:
        packs.PACKS_DIR = orig
    SCENARIO_CATALOG.append(entrada)
    SCENARIOS_BY_ID[SID] = entrada
    yield
    SCENARIO_CATALOG.remove(entrada)
    SCENARIOS_BY_ID.pop(SID)


class CorrectorFalso:
    """`_run_cmd` falso: los correctores (bash -s con el script por stdin) contestan ✔/✘ según `hechos`; el resto, 0."""

    def __init__(self):
        self.hechos: set[str] = set()
        self.llamadas: list[dict] = []

    def __call__(self, args, timeout=0, input_text=None):
        self.llamadas.append({"args": list(args), "input": input_text})
        if input_text and "comprueba()" in input_text:
            for paso, marca in MARCA.items():
                if marca in input_text:
                    return 0, "\n".join(f"{'✔' if paso in self.hechos else '✘'} sonda {i} de {paso}" for i in (1, 2, 3))
        return 0, ""


def _lanzar(monkeypatch, tmp_path, record=True, scenario_id=SID, blind=False):
    monkeypatch.setattr(engine_mod, "STATE_FILE", tmp_path / "state.json")
    fake = CorrectorFalso()
    monkeypatch.setattr(engine_mod, "_run_cmd", fake)
    eng = ChaosEngine()
    res = eng.launch(scenario_id=scenario_id, blind_mode=blind, seed=1, record=record)
    assert res["ok"], res
    return eng, fake


def _estados(eng):
    return [p["estado"] for p in eng.public_active_view()["pasos"]]


# ---------- Carga del pack ----------

def test_el_pack_carga_y_es_un_guiado():
    sc = SCENARIOS_BY_ID[SID]
    assert sc["tipo"] == "guiado" and sc["blind_alert"] == ""
    assert sc["pasos_titulos"] == [p["titulo"] for p in PACK["pasos"]]
    inst = instantiate_scenario(SID, 1)
    assert inst["tipo"] == "guiado" and inst["hints"] == [] and inst["check_script"] == []
    assert [p["id"] for p in inst["pasos"]] == ["direccion", "vecino", "ruta"]
    assert [n["role"] for n in inst["nodes"]] == ["router", "host"]
    assert {n["distro"] for n in inst["nodes"]} == {"redes"} and inst["network_mode"] == "manual"
    for n in inst["nodes"]:
        assert {"NET_ADMIN", "NET_RAW"} <= set(n["caps"]) and n["sysctl_rw"] and n["networks"] == ["enlace"]
    for p in inst["pasos"]:  # el motor recibe el corrector ya listo: un bloque en el nodo del paso, con `set -u`
        assert p["check_script"]["node"] == p["nodo"] and p["check_script"]["script"].startswith("set -u\n")


def test_imagen_propia_fuera_de_la_tabla(tmp_path, monkeypatch):
    """Una imagen que no está en IMAGE_CANDIDATES pero sí en images/<nombre>/ (la de un pack local) se resuelve sola."""
    monkeypatch.setattr(engine_mod, "BASE_DIR", tmp_path)
    (tmp_path / "images/mia").mkdir(parents=True)
    (tmp_path / "images/mia/Containerfile").write_text("FROM scratch\n")
    (tmp_path / "images/mia/VERSION").write_text("4\n")
    assert engine_mod._imagen_propia("mia") == ["localhost/chaos-mia:4"]
    assert engine_mod._imagen_propia("otra") == [] and engine_mod._imagen_propia("../mia") == []


def test_el_catalogo_solo_da_titulos_de_los_pasos(monkeypatch, tmp_path):
    monkeypatch.setattr(engine_mod, "STATE_FILE", tmp_path / "state.json")
    s = next(x for x in ChaosEngine().get_catalog_view()["scenarios"] if x["id"] == SID)
    assert s["tipo"] == "guiado" and s["pasos"] == [p["titulo"] for p in PACK["pasos"]]
    blob = json.dumps(s, ensure_ascii=False)
    for p in PACK["pasos"]:
        assert p["enunciado"] not in blob and p["explicacion"] not in blob and p["solucion"] not in blob
    assert s["i18n"]["en"]["pasos"][0] == "Your global address"
    assert "enunciado" not in json.dumps(s["i18n"])


def test_un_guiado_no_sale_en_la_guardia(monkeypatch, tmp_path):
    monkeypatch.setattr(engine_mod, "STATE_FILE", tmp_path / "state.json")
    monkeypatch.setattr(engine_mod, "_run_cmd", CorrectorFalso())
    visto = {}

    def elige(pool):
        visto["ids"] = {s["id"] for s in pool}
        raise RuntimeError("basta")

    monkeypatch.setattr(engine_mod.random, "choice", elige)
    with pytest.raises(RuntimeError):
        ChaosEngine().launch(blind_mode=True)
    assert SID not in visto["ids"] and all(SCENARIOS_BY_ID[i].get("tipo", "averia") == "averia" for i in visto["ids"])


def test_pedir_un_guiado_a_ciegas_lo_lanza_normal(monkeypatch, tmp_path):
    eng, _ = _lanzar(monkeypatch, tmp_path, blind=True)
    v = eng.public_active_view()
    assert not v["blind_mode"] and not v["blind_masked"] and v["scenario_id"] == SID


# ---------- Validación del formato ----------

def _con(fn):
    item = copy.deepcopy(PACK)
    fn(item)
    return item


MALOS = [
    ("sin pasos", lambda i: i.pop("pasos"), "pasos"),
    ("pasos vacío", lambda i: i.update(pasos=[]), "pasos"),
    ("sin nodos", lambda i: i.pop("nodos"), "nodos"),
    ("paso sin titulo", lambda i: i["pasos"][0].pop("titulo"), "titulo"),
    ("paso sin enunciado", lambda i: i["pasos"][1].update(enunciado=" "), "enunciado"),
    ("paso sin explicacion", lambda i: i["pasos"][0].pop("explicacion"), "explicacion"),
    ("paso sin solucion", lambda i: i["pasos"][2].pop("solucion"), "solucion"),
    ("id repetido", lambda i: i["pasos"][1].update(id="direccion"), "repetido"),
    ("id con mayúsculas", lambda i: i["pasos"][0].update(id="Paso 1"), "id de paso"),
    ("nodo inexistente", lambda i: i["pasos"][0].update(nodo="hostZ"), "hostZ"),
    ("nodo_comprobar inexistente", lambda i: i["pasos"][0].update(nodo_comprobar="hostZ"), "hostZ"),
    ("sin comprobar", lambda i: i["pasos"][0].pop("comprobar"), "comprobar"),
    ("comprobar sin sondas", lambda i: i["pasos"][0].update(comprobar="echo hola"), "ninguna sonda"),
    ("bloque de otro nodo inexistente", lambda i: i["pasos"][0].update(comprobar=[{"node": "x", "script": 'comprueba "a" true'}]), "x"),
]


def test_el_pack_de_verdad_valida():
    validar_guiado(PACK)


@pytest.mark.parametrize("nombre,roto,motivo", MALOS, ids=[m[0] for m in MALOS])
def test_validar_guiado_rechaza(nombre, roto, motivo):
    with pytest.raises(ValueError) as e:
        validar_guiado(_con(roto))
    assert motivo in str(e.value)


def test_load_pack_valida_al_cargar(tmp_path, monkeypatch):
    from chaos_lab import packs

    roto = _con(lambda i: i["pasos"][0].update(nodo="hostZ"))
    (tmp_path / "malo.json").write_text(json.dumps([roto]), encoding="utf-8")
    monkeypatch.setattr(packs, "PACKS_DIR", tmp_path)
    with pytest.raises(ValueError):
        load_pack("malo")


def test_comprobar_admite_texto_o_lista_de_bloques():
    uno = {"nodo": "hostA", "comprobar": 'comprueba "a" true'}
    assert _bloques_paso(uno) == [{"node": "hostA", "script": 'set -u\ncomprueba "a" true'}]
    otro = {"nodo": "hostA", "nodo_comprobar": "router", "timeout": 120, "comprobar": 'comprueba "a" true'}
    assert _bloques_paso(otro) == [{"node": "router", "script": 'set -u\ncomprueba "a" true', "timeout": 120}]
    varios = {"nodo": "hostA", "comprobar": [{"node": "hostA", "script": 'comprueba "a" true'},
                                             {"node": "router", "script": 'comprueba "b" true', "timeout": 90}]}
    assert [b["node"] for b in _bloques_paso(varios)] == ["hostA", "router"]
    assert _bloques_paso(varios)[1]["timeout"] == 90


# ---------- Vista, comprobar y desbloqueo ----------

def test_al_lanzar_el_primer_paso_esta_abierto_y_el_resto_bloqueado(monkeypatch, tmp_path):
    eng, fake = _lanzar(monkeypatch, tmp_path)
    v = eng.public_active_view()
    assert v["tipo"] == "guiado" and v["paso_actual"] == 0 and not v["completado"] and v["total_hints"] == 0
    assert _estados(eng) == ["actual", "bloqueado", "bloqueado"]
    p1, p2, p3 = v["pasos"]
    assert p1["nodo"] == "host" and p1["enunciado"] and p1["explicacion"] and "solucion" not in p1
    assert [c["passed"] for c in p1["checks"]] == [False, False, False] and p1["checks"][0]["label"] == "sonda 1 de direccion"
    for bloqueado in (p2, p3):  # el siguiente solo enseña su título (y dónde se trabaja)
        assert set(bloqueado) == {"id", "titulo", "nodo", "estado"}
    # un corrector por paso, cada uno en el nodo del paso
    checks = [c for c in fake.llamadas if c["input"] and "comprueba()" in c["input"]]
    assert [c["args"][-3] for c in checks] == ["chaoslab-host", "chaoslab-router", "chaoslab-host"]
    assert not v["can_give_up"] and v["solution_summary"] is None


def test_sin_spoilers_en_la_vista(monkeypatch, tmp_path):
    eng, _ = _lanzar(monkeypatch, tmp_path)
    blob = json.dumps(eng.public_active_view(), ensure_ascii=False)
    for p in PACK["pasos"]:
        assert p["solucion"] not in blob
    for p in PACK["pasos"][1:]:  # lo de los pasos bloqueados no sale
        assert p["enunciado"] not in blob and p["explicacion"] not in blob
    assert PACK["solution_summary"] not in blob


def test_comprobar_un_paso_no_superado_no_avanza(monkeypatch, tmp_path):
    eng, _ = _lanzar(monkeypatch, tmp_path)
    r = eng.verify_step()
    assert r["ok"] and not r["step_passed"] and r["passed_count"] == 0 and r["total_checks"] == 3 and not r["all_passed"]
    assert _estados(eng) == ["actual", "bloqueado", "bloqueado"]


def test_superar_un_paso_desbloquea_el_siguiente(monkeypatch, tmp_path):
    eng, fake = _lanzar(monkeypatch, tmp_path)
    fake.hechos.add("direccion")
    r = eng.verify_step("direccion")
    assert r["step_passed"] and r["paso"] == "direccion" and not r["all_passed"]
    assert _estados(eng) == ["ok", "actual", "bloqueado"] and r["active"]["paso_actual"] == 1
    assert r["active"]["pasos"][1]["enunciado"]  # ya visible
    fake.hechos.clear()  # aunque el estado del nodo cambie después, el paso superado sigue superado
    assert eng.verify_step()["ok"] and _estados(eng) == ["ok", "actual", "bloqueado"]


def test_no_se_puede_comprobar_un_paso_bloqueado_ni_ya_superado(monkeypatch, tmp_path):
    eng, fake = _lanzar(monkeypatch, tmp_path)
    r = eng.verify_step("ruta")
    assert not r["ok"] and r["status"] == 409 and r["error"] == engine_mod.GUIADO_MSG_BLOQUEADO
    assert not eng.verify_step("no-existe")["ok"]
    fake.hechos.add("direccion")
    eng.verify_step()
    r = eng.verify_step("direccion")
    assert not r["ok"] and r["error"] == engine_mod.GUIADO_MSG_YA_HECHO


def test_verify_en_un_guiado_comprueba_el_paso_actual(monkeypatch, tmp_path):
    eng, fake = _lanzar(monkeypatch, tmp_path)
    fake.hechos.add("direccion")
    r = eng.verify()
    assert r["ok"] and r["step_passed"] and _estados(eng) == ["ok", "actual", "bloqueado"]


def test_verify_step_en_un_laboratorio_que_no_es_guiado(monkeypatch, tmp_path):
    monkeypatch.setattr(engine_mod, "STATE_FILE", tmp_path / "state.json")
    monkeypatch.setattr(engine_mod, "_run_cmd", CorrectorFalso())
    eng = ChaosEngine()
    assert not eng.verify_step()["ok"] and not eng.give_up_step()["ok"]  # sin laboratorio
    sid = next(x["id"] for x in SCENARIO_CATALOG if x.get("tipo", "averia") == "averia")
    assert eng.launch(scenario_id=sid, seed=1, record=False)["ok"]
    assert eng.verify_step()["error"] == engine_mod.GUIADO_MSG_NO_GUIADO
    assert eng.give_up_step()["error"] == engine_mod.GUIADO_MSG_NO_GUIADO


# ---------- Rendirse por paso ----------

def test_rendirse_en_un_paso_enseña_su_solucion_y_desbloquea(monkeypatch, tmp_path):
    eng, _ = _lanzar(monkeypatch, tmp_path)
    r = eng.give_up_step()
    assert r["ok"] and r["paso"] == "direccion"
    p1 = r["active"]["pasos"][0]
    assert p1["estado"] == "rendido" and p1["solucion"] == PACK["pasos"][0]["solucion"]
    assert _estados(eng) == ["rendido", "actual", "bloqueado"]
    assert "solucion" not in r["active"]["pasos"][1] and not r["active"]["completado"] and not r["active"]["gave_up"]
    assert not eng.give_up_step("ruta")["ok"]  # solo el paso actual


def test_el_me_rindo_global_no_vale_en_un_guiado(monkeypatch, tmp_path):
    eng, _ = _lanzar(monkeypatch, tmp_path)
    r = eng.give_up()
    assert not r["ok"] and r["status"] == 409 and r["error"] == engine_mod.GUIADO_MSG_RENDIRSE_POR_PASO
    assert eng.public_active_view()["can_give_up"] is False


# ---------- Completar ----------

def _estado_guardado(tmp_path):
    return json.loads((tmp_path / "state.json").read_text(encoding="utf-8"))


def test_completar_todos_los_pasos_da_xp_y_cuenta_como_resuelto(monkeypatch, tmp_path):
    eng, fake = _lanzar(monkeypatch, tmp_path)
    for paso in ("direccion", "vecino", "ruta"):
        fake.hechos.add(paso)
        r = eng.verify_step()
        assert r["step_passed"]
    assert r["all_passed"] and _estados(eng) == ["ok", "ok", "ok"]
    v = r["active"]
    assert v["solved"] and v["completado"] and v["paso_actual"] is None and v["earned_xp"] == SCENARIOS_BY_ID[SID]["points"]
    assert v["rank"] == "S" and v["solution_summary"] == PACK["solution_summary"] and not v["gave_up"]
    st = _estado_guardado(tmp_path)
    assert SID in st["solved"] and st["total_xp"] == v["earned_xp"] and st["history"][-1]["id"] == SID and not st["history"][-1].get("gave_up")
    t_fijo = v["elapsed_s"]
    assert eng.public_active_view()["elapsed_s"] == t_fijo  # el reloj se para al completar
    assert not eng.verify_step()["ok"]  # ya no queda nada que comprobar


def test_completar_con_algun_paso_rendido_no_da_xp(monkeypatch, tmp_path):
    eng, fake = _lanzar(monkeypatch, tmp_path)
    fake.hechos.add("direccion")
    eng.verify_step()
    assert eng.give_up_step()["ok"]  # rinde el 2
    fake.hechos.add("ruta")
    r = eng.verify_step()
    assert r["step_passed"] and r["all_passed"] and _estados(eng) == ["ok", "rendido", "ok"]
    v = r["active"]
    assert v["completado"] and v["gave_up"] and not v["solved"] and v["pasos_rendidos"] == 1
    assert v["solution_summary"] == PACK["solution_summary"] and v["earned_xp"] is None
    st = _estado_guardado(tmp_path)
    assert st["solved"] == {} and st["total_xp"] == 0
    assert len(st["history"]) == 1 and st["history"][0]["gave_up"] is True and st["history"][0]["xp"] == 0


def test_rendirse_en_todos_los_pasos(monkeypatch, tmp_path):
    eng, _ = _lanzar(monkeypatch, tmp_path)
    for _ in range(3):
        assert eng.give_up_step()["ok"]
    v = eng.public_active_view()
    assert _estados(eng) == ["rendido"] * 3 and v["completado"] and v["gave_up"] and v["pasos_rendidos"] == 3
    assert len(_estado_guardado(tmp_path)["history"]) == 1  # una sola entrada, no una por paso


def test_sin_registro_no_toca_el_progreso(monkeypatch, tmp_path):
    eng, fake = _lanzar(monkeypatch, tmp_path, record=False)
    for paso in MARCA:
        fake.hechos.add(paso)
        eng.verify_step()
    assert eng.public_active_view()["solved"] and not (tmp_path / "state.json").exists()


# ---------- Persistencia, inglés y endpoints ----------

def test_el_progreso_de_los_pasos_sobrevive_a_recargar(monkeypatch, tmp_path):
    """Recargar la página = volver a pedir /api/catalog: el `active` sale del estado del laboratorio en curso."""
    eng, fake = _lanzar(monkeypatch, tmp_path)
    monkeypatch.setattr(server, "engine", eng)
    cli = TestClient(server.app, base_url="http://127.0.0.1:7820")
    fake.hechos.add("direccion")
    assert cli.post("/api/lab/step/verify", headers=ORIGEN).json()["step_passed"]
    assert cli.post("/api/lab/step/giveup", json={"step": "vecino"}, headers=ORIGEN).status_code == 200
    antes = [(p["id"], p["estado"]) for p in cli.get("/api/catalog").json()["active"]["pasos"]]
    despues = [(p["id"], p["estado"]) for p in cli.get("/api/health").json()["active"]["pasos"]]
    assert antes == despues == [("direccion", "ok"), ("vecino", "rendido"), ("ruta", "actual")]


def test_ingles_filtrado_igual_que_el_espanol(monkeypatch, tmp_path):
    eng, fake = _lanzar(monkeypatch, tmp_path)
    en = eng.public_active_view()["i18n"]["en"]
    assert en["title"].startswith("Guided example") and len(en["pasos"]) == 3
    assert en["pasos"][0]["enunciado"] and en["pasos"][0]["explicacion"] and len(en["pasos"][0]["checks"]) == 3
    assert en["pasos"][0]["checks"][0] == ""  # las etiquetas de prueba del corrector falso no están traducidas
    assert set(en["pasos"][1]) == {"titulo"} and set(en["pasos"][2]) == {"titulo"}  # bloqueados: solo el título
    blob = json.dumps(en, ensure_ascii=False)
    assert "solution_summary" not in en and "The default route" in blob
    fake.hechos.add("direccion")
    eng.verify_step()
    en = eng.public_active_view()["i18n"]["en"]
    assert en["pasos"][1]["enunciado"] and set(en["pasos"][2]) == {"titulo"}


def test_las_etiquetas_en_ingles_salen_del_mapa_checks(monkeypatch, tmp_path):
    eng, _ = _lanzar(monkeypatch, tmp_path)
    inst = eng.active["instance"]
    etiq = eng.active["pasos"][0]["checks"][0]["label"]
    inst["i18n"]["en"]["checks"] = {etiq: "EN label"}
    assert eng.public_active_view()["i18n"]["en"]["pasos"][0]["checks"] == ["EN label", "", ""]


def test_endpoints(monkeypatch, tmp_path):
    eng, fake = _lanzar(monkeypatch, tmp_path)
    monkeypatch.setattr(server, "engine", eng)
    cli = TestClient(server.app, base_url="http://127.0.0.1:7820")
    assert cli.post("/api/lab/step/verify", headers={"Origin": "http://evil.example"}).status_code == 403
    r = cli.post("/api/lab/step/verify", headers=ORIGEN)  # sin cuerpo = el paso actual
    assert r.status_code == 200 and r.json()["step_passed"] is False
    r = cli.post("/api/lab/step/verify", json={"step": "ruta"}, headers=ORIGEN)
    assert r.status_code == 409 and r.json() == {"ok": False, "error": engine_mod.GUIADO_MSG_BLOQUEADO}
    r = cli.post("/api/lab/step/giveup", json={"step": "direccion"}, headers=ORIGEN)
    assert r.status_code == 200 and r.json()["active"]["pasos"][0]["solucion"] == PACK["pasos"][0]["solucion"]
    assert cli.post("/api/lab/step/giveup", json={"step": "direccion"}, headers=ORIGEN).status_code == 409  # ya rendido
    assert cli.post("/api/lab/giveup", headers=ORIGEN).status_code == 409
    fake.hechos.update({"vecino"})
    assert cli.post("/api/lab/verify", headers=ORIGEN).json()["step_passed"]  # «Verificar» clásico = paso actual
    eng.stop_active()
    assert cli.post("/api/lab/step/verify", headers=ORIGEN).status_code == 400  # sin laboratorio


def test_postmortem_de_un_guiado_no_revienta_ni_filtra_soluciones(monkeypatch, tmp_path):
    eng, _ = _lanzar(monkeypatch, tmp_path)
    monkeypatch.setattr(server, "engine", eng)
    cli = TestClient(server.app, base_url="http://127.0.0.1:7820")
    for lang in ("es", "en"):
        r = cli.get(f"/api/lab/postmortem?lang={lang}", headers=ORIGEN)
        assert r.status_code == 200 and PACK["solution_summary"] not in r.text and PACK["pasos"][0]["solucion"] not in r.text


def test_el_resto_del_catalogo_no_cambia():
    tipos = {s.get("tipo", "averia") for s in SCENARIO_CATALOG}
    assert tipos == {"averia", "tarea", "guiado"}
    # Los packs públicos no traen guiados: solo el de ejemplo de los tests y los de packs *_local.json (no publicados)
    locales = {it["id"] for f in packs.PACKS_DIR.glob("*_local.json") for it in json.loads(f.read_text(encoding="utf-8"))}
    assert {s["id"] for s in SCENARIO_CATALOG if s.get("tipo") == "guiado"} - locales == {SID}
