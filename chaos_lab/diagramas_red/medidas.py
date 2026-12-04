"""Medidas: tamaño de texto aproximado, de las tarjetas de nodo y de las etiquetas de puerto."""
from __future__ import annotations

from .modelo import Nodo

FUENTE = "Inter, 'Noto Sans', 'DejaVu Sans', Arial, sans-serif"
FUENTE_MONO = "'JetBrains Mono', 'DejaVu Sans Mono', 'Liberation Mono', monospace"

TAM_TITULO = 15      # nombre del nodo (negrita)
TAM_DATO = 12        # ip / nota (monoespaciada)
TAM_PUERTO = 10.5    # etiqueta de puerto (monoespaciada)
TAM_GRUPO = 12.5     # título de grupo (negrita)

ANCHO_MIN = 150
ALTO_CABECERA = 46   # icono + nombre
ALTO_LINEA = 18
MARGEN_X = 14

PAD_GRUPO = 22       # hueco entre el borde del grupo y lo que contiene
CABECERA_GRUPO = 30  # alto reservado para el título del grupo (y aire para las etiquetas de puerto)


def ancho_texto(texto: str, tam: float, mono: bool = False, negrita: bool = False) -> float:
    """Ancho aproximado en px. Prudente: mejor que sobre a que se monte."""
    if mono:
        return len(texto) * tam * 0.62
    ancho = 0.0
    for c in texto:
        if c in "il.,:;|!'·":
            f = 0.30
        elif c in "mwMW@":
            f = 0.85
        elif c.isupper() or c.isdigit():
            f = 0.66
        else:
            f = 0.56
        ancho += f * tam
    return ancho * (1.07 if negrita else 1.0)


def lineas(n: Nodo) -> list[str]:
    return [l for x in (n.ip, n.nota) if x for l in str(x).split("\n") if l]


def tam_tarjeta(n: Nodo) -> tuple[float, float]:
    ancho = max(
        ANCHO_MIN,
        MARGEN_X * 2 + 34 + ancho_texto(n.nombre, TAM_TITULO, negrita=True),
        *[MARGEN_X * 2 + ancho_texto(l, TAM_DATO, mono=True) for l in lineas(n)],
    )
    alto = ALTO_CABECERA + (ALTO_LINEA * len(lineas(n)) + 8 if lineas(n) else 0)
    return round(ancho), round(alto)


def tam_puerto(texto: str) -> tuple[float, float]:
    return ancho_texto(texto, TAM_PUERTO, mono=True) + 10, 16
