"""Escena → SVG (y HTML con zoom y arrastre). Iconos y colores propios."""
from __future__ import annotations

from html import escape

from .disposicion import Escena
from .medidas import (ALTO_CABECERA, ALTO_LINEA, FUENTE, FUENTE_MONO, MARGEN_X, TAM_DATO, TAM_GRUPO,
                      TAM_PUERTO, TAM_TITULO, ancho_texto, lineas, tam_puerto)
from .modelo import Diagrama

TEMAS = {
    "claro": dict(fondo="#ffffff", tarjeta="#ffffff", borde="#64748b", texto="#0f172a", dato="#334155",
                  grupo="#f8fafc", borde_grupo="#dbe3ec", titulo_grupo="#475569", enlace="#64748b",
                  puerto="#0f172a", texto_puerto="#ffffff", sep="#e2e8f0", titulo="#0f172a"),
    "oscuro": dict(fondo="#0b1220", tarjeta="#111a2c", borde="#475569", texto="#e2e8f0", dato="#cbd5e1",
                   grupo="#0f1829", borde_grupo="#1e2a40", titulo_grupo="#94a3b8", enlace="#7c8ba1",
                   puerto="#e2e8f0", texto_puerto="#0b1220", sep="#1e293b", titulo="#e2e8f0"),
}

COLOR_TIPO = {
    "router": "#0e9f6e", "switch": "#2563eb", "l3switch": "#0891b2", "servidor": "#7c3aed",
    "pc": "#475569", "firewall": "#dc2626", "internet": "#64748b", "nube": "#64748b",
    "vpn": "#b45309", "ap": "#db2777",
}

# Iconos propios, trazo sobre una rejilla de 24×24
ICONOS = {
    "router": '<circle cx="12" cy="12" r="9"/><path d="M5.5 9.5h9M11.5 6.5l3 3-3 3M18.5 14.5h-9M12.5 11.5l-3 3 3 3"/>',
    "switch": '<rect x="2.5" y="6" width="19" height="12" rx="2.5"/><path d="M6 10.5h10M13.5 8.5l2.5 2-2.5 2M18 13.5H8M10.5 11.5L8 13.5l2.5 2"/>',
    "l3switch": '<rect x="2.5" y="6" width="19" height="12" rx="2.5"/><path d="M6 10.5h10M13.5 8.5l2.5 2-2.5 2M18 13.5H8M10.5 11.5L8 13.5l2.5 2"/><circle cx="19" cy="5" r="2.6"/>',
    "servidor": '<rect x="4" y="3.5" width="16" height="7" rx="1.8"/><rect x="4" y="13.5" width="16" height="7" rx="1.8"/><path d="M7.5 7h.01M7.5 17h.01M11 7h5.5M11 17h5.5"/>',
    "pc": '<rect x="3" y="4" width="18" height="12" rx="1.8"/><path d="M9 20h6M12 16v4"/>',
    "firewall": '<rect x="3" y="4" width="18" height="16" rx="1.5"/><path d="M3 9.3h18M3 14.6h18M9 4v5.3M15 4v5.3M6 9.3v5.3M12 9.3v5.3M18 9.3v5.3M9 14.6V20M15 14.6V20"/>',
    "internet": '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c2.8 2.6 2.8 15.4 0 18M12 3c-2.8 2.6-2.8 15.4 0 18"/>',
    "nube": '<path d="M7 18.5h10.5a4 4 0 0 0 .6-7.95A5.6 5.6 0 0 0 7.3 9.2 4.7 4.7 0 0 0 7 18.5z"/>',
    "vpn": '<rect x="5" y="10.5" width="14" height="10" rx="2"/><path d="M8 10.5V7.8a4 4 0 0 1 8 0v2.7M12 14.5v2.5"/>',
    "ap": '<circle cx="12" cy="16" r="1.6"/><path d="M8.2 12.2a5.4 5.4 0 0 1 7.6 0M5.4 9.4a9.4 9.4 0 0 1 13.2 0M12 17.6V21"/>',
}


def _f(v: float) -> str:
    return f"{v:.1f}".rstrip("0").rstrip(".")


ESTADO_COLOR = {"claro": {"ok": "#16a34a", "bad": "#dc2626"}, "oscuro": {"ok": "#22c55e", "bad": "#ef4444"}}


def svg(dg: Diagrama, esc: Escena, tema: str = "claro", margen: float = 28,
        estados: dict | None = None) -> str:
    """`estados` (opcional): {"nodos": {id: "ok"|"bad"}, "enlaces": {índice: "ok"|"bad"}} colorea
    el borde de esas tarjetas y esos enlaces (p. ej. con el resultado de un corrector)."""
    T = TEMAS[tema]
    EC = ESTADO_COLOR.get(tema, ESTADO_COLOR["claro"])
    est_n = (estados or {}).get("nodos") or {}
    est_e = (estados or {}).get("enlaces") or {}
    L = esc.limites
    alto_titulo = 40 if esc.titulo else 0
    x0, y0 = L.x - margen, L.y - margen - alto_titulo
    W, H = L.w + 2 * margen, L.h + 2 * margen + alto_titulo
    p = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{_f(x0)} {_f(y0)} {_f(W)} {_f(H)}" '
         f'width="{_f(W)}" height="{_f(H)}" font-family="{escape(FUENTE)}" class="diagrama-red">',
         f'<rect x="{_f(x0)}" y="{_f(y0)}" width="{_f(W)}" height="{_f(H)}" fill="{T["fondo"]}"/>']
    if esc.titulo:
        p.append(f'<text x="{_f(L.x)}" y="{_f(L.y - margen - alto_titulo + 30)}" font-size="18" font-weight="700" '
                 f'fill="{T["titulo"]}">{escape(esc.titulo)}</text>')

    # grupos: de fuera a dentro (los de dentro encima)
    def prof(gid):
        return len(dg.cadena_grupos(gid))
    for gid in sorted(esc.grupos, key=prof):
        c = esc.grupos[gid]
        p.append(f'<rect class="grupo" data-id="{escape(gid)}" x="{_f(c.x)}" y="{_f(c.y)}" width="{_f(c.w)}" '
                 f'height="{_f(c.h)}" rx="12" fill="{T["grupo"]}" stroke="{T["borde_grupo"]}" stroke-width="1.6"/>')
    # los títulos de grupo van después de los enlaces, con fondo: las líneas pasan por detrás
    titulos = []
    for gid in sorted(esc.grupos, key=prof):
        c = esc.grupos[gid]
        nombre = dg.grupo(gid).nombre
        w = ancho_texto(nombre, TAM_GRUPO, negrita=True)
        titulos.append(f'<g class="titulo-grupo"><rect x="{_f(c.x + 9)}" y="{_f(c.y + 5)}" width="{_f(w + 10)}" '
                       f'height="19" rx="4" fill="{T["grupo"]}"/><text x="{_f(c.x + 14)}" y="{_f(c.y + 19)}" '
                       f'font-size="{TAM_GRUPO}" font-weight="700" fill="{T["titulo_grupo"]}">{escape(nombre)}</text></g>')

    # enlaces
    for i, t in enumerate(esc.trazos):
        d = "M" + " L".join(f"{_f(x)} {_f(y)}" for x, y in t.puntos)
        st = est_e.get(i)
        color, ancho = (EC[st], t.ancho + 1.6) if st in EC else (T["enlace"], t.ancho)
        extra = f' data-estado="{st}"' if st in EC else ""
        p.append(f'<path class="enlace"{extra} d="{d}" fill="none" stroke="{color}" stroke-width="{_f(ancho)}" '
                 f'stroke-linejoin="round" stroke-linecap="round"/>')

    p.extend(titulos)

    # tarjetas de nodo
    for n in dg.nodos:
        c = esc.nodos[n.id]
        col = COLOR_TIPO[n.tipo]
        st = est_n.get(n.id)
        borde, grosor = (EC[st], "2.6") if st in EC else (T["borde"], "1.4")
        extra = f' data-estado="{st}"' if st in EC else ""
        p.append(f'<g class="nodo" data-id="{escape(n.id)}" data-tipo="{n.tipo}"{extra}>')
        p.append(f'<rect x="{_f(c.x)}" y="{_f(c.y)}" width="{_f(c.w)}" height="{_f(c.h)}" rx="10" '
                 f'fill="{T["tarjeta"]}" stroke="{borde}" stroke-width="{grosor}"/>')
        p.append(f'<g transform="translate({_f(c.x + MARGEN_X)} {_f(c.y + 11)})" fill="none" stroke="{col}" '
                 f'stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">{ICONOS[n.tipo]}</g>')
        p.append(f'<text x="{_f(c.x + MARGEN_X + 34)}" y="{_f(c.y + 28)}" font-size="{TAM_TITULO}" '
                 f'font-weight="700" fill="{T["texto"]}">{escape(n.nombre)}</text>')
        ls = lineas(n)
        if ls:
            ysep = c.y + ALTO_CABECERA - 4
            p.append(f'<path d="M{_f(c.x + MARGEN_X)} {_f(ysep)} H{_f(c.x2 - MARGEN_X)}" stroke="{T["sep"]}" '
                     f'stroke-width="1"/>')
            for i, l in enumerate(ls):
                p.append(f'<text x="{_f(c.x + MARGEN_X)}" y="{_f(ysep + 17 + i * ALTO_LINEA)}" '
                         f'font-family="{escape(FUENTE_MONO)}" font-size="{TAM_DATO}" '
                         f'fill="{T["dato"]}">{escape(l)}</text>')
        p.append('</g>')

    # etiquetas de puerto (encima de todo)
    for t in esc.trazos:
        for texto, cx, cy in t.etiquetas:
            w, h = tam_puerto(texto)
            p.append(f'<g class="puerto"><rect x="{_f(cx - w / 2)}" y="{_f(cy - h / 2)}" width="{_f(w)}" '
                     f'height="{h}" rx="4" fill="{T["puerto"]}"/><text x="{_f(cx)}" y="{_f(cy + 3.7)}" '
                     f'text-anchor="middle" font-family="{escape(FUENTE_MONO)}" font-size="{TAM_PUERTO}" '
                     f'fill="{T["texto_puerto"]}">{escape(texto)}</text></g>')
    p.append('</svg>')
    return "\n".join(p)


_JS = """
(function(){
  const s=document.querySelector('svg.diagrama-red');
  const vb=s.viewBox.baseVal; const ini=[vb.x,vb.y,vb.width,vb.height];
  s.removeAttribute('width'); s.removeAttribute('height');
  let arr=null;
  s.addEventListener('wheel',e=>{e.preventDefault();
    const k=e.deltaY<0?0.88:1.14, r=s.getBoundingClientRect();
    const mx=vb.x+(e.clientX-r.left)/r.width*vb.width, my=vb.y+(e.clientY-r.top)/r.height*vb.height;
    vb.x=mx-(mx-vb.x)*k; vb.y=my-(my-vb.y)*k; vb.width*=k; vb.height*=k;},{passive:false});
  s.addEventListener('pointerdown',e=>{arr=[e.clientX,e.clientY]; s.setPointerCapture(e.pointerId);});
  s.addEventListener('pointermove',e=>{if(!arr)return; const r=s.getBoundingClientRect();
    vb.x-=(e.clientX-arr[0])/r.width*vb.width; vb.y-=(e.clientY-arr[1])/r.height*vb.height; arr=[e.clientX,e.clientY];});
  s.addEventListener('pointerup',()=>arr=null);
  s.addEventListener('dblclick',()=>{[vb.x,vb.y,vb.width,vb.height]=ini;});
})();
"""


def html(dg: Diagrama, esc: Escena, tema: str = "claro") -> str:
    T = TEMAS[tema]
    return (f'<!DOCTYPE html>\n<html lang="es"><head><meta charset="utf-8"><title>{escape(esc.titulo or "Diagrama")}'
            f'</title><style>html,body{{margin:0;height:100%;background:{T["fondo"]}}}'
            f'svg{{width:100vw;height:100vh;display:block;cursor:grab}}svg:active{{cursor:grabbing}}'
            f'.ayuda{{position:fixed;right:12px;bottom:10px;font:12px sans-serif;color:{T["titulo_grupo"]}}}</style>'
            f'</head><body>\n{svg(dg, esc, tema)}\n<div class="ayuda">rueda: zoom · arrastrar: mover · '
            f'doble clic: volver</div><script>{_JS}</script></body></html>\n')
