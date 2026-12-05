#!/usr/bin/env python3
"""Génère l'illustration de la « Carte du massif » (étape 10, lot N) en SVG statique.

Sortie : ui/group_map/massif.svg, lue par ui/group_map.gd. Style affiche alpine (même famille que
tools/gen_waiting_room.py) : vue d'oiseau d'un massif en hiver, sommets à facettes éclairés de gauche,
ombres bleutées, vallées enneigées, forêts, lac gelé, routes et hameaux. Aucun texte (le moteur SVG de
Godot ne l'affiche pas) : pastilles et noms des stations sont posés par-dessus par le jeu.

Repère : viewBox 0 0 1000 1300. Les pastilles des sites sont en fractions de ce cadre (ResortGroup.SITES.map).
Usage : python3 tools/gen_massif_map.py
"""
import math
import pathlib
import random

R = random.Random(2310)
W, H = 1000, 1300
OUT = pathlib.Path(__file__).resolve().parent.parent / "ui" / "group_map" / "massif.svg"

# Pastilles (doivent correspondre à ResortGroup.SITES[*]["map"]).
SITES = {"origin": (0.50, 0.66), "alpage": (0.24, 0.80), "haute_altitude": (0.70, 0.30), "grand_domaine": (0.27, 0.40)}
P = {k: (x * W, y * H) for k, (x, y) in SITES.items()}

parts: list[str] = []
defs: list[str] = []


def f(v: float) -> str:
    return f"{v:.1f}".rstrip("0").rstrip(".")


def poly(pts, fill, extra=""):
    parts.append(f'<path d="M{" L".join(f"{f(x)} {f(y)}" for x, y in pts)}Z" fill="{fill}"{extra}/>')


def path(d, extra):
    parts.append(f'<path d="{d}"{extra}/>')


def lin(gid, stops, x1=0, y1=0, x2=0, y2=1, units=""):
    s = "".join(f'<stop offset="{o}" stop-color="{c}"' + (f' stop-opacity="{a}"' if a < 1 else "") + "/>"
                for o, c, a in stops)
    u = f' gradientUnits="{units}"' if units else ""
    defs.append(f'<linearGradient id="{gid}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}"{u}>{s}</linearGradient>')


def rad(gid, stops, cx, cy, r):
    s = "".join(f'<stop offset="{o}" stop-color="{c}"' + (f' stop-opacity="{a}"' if a < 1 else "") + "/>"
                for o, c, a in stops)
    defs.append(f'<radialGradient id="{gid}" cx="{f(cx)}" cy="{f(cy)}" r="{f(r)}" gradientUnits="userSpaceOnUse">{s}</radialGradient>')


def mix(a, b, t):
    ca = [int(a[i:i + 2], 16) for i in (1, 3, 5)]
    cb = [int(b[i:i + 2], 16) for i in (1, 3, 5)]
    return "#" + "".join(f"{int(round(x + (y - x) * t)):02x}" for x, y in zip(ca, cb))


# --- Ciel et fond de neige ------------------------------------------------------------------------
lin("sky", [(0, "#8fa6bd", 1), (0.55, "#c9d4de", 1), (1, "#efe9dc", 1)], 0, 0, 0, 300, "userSpaceOnUse")
parts.append(f'<rect width="{W}" height="{H}" fill="#eee9df"/>')
parts.append(f'<rect width="{W}" height="320" fill="url(#sky)"/>')
rad("sun", [(0, "#fff6e4", 0.75), (1, "#fff6e4", 0)], 210, 120, 260)
parts.append('<rect width="1000" height="360" fill="url(#sun)"/>')
# Neige du fond de vallée : légèrement plus chaude vers le bas (premier plan).
lin("snowField", [(0, "#e3e6ea", 1), (0.5, "#eeebe4", 1), (1, "#f4efe4", 1)], 0, 300, 0, H, "userSpaceOnUse")
parts.append(f'<rect y="290" width="{W}" height="{H - 290}" fill="url(#snowField)"/>')


def jag(p0, p1, n, rough):
    """Arête irrégulière de p0 à p1 (déplacement du point milieu)."""
    pts = [p0, p1]
    for _ in range(n):
        nxt = [pts[0]]
        for (xa, ya), (xb, yb) in zip(pts, pts[1:]):
            L = math.hypot(xb - xa, yb - ya)
            nxt += [((xa + xb) / 2 + R.uniform(-1, 1) * L * rough * 0.3, (ya + yb) / 2 + R.uniform(-1, 1) * L * rough), (xb, yb)]
        pts = nxt
    return pts


def chain(y_base, peaks, depth, foot=160, glacier_x=None):
    """Chaîne continue : silhouette crête/cols, faces à l'ombre à droite de chaque sommet, rochers, brume au pied.
    peaks : liste (x, hauteur) triée par x."""
    haze = depth
    lit_top = mix("#fdfcf8", "#dfe5eb", haze * 0.8)
    lit_low = mix("#e9ecef", "#e4e8ec", haze)
    shade = mix("#8fa3ba", "#b4c2d0", haze)
    shade2 = mix("#a9b9ca", "#c3cfda", haze)
    rock = mix("#5e5c5f", "#97a2ad", haze)
    tops = [(x, y_base - h) for x, h in peaks]
    cols = []
    for (xa, ya), (xb, yb) in zip(tops, tops[1:]):
        cols.append(((xa + xb) / 2 + R.uniform(-0.12, 0.12) * (xb - xa), max(ya, yb) + R.uniform(0.35, 0.6) * (y_base - max(ya, yb))))
    left = (tops[0][0] - 260, y_base - 20)
    right = (tops[-1][0] + 260, y_base - 20)
    seq = [left] + [p for pair in zip(tops, cols + [right]) for p in pair]
    ridge = [seq[0]]
    for a, b in zip(seq, seq[1:]):
        ridge += jag(a, b, 3, 0.09)[1:]
    gid = f"lit{len(defs)}"
    lin(gid, [(0, lit_top, 1), (1, lit_low, 1)], 0, y_base - max(h for _, h in peaks), 0, y_base + foot, "userSpaceOnUse")
    poly(ridge + [(right[0], y_base + foot), (left[0], y_base + foot)], f"url(#{gid})")
    # Faces à l'ombre : du sommet vers le col de droite, puis vers le pied
    for i, (tx, ty) in enumerate(tops):
        cx, cy = cols[i] if i < len(cols) else right
        face = jag((tx, ty), (cx, cy), 3, 0.08)
        fx = tx + (cx - tx) * R.uniform(0.15, 0.4)
        spine = jag((tx, ty), (fx, y_base + foot * 0.25), 3, 0.06)
        poly(face + [(cx + (cx - tx) * 0.1, y_base + foot * 0.25)] + spine[::-1], shade)
        # Lumière rasante sur une épaule de la face ombrée
        sx = tx + (cx - tx) * 0.45
        sy = ty + (cy - ty) * 0.45
        poly([(sx, sy), (sx + (cx - tx) * 0.25, sy + (y_base - ty) * 0.35), (sx - 6, sy + (y_base - ty) * 0.5)], shade2, ' fill-opacity="0.8"')
        h = y_base - ty
        # Barres rocheuses (plus nombreuses côté ombre, près des crêtes)
        for _ in range(int(4 + h / 45)):
            t = R.uniform(0.08, 0.6)
            onshade = R.random() < 0.6
            ex = tx + ((cx - tx) if onshade else -(cx - tx) * 0.9) * t * R.uniform(0.4, 1.0)
            ey = ty + h * t * R.uniform(0.6, 1.0)
            ww = R.uniform(4, 12) * (1.2 - haze * 0.5)
            hh = R.uniform(8, 26) * (1.2 - haze * 0.5)
            poly([(ex, ey), (ex + ww, ey + hh * 0.35), (ex + ww * 0.4, ey + hh), (ex - ww * 0.3, ey + hh * 0.6)], rock,
                 f' fill-opacity="{(0.6 if onshade else 0.38) * (1 - haze * 0.4):.2f}"')
        # Couloirs de neige sur la face éclairée
        for _ in range(int(h / 45)):
            t = R.uniform(0.08, 0.4)
            x0 = tx - (cx - tx) * t
            y0 = ty + h * t
            path(f"M{f(x0)} {f(y0)} q {f(R.uniform(-6, 6))} {f(h * 0.15)} {f(R.uniform(-10, 3))} {f(h * 0.3)}",
                 f' stroke="{mix("#9aa8b7", "#c6d0d9", haze)}" stroke-width="1" stroke-opacity="0.55" fill="none"')
        path(f"M{f(tx - (cx - tx) * 0.5)} {f(ty + h * 0.3)} L{f(tx)} {f(ty)}",
             f' stroke="#ffffff" stroke-width="1.4" stroke-opacity="{0.8 - haze * 0.4:.2f}" fill="none"')
        if glacier_x is not None and abs(tx - glacier_x) < 90:
            gx, gy = tx - 18, ty + h * 0.3
            tongue = jag((tx - h * 0.3, ty + h * 0.32), (tx + h * 0.05, ty + h * 0.12), 2, 0.1) + jag((tx + h * 0.12, ty + h * 0.3), (tx - 6, ty + h * 0.62), 2, 0.1)
            poly(tongue, "#c4dcea", ' fill-opacity="0.85"')
            for k in range(6):
                path(f"M{f(gx - h * 0.25 + k * h * 0.09)} {f(gy - 5)} l {f(h * 0.02)} 11",
                     ' stroke="#86a9c2" stroke-width="1.1" fill="none"')
    # Brume au pied : fond la chaîne dans la vallée
    hid = f"foot{len(defs)}"
    lin(hid, [(0, "#efeee9", 0), (1, "#efeee9", 0.92)], 0, y_base - 40, 0, y_base + foot, "userSpaceOnUse")
    parts.append(f'<rect x="-10" y="{f(y_base - 40)}" width="{W + 20}" height="{f(foot + 40)}" fill="url(#{hid})"/>')


def peaks_row(x0, x1, n, hmin, hmax, forced=()):
    xs = [x0 + (x1 - x0) * (i + R.uniform(0.2, 0.8)) / n for i in range(n)]
    pk = [(x, R.uniform(hmin, hmax)) for x in xs]
    for fx, fh in forced:
        pk = [p for p in pk if abs(p[0] - fx) > 70] + [(fx, fh)]
    return sorted(pk)


# --- Chaînes du fond au premier plan ---------------------------------------------------------------
gx, gy = P["grand_domaine"]
ox, oy = P["origin"]
hx, hy = P["haute_altitude"]
chain(300, peaks_row(-60, 1060, 9, 110, 200), 1.0, 120)
chain(hy + 20, peaks_row(-60, 1060, 7, 140, 230, [(hx + 30, 300)]), 0.7, 130, glacier_x=hx + 30)
# Col du Grand domaine : deux sommets marqués, creux au droit de la pastille
chain(gy + 70, [(gx - 230, 150), (gx - 130, 190), (gx + 140, 175), (gx + 260, 130), (gx + 420, 160)], 0.42, 120)
# Massif d'Altitude, derrière la station d'origine
chain(oy - 30, peaks_row(-60, 1060, 6, 150, 230, [(ox + 30, 280)]), 0.18, 110)

# --- Fond de vallée : courbes de niveau discrètes ------------------------------------------------------
for i in range(14):
    y = oy + 20 + i * 38
    d = f"M-20 {f(y)}"
    x = -20
    while x < W + 20:
        x2 = x + R.uniform(80, 160)
        d += f" Q{f((x + x2) / 2)} {f(y + R.uniform(-16, 16))} {f(x2)} {f(y + R.uniform(-5, 5))}"
        x = x2
    path(d, ' stroke="#b8b0a0" stroke-width="0.9" stroke-opacity="0.35" fill="none"')

# --- Lac gelé et rivière --------------------------------------------------------------------------
lin("ice", [(0, "#b9cfdd", 1), (1, "#dbe7ee", 1)], 0, 0, 1, 1)
lx, ly = 760, 1040
parts.append(f'<ellipse cx="{lx}" cy="{ly}" rx="150" ry="52" fill="url(#ice)" stroke="#9db6c6" stroke-width="2"/>')
for i in range(4):
    path(f"M{lx - 110 + i * 60} {ly - 18 + i * 8} l 40 -6", ' stroke="#ffffff" stroke-width="1.4" stroke-opacity="0.8" fill="none"')
river = f"M{lx - 140} {ly + 10} C 520 1100, 460 1160, 380 1310"
path(river, ' stroke="#a9c1d0" stroke-width="9" fill="none" stroke-linecap="round"')
path(river, ' stroke="#e6eef3" stroke-width="3" fill="none" stroke-linecap="round"')


# --- Forêts : sapins en grappes -------------------------------------------------------------------
def fir(x, y, s):
    poly([(x, y - s * 2.2), (x - s * 0.8, y), (x + s * 0.8, y)], "#2f4a3c")
    poly([(x, y - s * 2.2), (x + s * 0.8, y), (x + s * 0.15, y)], "#1f3529")
    poly([(x, y - s * 2.2), (x - s * 0.35, y - s * 1.2), (x + s * 0.1, y - s * 1.4)], "#f6f4ef", ' fill-opacity="0.9"')


def forest(cx, cy, rx, ry, n, s):
    pts = []
    for _ in range(n):
        a = R.uniform(0, math.tau)
        r = math.sqrt(R.random())
        pts.append((cx + math.cos(a) * rx * r, cy + math.sin(a) * ry * r))
    for x, y in sorted(pts, key=lambda p: p[1]):
        if any(math.hypot(x - px, y - py) < 46 for px, py in P.values()):
            continue
        fir(x, y, s * R.uniform(0.8, 1.2))


forest(130, 900, 130, 70, 70, 7)
forest(380, 1020, 120, 60, 55, 7.5)
forest(880, 860, 120, 70, 60, 6.5)
forest(600, 1180, 180, 60, 70, 8.5)
forest(150, 1180, 150, 70, 70, 9)
forest(300, 600, 110, 40, 35, 5)
forest(820, 650, 100, 36, 30, 5)
forest(560, 760, 90, 30, 25, 5.5)

# --- Routes : de la vallée (bas) vers chaque station ----------------------------------------------------
roads = [
    f"M520 1320 C 520 1200, 470 1100, {f(ox)} {f(oy + 30)}",
    f"M500 1200 C 380 1150, 300 1100, {f(P['alpage'][0])} {f(P['alpage'][1] + 20)}",
    f"M{f(ox + 20)} {f(oy + 20)} C 700 780, 760 600, {f(P['haute_altitude'][0])} {f(P['haute_altitude'][1] + 30)}",
    f"M{f(P['alpage'][0])} {f(P['alpage'][1])} C 140 700, 200 560, {f(P['grand_domaine'][0])} {f(P['grand_domaine'][1] + 30)}",
]
for d in roads:
    path(d, ' stroke="#8a7a66" stroke-width="5.5" stroke-opacity="0.55" fill="none" stroke-linecap="round"')
    path(d, ' stroke="#fbf8f1" stroke-width="2.6" fill="none" stroke-linecap="round" stroke-dasharray="9 6"')


# --- Hameaux : petits chalets autour des pastilles ----------------------------------------------------
def chalet(x, y, s):
    poly([(x - s, y), (x + s, y), (x + s, y - s * 0.9), (x - s, y - s * 0.9)], "#7a5236")
    poly([(x - s * 1.3, y - s * 0.8), (x, y - s * 1.7), (x + s * 1.3, y - s * 0.8)], "#f7f4ee")
    poly([(x, y - s * 1.7), (x + s * 1.3, y - s * 0.8), (x, y - s * 0.8)], "#c9d2db")
    parts.append(f'<rect x="{f(x - s * 0.3)}" y="{f(y - s * 0.6)}" width="{f(s * 0.6)}" height="{f(s * 0.35)}" fill="#f1c27a"/>')


for k, (x, y) in P.items():
    for _ in range(9):
        a = R.uniform(0, math.tau)
        r = R.uniform(30, 64)
        chalet(x + math.cos(a) * r, y + 24 + math.sin(a) * r * 0.45, R.uniform(5, 7.5))
for _ in range(10):
    chalet(R.uniform(440, 600), R.uniform(1220, 1290), R.uniform(6, 8))

# --- Halo doux autour des sites (zones de pastilles) ----------------------------------------------------
rad("spot", [(0, "#fffaf0", 0.55), (1, "#fffaf0", 0)], 0, 0, 1)
for k, (x, y) in P.items():
    parts.append(f'<ellipse cx="{f(x)}" cy="{f(y)}" rx="90" ry="60" fill="#fffaf0" fill-opacity="0.32"/>')

# --- Grain papier et vignettage ----------------------------------------------------------------------
for _ in range(900):
    x, y = R.uniform(0, W), R.uniform(0, H)
    parts.append(f'<circle cx="{f(x)}" cy="{f(y)}" r="{f(R.uniform(0.4, 1.1))}" fill="#6b5a44" fill-opacity="{R.uniform(0.05, 0.12):.2f}"/>')
rad("vig", [(0, "#000", 0), (0.65, "#000", 0), (1, "#2a1d10", 0.32)], W / 2, H * 0.5, 820)
parts.append(f'<rect width="{W}" height="{H}" fill="url(#vig)"/>')
# Cadre d'affiche : liseré crème et filet rouge alpin
parts.append(f'<rect x="14" y="14" width="{W - 28}" height="{H - 28}" fill="none" stroke="#f4eee2" stroke-width="10"/>')
parts.append(f'<rect x="24" y="24" width="{W - 48}" height="{H - 48}" fill="none" stroke="#a8232c" stroke-width="2.2"/>')

OUT.parent.mkdir(parents=True, exist_ok=True)
OUT.write_text(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}"><defs>{"".join(defs)}</defs>'
               + "".join(parts) + "</svg>\n", encoding="utf-8")
print(f"{OUT} : {OUT.stat().st_size // 1024} Ko")
