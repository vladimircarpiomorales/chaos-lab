"""Packs de escenarios definidos como datos (JSON) en lugar de código.

Cada fichero `chaos_lab/packs/<pack>.json` es una lista de objetos. El constructor genérico de este módulo
los convierte en entradas de SCENARIO_CATALOG (ver `load_pack`). Hoy solo hay un tipo de pack, «reto»: un nodo
`lpic` (imagen `lpic-debian`) donde el jugador trabaja como `alumno` en un directorio de reto, con un script de
preparación y un corrector por script (`comprueba "etiqueta" comando…`).

Segundo tipo de pack, «multinodo» (p. ej. `lpic2_ldap.json`): el objeto trae `nodos` en vez de un único nodo `lpic`.
Cada elemento de `nodos`: role, distro, preparar (script como root en ese nodo; se ejecuta en el orden de la lista),
y opcionales workdir, default_user (por defecto root), shell, runs, look, caps, setup_timeout. `enlaces` (opcional)
son las flechas del esquema {from, to, via}. `comprobar` es una lista de bloques {node, script, cwd?}: uno por nodo,
cada uno con líneas `comprueba "etiqueta" comando…` (las sondas se unen en el orden de la lista). Los nodos
comparten red y se resuelven por nombre de rol.

Redes «manuales» (pack `redes.json`, estilo containerlab): el objeto añade `redes` (lista de nombres cortos, p. ej.
["lan", "transito"]; se crean como `chaoslab-<nombre>`) y `red_modo: "manual"` (redes sin IPAM: el motor no pone IPs ni
rutas, las pone el `preparar` de cada nodo). Cada nodo declara `redes` (sus redes; la i-ésima es siempre `eth{i}`),
`ips` ({red: ip} «de diseño», para el esquema y /etc/chaos_nodes.env; nunca una avería) y opcionalmente `sysctl_rw: true`
(`--security-opt systempaths=unconfined`, para `sysctl -w net.ipv4.ip_forward=1`). En `caps` van NET_ADMIN y NET_RAW.
`tun: true` añade `--device /dev/net/tun` (para OpenVPN). `devices: ["/dev/kvm", …]` añade un `--device` por cada
dispositivo que exista en el anfitrión (el que falte se omite con aviso; /dev/kvm en Podman añade además
`--group-add keep-groups`); `memory: "768m"` cambia el límite de memoria del nodo (por defecto 384m).
`terminal: "consola"` (nodo VM, imagen `vm`) cambia el comando que abre el terminal del jugador (en vez de la shell del nodo:
aquí la consola serie de la VM). El objeto puede llevar `requiere_kvm: true`: la UI avisa si el anfitrión no tiene /dev/kvm.
Cada bloque de `comprobar` admite `timeout` (segundos, por defecto 60, máximo 900) para correctores lentos (QEMU).

Tercer tipo de escenario, «guiado» (`"tipo": "guiado"`, ejemplo en tests/fixtures/guiado_ejemplo.json): un tutorial paso a paso en vez de una avería.
Es un pack multinodo (mismos `nodos`, `redes`, `enlaces`) sin `hints` ni `comprobar` a nivel de escenario: en su lugar
lleva `pasos`, una lista de {id, titulo, nodo, enunciado, explicacion, comprobar, solucion} (y opcionales
`nodo_comprobar`, `timeout`). `comprobar` de un paso es un script con líneas `comprueba "etiqueta" comando…` que se
ejecuta como root en `nodo` (o en `nodo_comprobar`), igual que el corrector de las tareas; también puede ser una lista de
bloques {node, script, timeout?} si el paso se comprueba en varios nodos. `explicacion` (teoría) la UI la enseña plegada y
`solucion` solo tras «🏳 Me rindo» en ese paso. `validar_guiado` comprueba todo esto al cargar el pack.

Campos de cada objeto: id, reto (id original, es el nombre del directorio), title, briefing, hints (3),
solution_summary, difficulty, points, estimated_min, tipo, certs, tags, objetivos_lpi, category, blind_alert,
preparar, comprobar; opcional `i18n` ({"en": {title, briefing, hints[], solution_summary, blind_alert}}: traducción
al inglés, cada campo opcional; el español sigue siendo la fuente y el respaldo; lo normal es dejarla en
packs/en/<pack>.json como {id: {…}}, con además checks[] (etiquetas de las sondas en orden), nodes{rol: {runs, look[]}}
y links[] (via de cada enlace)); opcional `distro` (por defecto lpic-debian; el reto RPM usa lpic-fedora).
"""

from __future__ import annotations

import json
import random
import re
from pathlib import Path
from typing import Any, Callable

PACKS_DIR = Path(__file__).parent
RETOS_BASE = "/home/alumno/retos"
ROLE = "lpic"
DEFAULT_DISTRO = "lpic-debian"
DISTRO_NOMBRE = {"lpic-debian": "Debian", "lpic-fedora": "Fedora", "dnslab-deb": "Debian", "dnslab-rocky": "Rocky Linux"}


def _setup_sh(reto: str, preparar: str) -> str:
    """Envoltorio común de preparación de un reto (como root; deja el directorio del reto a nombre de alumno)."""
    d = f"{RETOS_BASE}/{reto}"
    return (
        f'set -u; export RETO={d}; rm -rf "$RETO"; mkdir -p "$RETO"; cd "$RETO"; (\n{preparar}\n); rc=$?; '
        'find "$RETO" ! -perm /6000 -exec chown -h alumno:alumno {} +; exit $rc'
    )


def _builder(item: dict[str, Any]) -> Callable[[random.Random], dict[str, Any]]:
    reto = item["reto"]
    distro = item.get("distro", DEFAULT_DISTRO)
    workdir = f"{RETOS_BASE}/{reto}"

    def build(rng: random.Random) -> dict[str, Any]:
        return {
            "vars": {},
            "nodes": [
                {
                    "role": ROLE,
                    "distro": distro,
                    "shell": "/bin/bash",
                    "default_user": "alumno",
                    "workdir": workdir,
                    "setup_timeout": 90,
                    "setup_sh": _setup_sh(reto, item["preparar"]),
                }
            ],
            # Las sondas salen de ejecutar el corrector (el motor las rellena al lanzar)
            "checks": [],
            "check_script": {
                "node": ROLE,
                "cwd": workdir,
                "script": f"set -u\nexport RETO={workdir}\n" + item["comprobar"],
            },
            "hints": list(item["hints"]),
            "topology": {
                "entry": None,
                "nodes": {ROLE: {"runs": f"{DISTRO_NOMBRE.get(distro, distro)} · tu puesto de trabajo", "look": ["el directorio del reto", "el manual del comando (man)"]}},
                "links": [],
                "checks": {},
            },
            "solution_summary": item["solution_summary"],
        }

    return build


PASO_ID_RE = re.compile(r"^[a-z0-9][a-z0-9_-]{0,40}$")
PASO_CAMPOS_TEXTO = ("id", "titulo", "nodo", "enunciado", "explicacion", "solucion")
LINEA_SONDA_RE = re.compile(r"^\s*(?:comprueba|ok|mal)\b", re.M)


def _bloques_paso(paso: dict[str, Any]) -> list[dict[str, Any]]:
    """Bloques de corrector de un paso guiado: `comprobar` como texto (un bloque en `nodo_comprobar` o en `nodo`) o como
    lista de bloques {node, script, timeout?}. Cada script lleva `set -u` delante, igual que el corrector de un reto."""
    comp = paso["comprobar"]
    if isinstance(comp, str):
        blk: dict[str, Any] = {"node": paso.get("nodo_comprobar") or paso["nodo"], "script": "set -u\n" + comp}
        if paso.get("timeout"):
            blk["timeout"] = paso["timeout"]
        return [blk]
    return [{**b, "script": "set -u\n" + b["script"]} for b in comp]


def _paso_para_motor(paso: dict[str, Any]) -> dict[str, Any]:
    out = {k: paso[k] for k in PASO_CAMPOS_TEXTO}
    blocks = _bloques_paso(paso)
    out["check_script"] = blocks[0] if len(blocks) == 1 else blocks
    return out


def validar_guiado(item: dict[str, Any]) -> None:
    """Valida un escenario `tipo: guiado` del pack (ValueError con el motivo): `pasos` no vacío, campos de texto presentes
    en cada paso, ids de paso únicos, `nodo` (y los nodos de los bloques de `comprobar`) existentes, y al menos una sonda
    (`comprueba`/`ok`/`mal`) en cada paso."""
    sid = item.get("id", "?")
    if "nodos" not in item:
        raise ValueError(f"{sid}: un escenario guiado necesita `nodos`")
    pasos = item.get("pasos")
    if not isinstance(pasos, list) or not pasos:
        raise ValueError(f"{sid}: un escenario guiado necesita una lista `pasos` no vacía")
    roles = {n["role"] for n in item["nodos"]}
    vistos: set[str] = set()
    for i, p in enumerate(pasos, start=1):
        if not isinstance(p, dict):
            raise ValueError(f"{sid}: el paso {i} no es un objeto")
        for k in PASO_CAMPOS_TEXTO:
            if not isinstance(p.get(k), str) or not p[k].strip():
                raise ValueError(f"{sid}: el paso {i} no tiene `{k}`")
        if not PASO_ID_RE.match(p["id"]):
            raise ValueError(f"{sid}: id de paso no válido: {p['id']!r}")
        if p["id"] in vistos:
            raise ValueError(f"{sid}: id de paso repetido: {p['id']}")
        vistos.add(p["id"])
        if p["nodo"] not in roles:
            raise ValueError(f"{sid}: el paso {p['id']} usa el nodo inexistente {p['nodo']!r}")
        comp = p.get("comprobar")
        if isinstance(comp, str):
            scripts, nodes = [comp], [p.get("nodo_comprobar") or p["nodo"]]
        elif isinstance(comp, list) and comp and all(isinstance(b, dict) and isinstance(b.get("script"), str) and b.get("node") for b in comp):
            scripts, nodes = [b["script"] for b in comp], [b["node"] for b in comp]
        else:
            raise ValueError(f"{sid}: el paso {p['id']} necesita `comprobar` (texto o lista de bloques {{node, script}})")
        for nd in nodes:
            if nd not in roles:
                raise ValueError(f"{sid}: el paso {p['id']} comprueba en el nodo inexistente {nd!r}")
        if not any(LINEA_SONDA_RE.search(s) for s in scripts):
            raise ValueError(f"{sid}: el paso {p['id']} no tiene ninguna sonda (`comprueba \"etiqueta\" comando`)")


def _builder_multi(item: dict[str, Any]) -> Callable[[random.Random], dict[str, Any]]:
    """Constructor de un reto con varios nodos (ver la cabecera del módulo)."""

    def build(rng: random.Random) -> dict[str, Any]:
        nodes, topo_nodes = [], {}
        for nd in item["nodos"]:
            node = {
                "role": nd["role"],
                "distro": nd["distro"],
                "shell": nd.get("shell", "/bin/bash"),
                "default_user": nd.get("default_user", "root"),
                "setup_timeout": nd.get("setup_timeout", 120),
                "setup_sh": f"set -u\n(\n{nd['preparar']}\n)",
            }
            if nd.get("workdir"):
                node["workdir"] = nd["workdir"]
            if nd.get("caps"):
                node["caps"] = list(nd["caps"])
            if nd.get("redes"):
                node["networks"] = list(nd["redes"])
            if nd.get("ips"):
                node["design_ips"] = dict(nd["ips"])
            if nd.get("sysctl_rw"):
                node["sysctl_rw"] = True
            if nd.get("tun"):
                node["tun"] = True
            if nd.get("devices"):
                node["devices"] = list(nd["devices"])
            if nd.get("memory"):
                node["memory"] = nd["memory"]
            if nd.get("terminal"):
                node["terminal"] = nd["terminal"]
            nodes.append(node)
            topo_nodes[nd["role"]] = {"runs": nd.get("runs", ""), "look": list(nd.get("look", []))}
        blocks = []
        for blk in item.get("comprobar", []):
            b = {"node": blk["node"], "script": "set -u\n" + blk["script"]}
            if blk.get("cwd"):
                b["cwd"] = blk["cwd"]
            if blk.get("marca"):
                b["marca"] = blk["marca"]
            if blk.get("timeout"):
                b["timeout"] = blk["timeout"]
            blocks.append(b)
        extra: dict[str, Any] = {}
        if item.get("redes"):
            extra["networks"] = list(item["redes"])
        if item.get("red_modo"):
            extra["network_mode"] = item["red_modo"]
        if item.get("pasos"):
            extra["pasos"] = [_paso_para_motor(p) for p in item["pasos"]]
        return {
            **extra,
            "vars": {},
            "nodes": nodes,
            "checks": [],
            "check_script": blocks,
            "hints": list(item.get("hints", [])),
            "topology": {
                "entry": None,
                "nodes": topo_nodes,
                "links": [dict(l) for l in item.get("enlaces", [])],
                "checks": {},
            },
            "solution_summary": item["solution_summary"],
        }

    return build


def load_pack(name: str) -> list[dict[str, Any]]:
    """Entradas de SCENARIO_CATALOG del pack `name` (chaos_lab/packs/<name>.json)."""
    items = json.loads((PACKS_DIR / f"{name}.json").read_text(encoding="utf-8"))
    # Traducción inglesa aparte, para no tocar el pack en español: packs/en/<name>.json = {id: {title, briefing, …}}
    en_file = PACKS_DIR / "en" / f"{name}.json"
    en_map = json.loads(en_file.read_text(encoding="utf-8")) if en_file.exists() else {}
    out = []
    for it in items:
        if it.get("tipo") == "guiado":
            validar_guiado(it)
        if not it.get("i18n") and isinstance(en_map.get(it["id"]), dict):
            it = {**it, "i18n": {"en": en_map[it["id"]]}}
        out.append(
            {
                "id": it["id"],
                "tipo": it.get("tipo", "averia"),
                "title": it["title"],
                "category": it["category"],
                "difficulty": it["difficulty"],
                "points": it["points"],
                "estimated_min": it["estimated_min"],
                "tags": it["tags"],
                "certs": it["certs"],
                "objetivos_lpi": it.get("objetivos_lpi", []),
                "blind_alert": it.get("blind_alert", ""),
                "briefing": it["briefing"],
                **({"i18n": it["i18n"]} if it.get("i18n") else {}),
                **({"requiere_kvm": True} if it.get("requiere_kvm") else {}),
                **({"pasos_titulos": [p["titulo"] for p in it["pasos"]]} if it.get("tipo") == "guiado" else {}),
                "builder": _builder_multi(it) if "nodos" in it else _builder(it),
            }
        )
    return out
