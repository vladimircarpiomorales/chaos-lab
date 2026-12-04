"""
Servidor FastAPI + WebSocket para Chaos Lab.
"""

from __future__ import annotations

import json
import os
from functools import lru_cache
from pathlib import Path
from typing import Any
from urllib.parse import urlsplit

from fastapi import FastAPI, HTTPException, Request, WebSocket
from fastapi.responses import FileResponse, JSONResponse, PlainTextResponse, Response
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel

from .engine import ChaosEngine
from .esquema import RED_CLASICA, svg_de as esquema_svg
from .scenarios import SCENARIOS_BY_ID, instantiate_scenario

# El SVG abierto como documento («Abrir en otra pestaña») no puede ejecutar nada
_SVG_HEADERS = {"Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'",
                "X-Content-Type-Options": "nosniff"}
from .mentor import ask_socratic_mentor, build_postmortem_markdown, detect_ollama
from .pty_bridge import stream_container_pty

BASE_DIR = Path(__file__).resolve().parent.parent
STATIC_DIR = BASE_DIR / "static"

app = FastAPI(title="Chaos Lab — Linux & Network Incident Simulator", version="1.0.0")
engine = ChaosEngine()

# ---------- Protección del servidor local ----------
# Escuchar en 127.0.0.1 no basta: cualquier web abierta en el navegador puede intentar hablar con
# http://127.0.0.1:7820 (CSRF) o abrir ws://127.0.0.1:7820/ws/terminal/... (CSWSH) y conseguir una
# shell root en el contenedor; y un dominio con DNS rebinding puede hacerse pasar por «mismo origen».
# Defensas: 1) la cabecera Host tiene que ser un nombre permitido (frena el DNS rebinding);
#           2) si el navegador manda Origin, tiene que ser esta misma página (frena CSRF y CSWSH).
# Las herramientas locales (curl, arrancar.sh) no mandan Origin y siguen funcionando.
_LOCAL_HOSTS = {"127.0.0.1", "localhost", "::1"}


def _allowed_hosts() -> set[str]:
    hosts = set(_LOCAL_HOSTS)
    bind = os.environ.get("CHAOS_HOST", "").strip()
    extra = os.environ.get("CHAOS_ALLOWED_HOSTS", "")  # p. ej. «miportatil.tailnet.ts.net,100.64.0.5»
    for item in [bind, *extra.split(",")]:
        item = item.strip()
        if not item or item in ("0.0.0.0", "::", "[::]"):
            continue
        name = _hostname(item) or item.strip("[]").lower()  # «::1» suelto no es host:puerto → tal cual
        if name:
            hosts.add(name)  # se guarda sin puerto: «100.64.0.5:7820» vale como «100.64.0.5»
    return hosts


def _hostname(netloc: str) -> str:
    """Nombre sin puerto de un «host[:puerto]» (también IPv6 entre corchetes). Cualquier otra cosa
    (usuario@, ruta, ?consulta, #fragmento, puerto no numérico) devuelve "" y se rechaza."""
    try:
        u = urlsplit(f"//{netloc}")
        if u.username or u.password or u.path or u.query or u.fragment:
            return ""
        _ = u.port  # ValueError si el puerto no es un número válido
        return (u.hostname or "").lower()
    except ValueError:
        return ""


_SAFE_FETCH_SITES = (None, "same-origin", "none")  # «none» = el usuario escribió la URL o usó un marcador


def request_is_allowed(
    host_header: str | None, origin: str | None, fetch_site: str | None = None, safe_method: bool = False
) -> bool:
    host_header = (host_header or "").strip().lower()
    if not host_header or _hostname(host_header) not in _allowed_hosts():
        return False
    if not safe_method and fetch_site not in _SAFE_FETCH_SITES:
        return False  # POST o WebSocket lanzado desde otra web aunque el navegador no mande Origin
    if origin is None:
        return True  # cliente local que no es un navegador (curl, scripts)
    try:
        o = urlsplit(origin.strip())
    except ValueError:
        return False
    return o.scheme in ("http", "https") and o.netloc.lower() == host_header


@app.middleware("http")
async def local_guard(request: Request, call_next):
    safe = request.method in ("GET", "HEAD", "OPTIONS")
    if not request_is_allowed(
        request.headers.get("host"), request.headers.get("origin"), request.headers.get("sec-fetch-site"), safe
    ):
        return PlainTextResponse("Origen no permitido", status_code=403)
    return await call_next(request)


app.mount("/static", StaticFiles(directory=str(STATIC_DIR)), name="static")


class LaunchRequest(BaseModel):
    scenario_id: str | None = None
    blind_mode: bool = False
    difficulty: str | None = None
    seed: int | None = None
    record: bool = True  # False = lanzamiento de prueba: no suma XP ni historial


class StepRequest(BaseModel):
    step: str | None = None  # id del paso; sin él, el paso actual


class MentorRequest(BaseModel):
    question: str = ""
    lang: str = "es"


def _lang(v: str | None) -> str:
    return "en" if (v or "").lower().startswith("en") else "es"


@app.get("/")
async def index() -> FileResponse:
    # Sin caché: si no, el navegador puede quedarse con un index.html viejo que pide un app.js?v= antiguo
    return FileResponse(STATIC_DIR / "index.html", headers={"Cache-Control": "no-cache"})


@app.get("/api/health")
async def api_health() -> dict[str, Any]:
    return {
        "ok": True,
        "runtime": engine.runtime_health(),
        "ollama": detect_ollama(),
        "panel_url": os.environ.get("CHAOS_PANEL_URL") or None,  # botón «← Panel» opcional
        "active": engine.public_active_view(),
    }


@app.get("/api/catalog")
async def api_catalog() -> dict[str, Any]:
    return engine.get_catalog_view()


_LPI_FILE = Path(__file__).resolve().parent / "objetivos_lpi.json"


@app.get("/api/lpi-objectives")
async def api_lpi_objectives() -> dict[str, Any]:
    """Objetivos LPI oficiales con su peso, agrupados por examen y tema (el cruce con el catálogo y el
    progreso lo hace el navegador a partir de /api/catalog)."""
    return json.loads(_LPI_FILE.read_text(encoding="utf-8"))


@app.post("/api/lab/launch")
async def api_launch(req: LaunchRequest) -> JSONResponse:
    res = engine.launch(
        scenario_id=req.scenario_id,
        blind_mode=req.blind_mode,
        difficulty_filter=req.difficulty,
        seed=req.seed,
        record=req.record,
    )
    if not res.get("ok"):
        return JSONResponse(res, status_code=400)
    return JSONResponse(res)


@app.post("/api/lab/stop")
async def api_stop() -> dict[str, Any]:
    return engine.stop_active()


@app.post("/api/lab/verify")
async def api_verify() -> JSONResponse:
    res = engine.verify()
    if not res.get("ok"):
        return JSONResponse(res, status_code=400)
    return JSONResponse(res)


@app.post("/api/lab/hint")
async def api_hint() -> JSONResponse:
    res = engine.unlock_hint()
    if not res.get("ok"):
        return JSONResponse(res, status_code=400)
    return JSONResponse(res)


@app.post("/api/lab/reveal")
async def api_reveal() -> JSONResponse:
    res = engine.reveal_blind_identity()
    if not res.get("ok"):
        return JSONResponse(res, status_code=400)
    return JSONResponse(res)


@app.post("/api/lab/giveup")
async def api_giveup() -> JSONResponse:
    res = engine.give_up()
    if not res.get("ok"):
        return JSONResponse({"ok": False, "error": res["error"]}, status_code=res.get("status", 400))
    return JSONResponse(res)


@app.post("/api/lab/step/verify")
async def api_step_verify(req: StepRequest | None = None) -> JSONResponse:
    """Laboratorio guiado: comprueba un paso (por defecto el actual)."""
    res = engine.verify_step(req.step if req else None)
    if not res.get("ok"):
        return JSONResponse({"ok": False, "error": res["error"]}, status_code=res.get("status", 400))
    return JSONResponse(res)


@app.post("/api/lab/step/giveup")
async def api_step_giveup(req: StepRequest | None = None) -> JSONResponse:
    """Laboratorio guiado: «Me rindo» en un paso (por defecto el actual); enseña su solución."""
    res = engine.give_up_step(req.step if req else None)
    if not res.get("ok"):
        return JSONResponse({"ok": False, "error": res["error"]}, status_code=res.get("status", 400))
    return JSONResponse(res)


@app.post("/api/lab/mentor")
async def api_mentor(req: MentorRequest) -> JSONResponse:
    if not engine.active:
        return JSONResponse({"ok": False, "error": "No hay un laboratorio activo."}, status_code=400)
    return JSONResponse(ask_socratic_mentor(engine.active, req.question, _lang(req.lang)))


@app.get("/api/lab/diagram.svg")
async def api_diagram(theme: str = "dark", estado: str = "") -> Response:
    """Esquema de red del lab activo (SVG). Solo estructura: roles, redes, puertos e IPs; sin pistas.

    `estado` (opcional, lo calcula la UI tras «Verificar»): «node:r1=ok,link:0=bad» colorea esas piezas."""
    act = engine.active
    if not act:
        raise HTTPException(status_code=400, detail="No hay un laboratorio activo.")
    inst = act["instance"]
    declaradas = list(inst.get("networks") or [])
    red_def = declaradas[0] if declaradas else RED_CLASICA
    redes_de = {n["role"]: list(n.get("networks") or [red_def]) for n in inst.get("nodes") or []}
    runtime_ips: dict[str, dict[str, str]] = {}
    for nr in act.get("nodes_runtime") or []:
        ips = dict(nr.get("ips") or {})
        if not ips and nr.get("ip"):
            ips = {redes_de.get(nr["role"], [red_def])[0]: nr["ip"]}
        runtime_ips[nr["role"]] = ips
    marcas: dict[str, str] = {}
    for item in estado.split(",")[:200]:
        k, _, v = item.strip().rpartition("=")
        if k and v in ("ok", "bad") and marcas.get(k) != "bad":
            marcas[k] = v
    svg = esquema_svg(inst, runtime_ips, "light" if theme == "light" else "dark", estado=marcas or None)
    if svg is None:
        raise HTTPException(status_code=404, detail="Este laboratorio tiene un solo nodo: no hay esquema de red.")
    return Response(svg, media_type="image/svg+xml", headers={"Cache-Control": "no-store", **_SVG_HEADERS})


@lru_cache(maxsize=256)
def _catalog_svg(sid: str, theme: str) -> str | None:
    # Misma muestra que la vista previa del catálogo (semilla 42): sin desplegar, solo estructura
    return esquema_svg(instantiate_scenario(sid, seed=42), None, theme)


@app.get("/api/catalog/{sid}/diagram.svg")
async def api_catalog_diagram(sid: str, theme: str = "dark") -> Response:
    """Esquema de red de un escenario del catálogo sin desplegarlo (vista previa)."""
    if sid not in SCENARIOS_BY_ID:
        raise HTTPException(status_code=404, detail="Escenario desconocido.")
    svg = _catalog_svg(sid, "light" if theme == "light" else "dark")
    if svg is None:
        raise HTTPException(status_code=404, detail="Este laboratorio tiene un solo nodo: no hay esquema de red.")
    return Response(svg, media_type="image/svg+xml", headers={"Cache-Control": "no-cache", **_SVG_HEADERS})


@app.get("/api/lab/postmortem")
async def api_postmortem(lang: str = "es") -> JSONResponse:
    if not engine.active:
        raise HTTPException(status_code=400, detail="No hay un laboratorio activo.")
    md = build_postmortem_markdown(engine.active, _lang(lang))
    return JSONResponse(
        {
            "ok": True,
            "filename": f"postmortem-{engine.active['id']}-{engine.active['instance']['seed']}.md",
            "markdown": md,
        }
    )


BASE_EXPORT_DIR = Path(__file__).resolve().parent.parent / "exports"


@app.post("/api/lab/export-vault")
async def api_export_vault(lang: str = "es") -> JSONResponse:
    if not engine.active:
        return JSONResponse({"ok": False, "error": "No hay un laboratorio activo."}, status_code=400)
    import datetime as _dt
    import re as _re

    md = build_postmortem_markdown(engine.active, _lang(lang))
    # Carpeta de exportación: CHAOS_EXPORT_DIR (p. ej. una carpeta de tu bóveda de Obsidian) o ./exports
    dest_dir = Path(os.path.expanduser(os.environ.get("CHAOS_EXPORT_DIR", str(BASE_EXPORT_DIR))))
    dest_dir.mkdir(parents=True, exist_ok=True)
    hoy = _dt.date.today().isoformat()
    slug = _re.sub(r"[^A-Za-z0-9\-_]+", "-", engine.active["id"]).strip("-")
    fname = f"{hoy}-chaoslab-{slug}-{engine.active['instance']['seed']}.md"
    fpath = dest_dir / fname
    front = (
        f"---\n"
        f"date: {hoy}\n"
        f"category: ChaosLab\n"
        f"scenario: {engine.active['id']}\n"
        f"tags: [chaos-lab, postmortem, sre]\n"
        f"---\n\n"
    )
    fpath.write_text(front + md, encoding="utf-8")
    return JSONResponse({"ok": True, "filename": fname, "path": str(fpath)})


@app.get("/api/progress/export")
async def api_progress_export() -> JSONResponse:
    import datetime as _dt

    name = f"chaos-lab-progreso-{_dt.date.today().isoformat()}.json"
    return JSONResponse(
        engine.export_progress(), headers={"Content-Disposition": f'attachment; filename="{name}"'}
    )


MAX_PROGRESS_BYTES = 1_000_000


@app.post("/api/progress/import")
async def api_progress_import(request: Request) -> JSONResponse:
    import json as _json

    too_big = JSONResponse({"ok": False, "error": "El fichero es demasiado grande."}, status_code=413)
    try:
        if int(request.headers.get("content-length", "0")) > MAX_PROGRESS_BYTES:
            return too_big
    except ValueError:
        return too_big
    body = b""
    async for chunk in request.stream():  # sin Content-Length (chunked): se corta al pasar del límite
        body += chunk
        if len(body) > MAX_PROGRESS_BYTES:
            return too_big
    try:
        data = _json.loads(body)
        summary = engine.import_progress(data)
    except (ValueError, UnicodeDecodeError) as e:
        # Mensajes fijos: nunca se reenvía el texto de la excepción al navegador.
        texto = str(e)
        if texto.startswith("El fichero no es un progreso"):
            msg = "El fichero no es un progreso de Chaos Lab."
        elif texto.startswith("Progreso"):
            msg = "Progreso no válido: estructura o valores incorrectos."
        else:
            msg = "El fichero no es un JSON válido."
        return JSONResponse({"ok": False, "error": msg}, status_code=400)
    return JSONResponse({"ok": True, **summary})


@app.websocket("/ws/terminal/{role}")
async def ws_terminal(websocket: WebSocket, role: str) -> None:
    # El middleware http no pasa por los WebSocket: misma comprobación aquí, antes de aceptar.
    if not request_is_allowed(
        websocket.headers.get("host"), websocket.headers.get("origin"), websocket.headers.get("sec-fetch-site")
    ):
        await websocket.close(code=1008)  # policy violation
        return
    node = engine.get_node_runtime(role)
    if not node:
        await websocket.accept()
        msg = "No active container for this node" if _lang(websocket.query_params.get("lang")) == "en" else "No hay contenedor activo para este nodo"
        await websocket.send_text(json.dumps({"type": "output", "data": f"\r\n[{msg}]\r\n"}))
        await websocket.close()
        return
    await stream_container_pty(
        websocket=websocket,
        node_info=node,
        on_command_line=engine.record_command_line,
        lang=_lang(websocket.query_params.get("lang")),
    )


def main() -> None:
    import uvicorn

    host = os.environ.get("CHAOS_HOST", "127.0.0.1")
    port = int(os.environ.get("CHAOS_PORT", "7820"))
    uvicorn.run("chaos_lab.server:app", host=host, port=port, reload=False, log_level="info")


if __name__ == "__main__":
    main()
