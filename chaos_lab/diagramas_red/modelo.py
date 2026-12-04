"""Modelo de un diagrama: lee y valida el YAML propio de diagramas-red.

Formato (claves en español):

    titulo: Texto
    disposicion: malla | jerarquica | manual      # por defecto: jerarquica
    grupos:
      - {id: lan1, nombre: "LAN · 3fff:530:1:1::/64", dentro: otro_grupo}
    nodos:
      - {id: r1, nombre: r1, tipo: router, grupo: area0, ip: "3fff:530::1",
         nota: "router-id 0.0.0.1", pos: [0, 0], nivel: 1}
    enlaces:
      - {de: "r1:eth1", a: "r2:eth0", vel: 10G}

`pos` (columna, fila) solo cuenta en `manual`; `nivel` fuerza la fila en `jerarquica`.
"""
from __future__ import annotations

from dataclasses import dataclass, field


TIPOS = ("router", "switch", "l3switch", "servidor", "pc", "firewall", "internet", "nube", "vpn", "ap")
DISPOSICIONES = ("malla", "jerarquica", "manual")


class ErrorModelo(ValueError):
    pass


@dataclass
class Grupo:
    id: str
    nombre: str
    dentro: str | None = None


@dataclass
class Nodo:
    id: str
    nombre: str
    tipo: str = "servidor"
    grupo: str | None = None
    ip: str | None = None
    nota: str | None = None
    pos: tuple[float, float] | None = None
    nivel: int | None = None


@dataclass
class Enlace:
    de: str
    a: str
    puerto_de: str | None = None
    puerto_a: str | None = None
    vel: str | None = None
    texto: str | None = None


@dataclass
class Diagrama:
    titulo: str = ""
    disposicion: str = "jerarquica"
    grupos: list[Grupo] = field(default_factory=list)
    nodos: list[Nodo] = field(default_factory=list)
    enlaces: list[Enlace] = field(default_factory=list)

    def nodo(self, id_: str) -> Nodo:
        for n in self.nodos:
            if n.id == id_:
                return n
        raise KeyError(id_)

    def grupo(self, id_: str) -> Grupo:
        for g in self.grupos:
            if g.id == id_:
                return g
        raise KeyError(id_)

    def vecinos(self, id_: str) -> list[str]:
        out = []
        for e in self.enlaces:
            if e.de == id_:
                out.append(e.a)
            elif e.a == id_:
                out.append(e.de)
        return out

    def cadena_grupos(self, gid: str | None) -> list[str]:
        """Grupos de dentro a fuera: [gid, padre, abuelo...]."""
        out = []
        while gid:
            out.append(gid)
            gid = self.grupo(gid).dentro
        return out


def _extremo(texto: str) -> tuple[str, str | None]:
    texto = str(texto)
    if ":" in texto:
        nodo, puerto = texto.split(":", 1)
        return nodo.strip(), (puerto.strip() or None)
    return texto.strip(), None


def desde_dict(d: dict) -> Diagrama:
    if not isinstance(d, dict):
        raise ErrorModelo("el YAML debe ser un mapa con titulo, nodos y enlaces")
    dg = Diagrama(titulo=str(d.get("titulo", "")), disposicion=str(d.get("disposicion", "jerarquica")))
    if dg.disposicion not in DISPOSICIONES:
        raise ErrorModelo(f"disposicion desconocida: {dg.disposicion} (vale: {', '.join(DISPOSICIONES)})")
    for g in d.get("grupos") or []:
        dg.grupos.append(Grupo(id=str(g["id"]), nombre=str(g.get("nombre", g["id"])), dentro=g.get("dentro")))
    ids_g = {g.id for g in dg.grupos}
    for g in dg.grupos:
        if g.dentro and g.dentro not in ids_g:
            raise ErrorModelo(f"grupo {g.id}: 'dentro' apunta a un grupo que no existe: {g.dentro}")
    for n in d.get("nodos") or []:
        tipo = str(n.get("tipo", "servidor"))
        if tipo not in TIPOS:
            raise ErrorModelo(f"nodo {n.get('id')}: tipo desconocido {tipo} (vale: {', '.join(TIPOS)})")
        pos = n.get("pos")
        dg.nodos.append(Nodo(
            id=str(n["id"]), nombre=str(n.get("nombre", n["id"])), tipo=tipo,
            grupo=n.get("grupo"), ip=(str(n["ip"]) if n.get("ip") is not None else None),
            nota=(str(n["nota"]) if n.get("nota") is not None else None),
            pos=(float(pos[0]), float(pos[1])) if pos else None,
            nivel=(int(n["nivel"]) if n.get("nivel") is not None else None),
        ))
    ids_n = [n.id for n in dg.nodos]
    if len(ids_n) != len(set(ids_n)):
        raise ErrorModelo("hay ids de nodo repetidos")
    for n in dg.nodos:
        if n.grupo and n.grupo not in ids_g:
            raise ErrorModelo(f"nodo {n.id}: grupo que no existe: {n.grupo}")
    for e in d.get("enlaces") or []:
        a, pa = _extremo(e["de"])
        b, pb = _extremo(e["a"])
        for x in (a, b):
            if x not in ids_n:
                raise ErrorModelo(f"enlace {e['de']} → {e['a']}: nodo que no existe: {x}")
        dg.enlaces.append(Enlace(de=a, a=b, puerto_de=pa, puerto_a=pb,
                                 vel=(str(e["vel"]) if e.get("vel") else None), texto=e.get("texto")))
    if dg.disposicion == "manual":
        sin = [n.id for n in dg.nodos if n.pos is None]
        if sin:
            raise ErrorModelo(f"disposicion manual: faltan 'pos' en {', '.join(sin)}")
    return dg


def leer(ruta: str) -> Diagrama:
    import yaml  # solo para leer YAML desde fichero; Chaos Lab no lo necesita

    with open(ruta, encoding="utf-8") as f:
        return desde_dict(yaml.safe_load(f))
