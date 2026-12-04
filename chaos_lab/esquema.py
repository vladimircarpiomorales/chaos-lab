"""Esquema de red del laboratorio activo en SVG, dibujado con el motor diagramas_red (MIT).

Solo estructura, nunca pistas: roles, redes (la i-ésima red de un nodo es su `eth{i}`) y las IPs
«de diseño» del pack (`ips`, que por contrato nunca son la avería) o, si el nodo no las declara,
las que el motor le dio al arrancar. Nada de `runs`/`look` (en Modo Guardia están ocultos).

Una red con 2 nodos es un enlace directo; con 3 o más, un segmento (switch) con el nombre de la red.
Sin `networks` declaradas (escenarios clásicos) todos los nodos comparten una sola red.
Sin título dentro del SVG: lo pone la ventana de la UI (en un esquema estrecho se cortaría).
"""
from __future__ import annotations

import re
from typing import Any

from .diagramas_red import dibujo
from .diagramas_red.disposicion import disponer
from .diagramas_red.modelo import desde_dict

_ROUTERS = re.compile(r"^(r\d*|gw|router|borde|pe|cpe|isp.*|fw|bb\d*|rt.*|relay.*)$")
_PCS = re.compile(r"^(pc.*|h\d+|portatil|cliente.*|cli\d*|host.*|puesto.*|admin|alumno|client.*)$")
_SWITCHES = re.compile(r"^(sw.*|switch.*)$")

TEMAS_UI = {"light": "claro", "dark": "oscuro"}
RED_CLASICA = "net"  # nombre corto de chaoslab-net (escenarios sin `networks`)


def tipo_de(rol: str, n_redes: int = 1) -> str:
    if rol == "fw":
        return "firewall"
    if _ROUTERS.match(rol) or n_redes >= 2:
        return "router"
    if _SWITCHES.match(rol):
        return "switch"
    if _PCS.match(rol):
        return "pc"
    return "servidor"


def a_dict(inst: dict[str, Any], runtime_ips: dict[str, dict[str, str]] | None = None,
           titulo: str = "") -> dict[str, Any] | None:
    """Escenario (instancia) → dict del modelo de diagramas_red. None si tiene menos de 2 nodos."""
    nodos_inst = inst.get("nodes") or []
    if len(nodos_inst) < 2:
        return None
    runtime_ips = runtime_ips or {}
    declaradas = list(inst.get("networks") or [])
    nodos: list[dict[str, Any]] = []
    miembros: dict[str, list[tuple[str, str]]] = {}
    for n in nodos_inst:
        rol = n["role"]
        redes = list(n.get("networks") or (declaradas[:1] if declaradas else [RED_CLASICA]))
        ips = n.get("design_ips") or runtime_ips.get(rol) or {}
        lineas = []
        for i, red in enumerate(redes):
            if ips.get(red):
                lineas.append(f"eth{i} {ips[red]}" if len(redes) > 1 else str(ips[red]))
        nodos.append({"id": rol, "nombre": rol, "tipo": tipo_de(rol, len(redes)),
                      "ip": "\n".join(lineas) or None})
        for i, red in enumerate(redes):
            miembros.setdefault(red, []).append((rol, f"eth{i}"))
    ids = {n["id"] for n in nodos}
    enlaces = []
    for red, lista in miembros.items():
        if len(lista) == 2:
            (a, pa), (b, pb) = lista
            enlaces.append({"de": f"{a}:{pa}", "a": f"{b}:{pb}"})
        elif len(lista) > 2:
            sid = red
            while sid in ids:
                sid = f"red-{sid}"
            nodos.append({"id": sid, "nombre": red, "tipo": "switch"})
            ids.add(sid)
            for rol, p in lista:
                enlaces.append({"de": f"{rol}:{p}", "a": sid})
    # Con un anillo (p. ej. triángulo OSPF) el polígono de la malla se lee mejor; sin ciclos
    # (árbol o cadena) la jerárquica no se estira en horizontal. Grafo conexo: ciclo ⇔ E ≥ V.
    disposicion = "malla" if len(enlaces) >= len(nodos) else "jerarquica"
    return {"titulo": titulo, "disposicion": disposicion, "nodos": nodos, "enlaces": enlaces}


def _camino(enlaces: list[dict[str, Any]], a: str, b: str) -> list[int]:
    """Índices de los enlaces del camino más corto entre a y b (BFS; atraviesa switches y routers)."""
    ady: dict[str, list[tuple[str, int]]] = {}
    for i, e in enumerate(enlaces):
        x, y = e["de"].split(":")[0], e["a"].split(":")[0]
        ady.setdefault(x, []).append((y, i))
        ady.setdefault(y, []).append((x, i))
    previo: dict[str, tuple[str, int] | None] = {a: None}
    cola = [a]
    while cola:
        x = cola.pop(0)
        if x == b:
            break
        for y, i in ady.get(x, []):
            if y not in previo:
                previo[y] = (x, i)
                cola.append(y)
    if b not in previo or a == b:
        return []
    out, x = [], b
    while previo[x] is not None:
        x, i = previo[x]
        out.append(i)
    return out


def estados_de(inst: dict[str, Any], d: dict[str, Any], estado: dict[str, str]) -> dict[str, dict]:
    """Marcas del corrector de la UI ({"node:<rol>"|"link:<n>": "ok"|"bad"}) → estados para el dibujo.
    `link:<n>` es el enlace lógico n del esquema (de → a): se pinta todo su camino físico. «bad» gana."""
    nodos: dict[str, str] = {}
    enlaces: dict[int, str] = {}
    ids = {n["id"] for n in d["nodos"]}
    roles = {n["role"] for n in inst.get("nodes") or []}  # los switches de red no son nodos del escenario
    links = ((inst.get("topology") or {}).get("links")) or []

    def poner(dic, k, v):
        if dic.get(k) != "bad":
            dic[k] = v

    for target, v in estado.items():
        if v not in ("ok", "bad"):
            continue
        tipo, _, resto = target.partition(":")
        if tipo == "node" and resto in roles:
            poner(nodos, resto, v)
        elif tipo == "link" and resto.isascii() and resto.isdigit() and int(resto) < len(links):
            l = links[int(resto)]
            if l.get("from") in ids and l.get("to") in ids:
                for i in _camino(d["enlaces"], l["from"], l["to"]):
                    poner(enlaces, i, v)
    return {"nodos": nodos, "enlaces": enlaces}


def svg_de(inst: dict[str, Any], runtime_ips: dict[str, dict[str, str]] | None = None,
           tema: str = "dark", titulo: str = "", estado: dict[str, str] | None = None) -> str | None:
    d = a_dict(inst, runtime_ips, titulo)
    if d is None:
        return None
    dg = desde_dict(d)
    est = estados_de(inst, d, estado) if estado else None
    return dibujo.svg(dg, disponer(dg), TEMAS_UI.get(tema, "oscuro"), estados=est)
