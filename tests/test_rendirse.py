"""Botón «Me rindo / Ver solución»: cuándo se activa, efectos (0 XP, no resuelto), historial y sin spoilers."""
import json
import time

from fastapi.testclient import TestClient

from chaos_lab import engine as engine_mod
from chaos_lab import server
from chaos_lab.engine import ChaosEngine, sanitize_progress

ORIGEN = {"Origin": "http://127.0.0.1:7820"}
SOL = "SOLUCION-ES-SECRETA"
SOL_EN = "SOLUTION-EN-SECRET"


class FakeRun:
    def __init__(self, salida="✔ A"):
        self.salida = salida

    def __call__(self, args, timeout=0, input_text=None):
        return 0, self.salida


def _motor(monkeypatch, tmp_path, blind=False, solved=False, hints=3, est=5, record=True, salida="✔ A"):
    monkeypatch.setattr(engine_mod, "STATE_FILE", tmp_path / "state.json")
    monkeypatch.setattr(engine_mod, "_run_cmd", FakeRun(salida))
    eng = ChaosEngine()
    inst = {
        "id": "x-lab", "title": "Lab X", "category": "c", "difficulty": "Básico", "points": 100,
        "estimated_min": est, "tags": [], "blind_alert": "alerta", "briefing": "brief", "seed": 1,
        "hints": [f"pista {i}" for i in range(hints)], "solution_summary": SOL,
        "check_script": {"node": "srv", "script": "comprueba a true"},
        "i18n": {"en": {"solution_summary": SOL_EN}},
    }
    nodes = [{"role": "srv", "container": "chaoslab-srv", "distro": "debian", "image": "i", "shell": "/bin/sh",
              "default_user": "root", "ip": "1.1.1.1", "ips": {}}]
    inst["checks"] = [{"id": "c1", "label": "A", "node": "srv"}]
    eng.active = {
        "id": "x-lab", "session_id": "s", "instance": inst, "nodes_runtime": nodes, "blind_mode": blind,
        "record": record, "started_at": time.time(), "solved": solved, "solved_elapsed_s": 0, "hints_used": 0,
        "last_check_map": {"c1": False}, "transcript": [], "timeline": [],
    }
    return eng


def _estado(tmp_path):
    return json.loads((tmp_path / "state.json").read_text())


def test_rechazado_antes_de_tiempo_y_sin_spoiler(monkeypatch, tmp_path):
    eng = _motor(monkeypatch, tmp_path)
    v = eng.public_active_view()
    assert not v["can_give_up"] and v["give_up_at_s"] > 0 and v["give_up_min"] == 10
    r = eng.give_up()
    assert not r["ok"] and r["status"] == 409 and not eng.active.get("gave_up")
    assert SOL not in json.dumps(v, ensure_ascii=False) and SOL_EN not in json.dumps(v, ensure_ascii=False)
    assert v["solution_summary"] is None and "solution_summary" not in v["i18n"].get("en", {})


def test_aceptado_con_todas_las_pistas(monkeypatch, tmp_path):
    eng = _motor(monkeypatch, tmp_path)
    for _ in range(2):
        eng.unlock_hint()
    assert not eng.give_up()["ok"]
    eng.unlock_hint()
    assert eng.public_active_view()["can_give_up"]
    r = eng.give_up()
    assert r["ok"] and r["active"]["solution_summary"] == SOL
    assert r["active"]["i18n"]["en"]["solution_summary"] == SOL_EN and r["active"]["gave_up"]


def test_aceptado_pasado_el_doble_de_minutos(monkeypatch, tmp_path):
    eng = _motor(monkeypatch, tmp_path, est=5)
    eng.active["started_at"] = time.time() - 9 * 60
    assert not eng.give_up()["ok"]
    eng.active["started_at"] = time.time() - 10 * 60 - 1
    v = eng.public_active_view()
    assert v["can_give_up"] and v["give_up_at_s"] == 0
    assert eng.give_up()["ok"]


def test_sin_estimated_min_usa_30(monkeypatch, tmp_path):
    eng = _motor(monkeypatch, tmp_path)
    eng.active["instance"].pop("estimated_min")
    assert eng.public_active_view()["give_up_min"] == 60


def test_cero_xp_no_resuelto_e_idempotente(monkeypatch, tmp_path):
    eng = _motor(monkeypatch, tmp_path)
    eng.active["hints_used"] = 3
    eng.give_up()
    eng.give_up()
    st = _estado(tmp_path)
    assert st["solved"] == {} and st["total_xp"] == 0
    assert len(st["history"]) == 1
    h = st["history"][0]
    assert h["gave_up"] is True and h["xp"] == 0 and h["id"] == "x-lab"
    assert not eng.active["solved"]


def test_no_pisa_un_resuelto_anterior(monkeypatch, tmp_path):
    previo = {"x-lab": {"best_time_s": 90, "best_rank": "S", "count": 2, "last_solved": "2026-11-01T10:00:00"}}
    (tmp_path / "state.json").write_text(json.dumps({"solved": previo, "history": [], "total_xp": 200}))
    eng = _motor(monkeypatch, tmp_path)
    eng.active["hints_used"] = 3
    eng.give_up()
    eng.verify()
    st = _estado(tmp_path)
    assert st["solved"] == previo and st["total_xp"] == 200


def test_verify_tras_rendirse_sin_xp_ni_segunda_entrada(monkeypatch, tmp_path):
    eng = _motor(monkeypatch, tmp_path)
    eng.active["hints_used"] = 3
    eng.give_up()
    r = eng.verify()
    assert r["all_passed"] and not r["active"]["solved"] and r["active"]["passed_after_giveup"]
    assert r["active"]["rank"] is None and r["active"]["earned_xp"] is None
    st = _estado(tmp_path)
    assert st["solved"] == {} and st["total_xp"] == 0 and len(st["history"]) == 1


def test_a_ciegas_se_revela(monkeypatch, tmp_path):
    eng = _motor(monkeypatch, tmp_path, blind=True)
    antes = eng.public_active_view()
    assert antes["blind_masked"] and antes["real_scenario_id"] is None
    eng.active["hints_used"] = 3
    r = eng.give_up()["active"]
    assert not r["blind_masked"] and r["real_scenario_id"] == "x-lab" and r["title"] == "Lab X"


def test_sin_registro_no_toca_el_historial(monkeypatch, tmp_path):
    eng = _motor(monkeypatch, tmp_path, record=False)
    eng.active["hints_used"] = 3
    assert eng.give_up()["ok"] and not (tmp_path / "state.json").exists()


def test_resuelto_no_se_puede_rendir(monkeypatch, tmp_path):
    eng = _motor(monkeypatch, tmp_path, solved=True)
    r = eng.give_up()
    assert not r["ok"] and r["status"] == 409


def test_sin_lab_activo(monkeypatch, tmp_path):
    monkeypatch.setattr(engine_mod, "STATE_FILE", tmp_path / "state.json")
    assert not ChaosEngine().give_up()["ok"]


# ---------- Progreso e historial ----------

def test_historial_viejo_sin_gave_up_carga_bien():
    viejo = {"solved": {}, "history": [{"id": "x-lab", "title": "t", "rank": "A", "xp": 50}], "total_xp": 50}
    assert sanitize_progress(viejo)["history"][0]["gave_up"] is False


def test_importar_progreso_con_gave_up(monkeypatch, tmp_path):
    monkeypatch.setattr(engine_mod, "STATE_FILE", tmp_path / "state.json")
    cli = TestClient(server.app, base_url="http://127.0.0.1:7820")
    datos = {"solved": {}, "total_xp": 0, "history": [
        {"id": "x-lab", "title": "t", "rank": "C", "xp": 0, "gave_up": True},
        {"id": "x-lab", "title": "t", "rank": "C", "xp": 0, "gave_up": "si"},  # no booleano: se ignora
    ]}
    r = cli.post("/api/progress/import", content=json.dumps(datos), headers=ORIGEN)
    assert r.status_code == 200
    h = cli.get("/api/progress/export").json()["history"]
    assert [x["gave_up"] for x in h] == [True, False]


# ---------- Endpoint ----------

def test_endpoint(monkeypatch, tmp_path):
    eng = _motor(monkeypatch, tmp_path)
    monkeypatch.setattr(server, "engine", eng)
    cli = TestClient(server.app, base_url="http://127.0.0.1:7820")
    r = cli.post("/api/lab/giveup", headers=ORIGEN)
    assert r.status_code == 409 and r.json() == {"ok": False, "error": engine_mod.GIVEUP_MSG_PRONTO}
    assert SOL not in r.text
    assert cli.post("/api/lab/giveup", headers={"Origin": "http://evil.example"}).status_code == 403
    eng.active["hints_used"] = 3
    r = cli.post("/api/lab/giveup", headers=ORIGEN)
    assert r.status_code == 200 and r.json()["active"]["solution_summary"] == SOL
    assert cli.post("/api/lab/giveup", headers=ORIGEN).status_code == 200  # idempotente


# ---------- Revisión de Argon ----------

def test_a_ciegas_revela_briefing_sondas_e_historial(monkeypatch, tmp_path):
    eng = _motor(monkeypatch, tmp_path, blind=True)
    eng.active["hints_used"] = 3
    r = eng.give_up()["active"]
    assert r["description"] == "brief" and r["checks"][0]["label"] == "A"
    assert _estado(tmp_path)["history"][0]["blind_mode"] is False


def test_can_give_up_falso_tras_rendirse(monkeypatch, tmp_path):
    eng = _motor(monkeypatch, tmp_path)
    eng.active["hints_used"] = 3
    assert eng.public_active_view()["can_give_up"]
    assert not eng.give_up()["active"]["can_give_up"]


def test_passed_after_giveup_sigue_al_ultimo_verificar(monkeypatch, tmp_path):
    eng = _motor(monkeypatch, tmp_path)
    eng.active["hints_used"] = 3
    eng.give_up()
    assert eng.verify()["active"]["passed_after_giveup"]
    monkeypatch.setattr(engine_mod, "_run_cmd", FakeRun("✘ A"))
    assert not eng.verify()["active"]["passed_after_giveup"]


def test_postmortem_sin_solucion_aunque_se_rinda(monkeypatch, tmp_path):
    eng = _motor(monkeypatch, tmp_path)
    monkeypatch.setattr(server, "engine", eng)
    cli = TestClient(server.app, base_url="http://127.0.0.1:7820")
    for paso in ("antes", "rendido"):
        if paso == "rendido":
            eng.active["hints_used"] = 3
            assert eng.give_up()["ok"]
        for lang in ("es", "en"):
            r = cli.get(f"/api/lab/postmortem?lang={lang}", headers=ORIGEN)
            assert r.status_code == 200 and SOL not in r.text and SOL_EN not in r.text
