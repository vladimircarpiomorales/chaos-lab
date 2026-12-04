"""Colocación de nodos, cajas de grupo y trazado de enlaces.

Tres modos:
- malla:      los nodos con 2+ enlaces forman un polígono (triángulo, cuadrado, anillo…);
              los de un solo enlace cuelgan hacia fuera de su vecino.
- jerarquica: filas por distancia a la raíz (internet/nube o `nivel: 0`); cada grupo
              ocupa su propia columna en todas las filas, así las cajas no se pisan.
- manual:     `pos: [columna, fila]` en el YAML.
"""
from __future__ import annotations

import math
from collections import defaultdict
from dataclasses import dataclass, field

from .medidas import CABECERA_GRUPO, PAD_GRUPO, TAM_GRUPO, ancho_texto, tam_puerto, tam_tarjeta
from .modelo import Diagrama

HUECO_H = 46          # entre tarjetas de una misma fila
HUECO_COL = 56        # entre columnas de grupos
SALIDA_PUERTO = 11    # distancia del centro de la etiqueta al borde de la tarjeta


@dataclass
class Caja:
    x: float  # esquina superior izquierda
    y: float
    w: float
    h: float

    @property
    def cx(self):
        return self.x + self.w / 2

    @property
    def cy(self):
        return self.y + self.h / 2

    @property
    def x2(self):
        return self.x + self.w

    @property
    def y2(self):
        return self.y + self.h


@dataclass
class Trazo:
    puntos: list[tuple[float, float]]
    ancho: float
    etiquetas: list[tuple[str, float, float]] = field(default_factory=list)  # (texto, cx, cy)
    texto: str | None = None


@dataclass
class Escena:
    titulo: str
    nodos: dict[str, Caja]
    grupos: dict[str, Caja]
    trazos: list[Trazo]
    limites: Caja


def ancho_enlace(vel: str | None) -> float:
    if not vel:
        return 2.0
    v = vel.upper().replace(" ", "")
    tabla = {"10M": 1.2, "100M": 1.6, "1G": 2.4, "2.5G": 2.8, "10G": 3.6, "25G": 4.4, "40G": 5.0, "100G": 6.2, "400G": 7.4}
    return tabla.get(v, 2.0)


# ---------------------------------------------------------------- utilidades

def _profundidad(dg: Diagrama, gid: str | None) -> int:
    return len(dg.cadena_grupos(gid))


def _cajas_grupos(dg: Diagrama, nodos: dict[str, Caja]) -> dict[str, Caja]:
    """Caja de cada grupo = lo que contiene (nodos y subgrupos) + relleno + cabecera."""
    grupos: dict[str, Caja] = {}
    orden = sorted(dg.grupos, key=lambda g: -_profundidad(dg, g.id))  # de dentro a fuera
    for g in orden:
        hijos = [nodos[n.id] for n in dg.nodos if n.grupo == g.id]
        hijos += [grupos[s.id] for s in dg.grupos if s.dentro == g.id and s.id in grupos]
        if not hijos:
            continue
        x1 = min(c.x for c in hijos) - PAD_GRUPO
        y1 = min(c.y for c in hijos) - PAD_GRUPO - CABECERA_GRUPO
        x2 = max(c.x2 for c in hijos) + PAD_GRUPO
        y2 = max(c.y2 for c in hijos) + PAD_GRUPO
        # que el título quepa dentro de la caja
        falta = ancho_texto(g.nombre, TAM_GRUPO, negrita=True) + 28 - (x2 - x1)
        if falta > 0:
            x1 -= falta / 2
            x2 += falta / 2
        grupos[g.id] = Caja(x1, y1, x2 - x1, y2 - y1)
    return grupos


def _borde(c: Caja, hacia: tuple[float, float]) -> tuple[float, float]:
    """Punto del borde de la caja en la recta del centro hacia `hacia`."""
    dx, dy = hacia[0] - c.cx, hacia[1] - c.cy
    if dx == 0 and dy == 0:
        return c.cx, c.cy
    tx = (c.w / 2) / abs(dx) if dx else math.inf
    ty = (c.h / 2) / abs(dy) if dy else math.inf
    t = min(tx, ty)
    return c.cx + dx * t, c.cy + dy * t


def _separar(cajas: dict[str, Caja], margen: float, fijos: set[str] = frozenset(), vueltas: int = 60):
    """Empuja cajas que se solapan (con margen) hasta que no se toquen."""
    ids = list(cajas)
    for _ in range(vueltas):
        movido = False
        for i, a in enumerate(ids):
            for b in ids[i + 1:]:
                A, B = cajas[a], cajas[b]
                ox = min(A.x2, B.x2) + margen - max(A.x, B.x)
                oy = min(A.y2, B.y2) + margen - max(A.y, B.y)
                if ox > 0 and oy > 0:
                    movido = True
                    if ox < oy:
                        d = ox / 2 * (1 if B.cx >= A.cx else -1)
                        if a not in fijos:
                            A.x -= d if b not in fijos else 2 * d
                        if b not in fijos:
                            B.x += d if a not in fijos else 2 * d
                    else:
                        d = oy / 2 * (1 if B.cy >= A.cy else -1)
                        if a not in fijos:
                            A.y -= d if b not in fijos else 2 * d
                        if b not in fijos:
                            B.y += d if a not in fijos else 2 * d
        if not movido:
            break


def _etiqueta_en(p: tuple[float, float], q: tuple[float, float], texto: str) -> tuple[str, float, float]:
    """Etiqueta de puerto sobre el segmento p→q, pegada a p (p está en el borde de la tarjeta)."""
    dx, dy = q[0] - p[0], q[1] - p[1]
    L = math.hypot(dx, dy) or 1
    w, h = tam_puerto(texto)
    # Distancia para que la etiqueta quede FUERA de la tarjeta según la dirección de salida
    d = SALIDA_PUERTO + (abs(dx) / L) * (w / 2 - h / 2)
    return texto, p[0] + dx / L * d, p[1] + dy / L * d


# ---------------------------------------------------------------- malla

def _orden_anillo(dg: Diagrama, nucleo: list[str]) -> list[str]:
    """Orden alrededor del polígono siguiendo los enlaces (un anillo no se dibuja cruzado)."""
    dentro = set(nucleo)
    orden = [nucleo[0]]
    vistos = {nucleo[0]}
    while len(orden) < len(nucleo):
        actual = orden[-1]
        cand = [v for v in dg.vecinos(actual) if v in dentro and v not in vistos]
        if cand:
            # el que menos salidas libres tiene: así no se deja colgado un extremo
            sig = min(cand, key=lambda v: (sum(1 for w in dg.vecinos(v) if w in dentro and w not in vistos),
                                           nucleo.index(v)))
        else:
            sig = next(v for v in nucleo if v not in vistos)
        orden.append(sig)
        vistos.add(sig)
    return orden


def _malla(dg: Diagrama, tam: dict[str, tuple[float, float]]) -> dict[str, Caja]:
    grado = {n.id: len(dg.vecinos(n.id)) for n in dg.nodos}
    nucleo = [n.id for n in dg.nodos if grado[n.id] >= 2] or [dg.nodos[0].id]
    hojas = [n.id for n in dg.nodos if n.id not in nucleo]
    nucleo = _orden_anillo(dg, nucleo)
    k = len(nucleo)
    wmax = max(tam[i][0] for i in nucleo)
    hmax = max(tam[i][1] for i in nucleo)
    centros: dict[str, tuple[float, float]] = {}
    if k == 1:
        centros[nucleo[0]] = (0.0, 0.0)
    elif k == 2:
        sep = wmax + 220
        centros[nucleo[0]] = (-sep / 2, 0.0)
        centros[nucleo[1]] = (sep / 2, 0.0)
    else:
        # Polígono regular con un lado arriba en horizontal (triángulo: dos arriba, uno abajo)
        paso = 2 * math.pi / k
        inicio = -math.pi / 2 - math.pi / k
        lado = max(wmax + 200, hmax + 200)
        R = lado / (2 * math.sin(math.pi / k))
        for i, nid in enumerate(nucleo):
            a = inicio + i * paso
            centros[nid] = (R * math.cos(a), R * math.sin(a) * 0.82)  # algo achatado: cabe mejor en pantalla
    gx = sum(c[0] for c in centros.values()) / k
    gy = sum(c[1] for c in centros.values()) / k

    colgados: dict[str, list[str]] = defaultdict(list)
    sueltos = []
    for h in hojas:
        v = [x for x in dg.vecinos(h) if x in centros]
        (colgados[v[0]].append(h) if v else sueltos.append(h))
    for c, lista in colgados.items():
        cx, cy = centros[c]
        dx, dy = cx - gx, cy - gy
        if k == 1 or math.hypot(dx, dy) < 1:
            dx, dy = 0.0, 1.0
        L = math.hypot(dx, dy)
        dx, dy = dx / L, dy / L
        wc, hc = tam[c]
        for j, h in enumerate(lista):
            wh, hh = tam[h]
            # distancia para despejar las dos tarjetas + cajas de grupo + aire para las etiquetas
            dist = abs(dx) * (wc + wh) / 2 + abs(dy) * (hc + hh) / 2 + 2 * (PAD_GRUPO + CABECERA_GRUPO) + 70
            px, py = dy, -dx  # perpendicular, para abanicar varias hojas
            off = (j - (len(lista) - 1) / 2) * (max(wh, hh) + 60)
            centros[h] = (cx + dx * dist + px * off, cy + dy * dist + py * off)
    for i, h in enumerate(sueltos):
        centros[h] = (gx + i * 260, gy + 600)
    cajas = {i: Caja(c[0] - tam[i][0] / 2, c[1] - tam[i][1] / 2, *tam[i]) for i, c in centros.items()}
    _separar(cajas, 2 * PAD_GRUPO + 40)
    return cajas


# ---------------------------------------------------------------- jerárquica

def _niveles(dg: Diagrama) -> dict[str, int]:
    nivel: dict[str, int] = {}
    fijos = {n.id: n.nivel for n in dg.nodos if n.nivel is not None}
    raices = {n.id: 0 for n in dg.nodos if n.tipo in ("internet", "nube") and n.id not in fijos}
    fuentes = {**raices, **fijos}
    if not fuentes:
        mayor = max(dg.nodos, key=lambda n: len(dg.vecinos(n.id)))
        fuentes = {mayor.id: 0}
    import heapq
    cola = [(lv, nid) for nid, lv in fuentes.items()]
    heapq.heapify(cola)
    while cola:
        lv, u = heapq.heappop(cola)
        if u in nivel:
            continue
        nivel[u] = lv
        for v in dg.vecinos(u):
            if v not in nivel:
                heapq.heappush(cola, (fijos.get(v, lv + 1), v))
    tope = max(nivel.values(), default=0)
    for n in dg.nodos:
        nivel.setdefault(n.id, tope + 1)
    return nivel


def _ensanchar_por_puertos(dg: Diagrama, tam, nivel):
    """Si las etiquetas de puerto de un lado (arriba/abajo) no caben, la tarjeta crece."""
    por_lado: dict[tuple[str, str], float] = defaultdict(float)
    for e in dg.enlaces:
        if nivel[e.de] == nivel[e.a]:
            continue
        arriba, abajo = (e.de, e.a) if nivel[e.de] < nivel[e.a] else (e.a, e.de)
        pa = e.puerto_de if arriba == e.de else e.puerto_a
        pb = e.puerto_a if arriba == e.de else e.puerto_de
        por_lado[(arriba, "abajo")] += (tam_puerto(pa)[0] if pa else 10) + 8
        por_lado[(abajo, "arriba")] += (tam_puerto(pb)[0] if pb else 10) + 8
    for (nid, _), total in por_lado.items():
        w, h = tam[nid]
        if total > w * 0.8:
            tam[nid] = (round(total / 0.8), h)


def _jerarquica(dg: Diagrama, tam: dict[str, tuple[float, float]]) -> dict[str, Caja]:
    nivel = _niveles(dg)
    _ensanchar_por_puertos(dg, tam, nivel)
    filas = sorted(set(nivel.values()))
    fila_de = {nid: filas.index(lv) for nid, lv in nivel.items()}
    nf = len(filas)
    orden_yaml = {n.id: i for i, n in enumerate(dg.nodos)}
    xs: dict[str, float] = {}  # centro x de la pasada anterior (para ordenar por baricentro)

    def clave(nid):
        vs = [xs[v] for v in dg.vecinos(nid) if v in xs]
        return (sum(vs) / len(vs)) if vs else orden_yaml[nid] * 1e-3

    def directos(gid):
        return [n.id for n in dg.nodos if n.grupo == gid]

    def hijos(gid):
        return [g.id for g in dg.grupos if g.dentro == gid]

    def hueco(a, b):
        """Hueco entre dos vecinos de fila: más ancho si hay un enlace entre ellos con etiquetas."""
        h = HUECO_H
        for e in dg.enlaces:
            if {e.de, e.a} == {a, b}:
                w = sum(tam_puerto(p)[0] for p in (e.puerto_de, e.puerto_a) if p)
                h = max(h, w + 2 * SALIDA_PUERTO + 24)
        return h

    def ancho_fila(ids):
        ids = sorted(ids, key=clave)
        return sum(tam[i][0] for i in ids) + sum(hueco(a, b) for a, b in zip(ids, ids[1:]))

    def medir(gid) -> float:
        """Ancho de la columna del contenedor gid (None = raíz, sin relleno)."""
        sueltos = directos(gid)
        partes = []
        if sueltos:
            partes.append(max(ancho_fila([n for n in sueltos if fila_de[n] == r]) for r in range(nf)))
        for h in hijos(gid):
            partes.append(medir(h))
        partes = [p for p in partes if p > 0]
        interior = sum(partes) + HUECO_COL * max(0, len(partes) - 1)
        return interior + (2 * PAD_GRUPO if gid else 0)

    def colocar(gid, x0):
        x = x0 + (PAD_GRUPO if gid else 0)
        sueltos = directos(gid)
        if gid is None:
            sueltos = []  # los nodos sin grupo se colocan al final, sobre sus vecinos
        if sueltos:
            anchos = [ancho_fila([n for n in sueltos if fila_de[n] == r]) for r in range(nf)]
            col = max(anchos)
            for r in range(nf):
                fila = sorted([n for n in sueltos if fila_de[n] == r], key=clave)
                cx = x + (col - anchos[r]) / 2
                for j, n in enumerate(fila):
                    xs[n] = cx + tam[n][0] / 2
                    cx += tam[n][0] + (hueco(n, fila[j + 1]) if j + 1 < len(fila) else 0)
            x += col + HUECO_COL
        for h in hijos(gid):
            w = medir(h)
            if w > 0:
                colocar(h, x)
                x += w + HUECO_COL

    for _ in range(3):  # 3 pasadas: el orden por baricentro se asienta
        colocar(None, 0.0)
        raiz = [n.id for n in dg.nodos if n.grupo is None]
        for r in range(nf):
            for n in sorted([n for n in raiz if fila_de[n] == r], key=clave):
                vs = [xs[v] for v in dg.vecinos(n) if v in xs and v != n]
                xs[n] = sum(vs) / len(vs) if vs else 0.0

    # alturas de fila y hueco vertical suficiente para las cabeceras de grupos anidados
    prof = max([_profundidad(dg, g.id) for g in dg.grupos] or [0])
    hueco_v = 95 + prof * (PAD_GRUPO + CABECERA_GRUPO)
    alto_fila = [max([tam[n][1] for n in fila_de if fila_de[n] == r] or [0]) for r in range(nf)]
    ys, y = [], 0.0
    for r in range(nf):
        ys.append(y + alto_fila[r] / 2)
        y += alto_fila[r] + hueco_v
    cajas = {n: Caja(xs[n] - tam[n][0] / 2, ys[fila_de[n]] - tam[n][1] / 2, *tam[n]) for n in fila_de}
    # los nodos sin grupo pueden caer encima de otros: se apartan en horizontal
    sin_grupo = {n.id for n in dg.nodos if n.grupo is None}
    for r in range(nf):
        fila = sorted([n for n in fila_de if fila_de[n] == r], key=lambda n: cajas[n].cx)
        for a, b in zip(fila, fila[1:]):
            A, B = cajas[a], cajas[b]
            falta = A.x2 + HUECO_H + 2 * PAD_GRUPO - B.x
            if falta > 0:
                if b in sin_grupo:
                    B.x += falta
                elif a in sin_grupo:
                    A.x -= falta
    return cajas


# ---------------------------------------------------------------- manual

def _manual(dg: Diagrama, tam: dict[str, tuple[float, float]]) -> dict[str, Caja]:
    wmax = max(t[0] for t in tam.values())
    hmax = max(t[1] for t in tam.values())
    paso_x = wmax + 140
    paso_y = hmax + 150
    return {n.id: Caja(n.pos[0] * paso_x - tam[n.id][0] / 2, n.pos[1] * paso_y - tam[n.id][1] / 2, *tam[n.id])
            for n in dg.nodos}


# ---------------------------------------------------------------- enlaces

def _lado_de(c: Caja, punto: tuple[float, float]) -> str:
    x, y = punto
    d = {"arriba": abs(y - c.y), "abajo": abs(y - c.y2), "izq": abs(x - c.x), "der": abs(x - c.x2)}
    return min(d, key=d.get)


def _trazos_rectos(dg: Diagrama, cajas: dict[str, Caja]) -> list[Trazo]:
    """Rectas de borde a borde. Si varias salen por el mismo lado de una tarjeta, se reparten
    a lo largo de ese lado (según el ancho de sus etiquetas) para que no se amontonen."""
    extremos: dict[tuple[int, str], tuple[float, float]] = {}
    por_lado: dict[tuple[str, str], list[tuple[int, str, str | None]]] = defaultdict(list)
    for i, e in enumerate(dg.enlaces):
        A, B = cajas[e.de], cajas[e.a]
        for quien, C, otro, puerto in (("de", A, B, e.puerto_de), ("a", B, A, e.puerto_a)):
            pt = _borde(C, (otro.cx, otro.cy))
            extremos[(i, quien)] = pt
            nid = e.de if quien == "de" else e.a
            por_lado[(nid, _lado_de(C, pt))].append((i, quien, puerto))
    for (nid, lado), lista in por_lado.items():
        if len(lista) < 2:
            continue
        C = cajas[nid]

        def otro_centro(item):
            i, quien, _ = item
            e = dg.enlaces[i]
            O = cajas[e.a if quien == "de" else e.de]
            return O.cx if lado in ("arriba", "abajo") else O.cy
        lista.sort(key=otro_centro)
        if lado in ("arriba", "abajo"):
            anchos = [(tam_puerto(pt)[0] if pt else 12) + 8 for _, _, pt in lista]
            largo, ini = C.w, C.x
        else:
            anchos = [26.0] * len(lista)
            largo, ini = C.h, C.y
        total = sum(anchos)
        if total <= largo * 0.85:
            pos = [ini + largo * (j + 1) / (len(lista) + 1) for j in range(len(lista))]
        else:
            x = ini + largo / 2 - total / 2
            pos = []
            for a in anchos:
                pos.append(x + a / 2)
                x += a
        fijo = {"arriba": C.y, "abajo": C.y2, "izq": C.x, "der": C.x2}[lado]
        for (i, quien, _), v in zip(lista, pos):
            extremos[(i, quien)] = (v, fijo) if lado in ("arriba", "abajo") else (fijo, v)
    out = []
    for i, e in enumerate(dg.enlaces):
        p, q = extremos[(i, "de")], extremos[(i, "a")]
        t = Trazo([p, q], ancho_enlace(e.vel), texto=e.texto)
        if e.puerto_de:
            t.etiquetas.append(_etiqueta_en(p, q, e.puerto_de))
        if e.puerto_a:
            t.etiquetas.append(_etiqueta_en(q, p, e.puerto_a))
        out.append(t)
    return out


def _trazos_ortogonales(dg: Diagrama, cajas: dict[str, Caja], grupos: dict[str, Caja]) -> list[Trazo]:
    """Codos: salen por abajo/arriba (o por los lados si están en la misma fila)."""
    lado: dict[tuple[str, str], list[tuple[int, str, str]]] = defaultdict(list)  # (nodo, lado) -> [(idx, otro, quien)]
    for i, e in enumerate(dg.enlaces):
        A, B = cajas[e.de], cajas[e.a]
        if abs(A.cy - B.cy) < 1:
            la, lb = ("der", "izq") if A.cx < B.cx else ("izq", "der")
        elif A.cy < B.cy:
            la, lb = "abajo", "arriba"
        else:
            la, lb = "arriba", "abajo"
        lado[(e.de, la)].append((i, e.a, "de"))
        lado[(e.a, lb)].append((i, e.de, "a"))
    anclas: dict[tuple[int, str], tuple[float, float, str]] = {}
    for (nid, l), lista in lado.items():
        C = cajas[nid]
        if l in ("abajo", "arriba"):
            lista.sort(key=lambda t: cajas[t[1]].cx)
            anchos = []
            for i, _, quien in lista:
                e = dg.enlaces[i]
                pt = e.puerto_de if quien == "de" else e.puerto_a
                anchos.append((tam_puerto(pt)[0] if pt else 10) + 8)
            total = sum(anchos)
            if total <= C.w * 0.8 / max(1, len(lista)) * len(lista) and max(anchos) <= C.w * 0.8 / len(lista):
                xs_ = [C.x + C.w * 0.1 + C.w * 0.8 * (j + 1) / (len(lista) + 1) for j in range(len(lista))]
            else:
                x = C.cx - total / 2
                xs_ = []
                for a in anchos:
                    xs_.append(x + a / 2)
                    x += a
            for (i, _, quien), x in zip(lista, xs_):
                anclas[(i, quien)] = (x, C.y2 if l == "abajo" else C.y, l)
        else:
            lista.sort(key=lambda t: cajas[t[1]].cy)
            for j, (i, _, quien) in enumerate(lista):
                y = C.y + C.h * (j + 1) / (len(lista) + 1)
                anclas[(i, quien)] = (C.x2 if l == "der" else C.x, y, l)

    # carriles horizontales: cada codo va en el hueco justo encima del nodo de abajo;
    # los que comparten hueco van a alturas distintas
    filas_y = sorted({round(c.cy) for c in cajas.values()})
    def hueco_sobre(cy):
        r = filas_y.index(round(cy))
        arriba = max(c.y2 for c in cajas.values() if round(c.cy) == filas_y[r - 1]) if r else cy - 120
        abajo = min(c.y for c in cajas.values() if round(c.cy) == filas_y[r])
        # las cabeceras de los grupos que empiezan en este hueco no se cruzan
        tapas = [g.y for g in grupos.values() if arriba < g.y < abajo]
        return arriba, min(tapas + [abajo])
    huecos: dict[tuple[float, float], list[int]] = defaultdict(list)
    for i, e in enumerate(dg.enlaces):
        A, B = cajas[e.de], cajas[e.a]
        if abs(A.cy - B.cy) >= 1:
            huecos[hueco_sobre(max(A.cy, B.cy))].append(i)
    carril: dict[int, float] = {}
    for (y1, y2), lista in huecos.items():
        lista.sort(key=lambda i: min(anclas[(i, "de")][0], anclas[(i, "a")][0]))
        # mitad de abajo del hueco (la de arriba es de las cabeceras de grupo)
        base, alto = y1 + (y2 - y1) * 0.18, (y2 - y1) * 0.64
        for j, i in enumerate(lista):
            carril[i] = base + alto * (j + 0.5) / len(lista)

    out = []
    for i, e in enumerate(dg.enlaces):
        ax, ay, la = anclas[(i, "de")]
        bx, by, lb = anclas[(i, "a")]
        if la in ("abajo", "arriba"):
            if abs(ax - bx) < 2:
                pts = [(ax, ay), (bx, by)]
            else:
                ym = carril[i]
                pts = [(ax, ay), (ax, ym), (bx, ym), (bx, by)]
        else:
            if abs(ay - by) < 2:
                pts = [(ax, ay), (bx, by)]
            else:
                xm = (ax + bx) / 2
                pts = [(ax, ay), (xm, ay), (xm, by), (bx, by)]
        t = Trazo(pts, ancho_enlace(e.vel), texto=e.texto)
        if e.puerto_de:
            t.etiquetas.append(_etiqueta_en(pts[0], pts[1], e.puerto_de))
        if e.puerto_a:
            t.etiquetas.append(_etiqueta_en(pts[-1], pts[-2], e.puerto_a))
        out.append(t)
    return out


# ---------------------------------------------------------------- entrada

def disponer(dg: Diagrama) -> Escena:
    if not dg.nodos:
        raise ValueError("el diagrama no tiene nodos")
    tam = {n.id: tam_tarjeta(n) for n in dg.nodos}
    if dg.disposicion == "malla":
        cajas = _malla(dg, tam)
    elif dg.disposicion == "manual":
        cajas = _manual(dg, tam)
    else:
        cajas = _jerarquica(dg, tam)
    grupos = _cajas_grupos(dg, cajas)
    trazos = _trazos_ortogonales(dg, cajas, grupos) if dg.disposicion == "jerarquica" else _trazos_rectos(dg, cajas)
    todo = list(cajas.values()) + list(grupos.values())
    x1 = min(c.x for c in todo)
    y1 = min(c.y for c in todo)
    x2 = max(c.x2 for c in todo)
    y2 = max(c.y2 for c in todo)
    return Escena(dg.titulo, cajas, grupos, trazos, Caja(x1, y1, x2 - x1, y2 - y1))
