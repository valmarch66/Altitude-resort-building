#!/usr/bin/env python3
"""Génère le décor de la salle d'attente (écran de chargement) en SVG statique.

Sortie : ui/waiting_room/waiting_room.svg (lu par ui/loading_screen.gd et inliné dans le gabarit
web par tools/build_web_shell.py). Aucun texte dans le SVG (le moteur SVG de Godot n'affiche pas
le texte) : enseigne, tableau des départs, aiguilles et télécabines sont posés par-dessus.

Repère : viewBox -400 0 1800 1000. Le portrait (390 x 844) montre x 269..731 ; le paysage montre tout.
Les rectangles utiles aux couches dynamiques sont dans LAYOUT (recopiés dans loading_screen.gd et le gabarit).
Usage : python3 tools/gen_waiting_room.py
"""
import math
import pathlib
import random

R = random.Random(1450)
OUT = pathlib.Path(__file__).resolve().parent.parent / "ui" / "waiting_room" / "waiting_room.svg"

LAYOUT = {
    "glass": (314, 214, 372, 380),     # vitrage (x, y, w, h)
    "sign": (318, 70, 364, 100),       # plaque émaillée
    "board": (312, 640, 288, 104),     # tableau des départs
    "clock": (652, 692, 44),           # horloge (cx, cy, r)
    "cable": ((250, 318), (760, 512)), # câble montant (A en haut à gauche, B en bas à droite)
}

parts: list[str] = []
defs: list[str] = []


def f(v: float) -> str:
    return str(int(round(v))) if abs(v) >= 40 else (f"{v:.1f}".rstrip("0").rstrip(".") or "0")


def poly(pts, fill, extra=""):
    d = "M" + " L".join(f"{f(x)} {f(y)}" for x, y in pts) + "Z"
    parts.append(f'<path d="{d}" fill="{fill}"{extra}/>')


def rect(x, y, w, h, fill, extra=""):
    parts.append(f'<rect x="{f(x)}" y="{f(y)}" width="{f(w)}" height="{f(h)}" fill="{fill}"{extra}/>')


def lin(gid, stops, x1=0, y1=0, x2=0, y2=1, units=""):
    s = "".join(f'<stop offset="{o}" stop-color="{c}"' + (f' stop-opacity="{a}"' if a < 1 else "") + "/>"
                for o, c, a in stops)
    u = f' gradientUnits="{units}"' if units else ""
    defs.append(f'<linearGradient id="{gid}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}"{u}>{s}</linearGradient>')


def rad(gid, stops, cx, cy, r):
    s = "".join(f'<stop offset="{o}" stop-color="{c}"' + (f' stop-opacity="{a}"' if a < 1 else "") + "/>"
                for o, c, a in stops)
    defs.append(f'<radialGradient id="{gid}" cx="{f(cx)}" cy="{f(cy)}" r="{f(r)}" gradientUnits="userSpaceOnUse">{s}</radialGradient>')


def shade(hexcol, k):
    """Éclaircit (k > 0) ou assombrit (k < 0) une couleur #rrggbb."""
    c = [int(hexcol[i:i + 2], 16) for i in (1, 3, 5)]
    if k >= 0:
        c = [v + (255 - v) * k for v in c]
    else:
        c = [v * (1 + k) for v in c]
    return "#" + "".join(f"{int(max(0, min(255, v))):02x}" for v in c)


# --- Mur de planches ------------------------------------------------------------------------------
X0, X1 = -400, 1400
WALL_BOTTOM = 764
lin("plankShade", [(0, "#000", 0.42), (0.18, "#000", 0.08), (0.75, "#000", 0.0), (1, "#000", 0.25)])
lin("plankEdge", [(0, "#fff", 0.0), (0.5, "#fff", 0.06), (1, "#000", 0.18)], 0, 0, 1, 0)
x = X0
while x < X1:
    w = R.choice([54, 58, 62, 66])
    base = R.choice(["#6b4630", "#64412c", "#704b33", "#5d3d29", "#6e4934"])
    rect(x, 0, w, WALL_BOTTOM, base)
    # veinures : lignes ondulées très discrètes
    for _ in range(2):
        gx = x + R.uniform(6, w - 6)
        d = f"M{f(gx)} 0"
        y = 0.0
        while y < WALL_BOTTOM:
            y2 = y + R.uniform(150, 260)
            d += f" Q{f(gx + R.uniform(-5, 5))} {f((y + y2) / 2)} {f(gx + R.uniform(-2, 2))} {f(y2)}"
            y = y2
        parts.append(f'<path d="{d}" stroke="#3b2618" stroke-opacity="{R.uniform(0.18, 0.35):.2f}" '
                     f'stroke-width="{R.uniform(0.6, 1.4):.1f}" fill="none"/>')
    if R.random() < 0.5:  # nœud du bois
        ky = R.uniform(240, 700)
        kx = x + R.uniform(14, w - 14)
        parts.append(f'<ellipse cx="{f(kx)}" cy="{f(ky)}" rx="{f(R.uniform(3, 6))}" ry="{f(R.uniform(6, 11))}" '
                     f'fill="#3a2416" fill-opacity="0.55"/>')
    rect(x, 0, w, WALL_BOTTOM, "url(#plankEdge)")
    rect(x - 1, 0, 2.2, WALL_BOTTOM, "#24160e", ' fill-opacity="0.85"')
    x += w
rect(X0, 0, X1 - X0, WALL_BOTTOM, "url(#plankShade)")

# --- Poutre de plafond ----------------------------------------------------------------------------
lin("beam", [(0, "#2a1a10", 1), (0.7, "#4a3020", 1), (1, "#5e3e2a", 1)])
rect(X0, 0, X1 - X0, 44, "url(#beam)")
rect(X0, 42, X1 - X0, 3, "#1a100a", ' fill-opacity="0.6"')
for bx in range(-380, 1400, 230):
    poly([(bx, 44), (bx + 26, 44), (bx + 26, 58), (bx + 13, 66), (bx, 58)], "#3d2819")

# --- Lumière : lampe chaude au plafond, vignettage ------------------------------------------------------
rad("warm", [(0, "#ffc27a", 0.30), (0.6, "#ffb060", 0.08), (1, "#ffb060", 0.0)], 500, 880, 380)
rect(X0, 640, X1 - X0, 360, "url(#warm)")
rad("vignette", [(0, "#000", 0.0), (0.55, "#000", 0.0), (1, "#000", 0.5)], 500, 430, 820)
rect(X0, 0, X1 - X0, 1000, "url(#vignette)")
light_end = len(parts)
# --- Fenêtre : paysage --------------------------------------------------------------------------
gx, gy, gw, gh = LAYOUT["glass"]
defs.append(f'<clipPath id="glassClip"><rect x="{gx}" y="{gy}" width="{gw}" height="{gh}"/></clipPath>')
lin("sky", [(0, "#93a9c0", 1), (0.5, "#c3d0dc", 1), (1, "#e9eef3", 1)], 0, gy, 0, gy + 260, "userSpaceOnUse")
outside: list[str] = []
saved = parts
parts = outside
rect(gx - 10, gy - 10, gw + 20, gh + 20, "url(#sky)")
rad("sunHalo", [(0, "#fffaf0", 0.55), (1, "#fffaf0", 0.0)], 600, 250, 120)
rect(gx, gy, gw, 260, "url(#sunHalo)")


def ridge(x_a, x_b, y_base, amp, rough, seed_pts):
    """Ligne de crête par déplacement du point milieu, ancrée sur quelques sommets imposés."""
    pts = seed_pts[:]
    for _ in range(5):
        nxt = [pts[0]]
        for (xa, ya), (xb, yb) in zip(pts, pts[1:]):
            mx = (xa + xb) / 2
            my = (ya + yb) / 2 + R.uniform(-1, 1) * abs(xb - xa) * rough
            nxt += [(mx, my), (xb, yb)]
        pts = nxt
    return pts


def mountain(pts, base_y, lit, shadow, rock, rock_op, haze, haze_from):
    """Massif : face éclairée, versants à l'ombre (lumière de gauche), barres rocheuses, brume de pied."""
    poly(pts + [(pts[-1][0], base_y), (pts[0][0], base_y)], lit)
    # pics et creux
    ys = [p[1] for p in pts]
    peaks = [i for i in range(1, len(pts) - 1) if ys[i] < ys[i - 1] and ys[i] <= ys[i + 1]]
    big = [i for i in peaks if ys[i] < min(ys[max(0, i - 3):i + 4]) + 0.01]
    for i in big:
        # versant droit à l'ombre : de ce sommet jusqu'au creux suivant
        j = i
        while j + 1 < len(pts) and ys[j + 1] >= ys[j] - 0.5:
            j += 1
        if j - i < 2:
            continue
        top = pts[i:j + 1]
        # face à l'ombre : du sommet, une arête descend en biais vers la droite jusqu'au pied
        (x_i, y_i), (x_j, y_j) = pts[i], pts[j]
        ex = x_i + (x_j - x_i) * R.uniform(0.9, 1.4) + (base_y - y_i) * 0.35
        spur = [pts[i]]
        for k in range(1, 9):
            t = k / 8
            spur.append((x_i + (ex - x_i) * (t ** 0.7) + R.uniform(-2.5, 2.5), y_i + (base_y - y_i) * t))
        valley = []
        for k in range(1, 9):
            t = k / 8
            valley.append((x_j + R.uniform(-3, 3) + (base_y - y_j) * 0.55 * t, y_j + (base_y - y_j) * t))
        poly(top + valley + list(reversed(spur)), shadow)
        # couloirs et barres rocheuses sous le sommet
        for _ in range(R.randint(3, 6)):
            k = R.randint(i, max(i, j - 1))
            x0, y0 = pts[k]
            ln = R.uniform(6, 18)
            w0 = R.uniform(2.5, 6)
            dx = R.uniform(-4, 6)
            poly([(x0 - w0, y0 + 2), (x0 + w0, y0 + 2), (x0 + dx + 0.6, y0 + ln), (x0 + dx - 0.6, y0 + ln)],
                 rock, f' fill-opacity="{rock_op * R.uniform(0.5, 1):.2f}"')
    # éclats rocheux sur les faces éclairées
    for _ in range(int((pts[-1][0] - pts[0][0]) / 28)):
        k = R.randint(1, len(pts) - 2)
        x0, y0 = pts[k]
        y0 += R.uniform(4, 40)
        w0 = R.uniform(3, 10)
        h0 = R.uniform(2, 7)
        poly([(x0, y0), (x0 + w0, y0 + h0 * 0.3), (x0 + w0 * 0.6, y0 + h0), (x0 - w0 * 0.3, y0 + h0 * 0.7)],
             rock, f' fill-opacity="{rock_op * 0.55:.2f}"')
    lin(f"haze{int(base_y)}", [(0, haze, 0.0), (1, haze, 0.92)], 0, haze_from, 0, base_y, "userSpaceOnUse")
    poly(pts + [(pts[-1][0], base_y), (pts[0][0], base_y)], f"url(#haze{int(base_y)})")


# massif lointain
far = ridge(gx - 20, gx + gw + 20, 420, 0, 0.16,
            [(gx - 20, 352), (gx + 60, 318), (gx + 150, 286), (gx + 205, 300), (gx + 290, 262), (gx + gw + 20, 330)])
mountain(far, 470, "#e9eef4", "#b3c1d3", "#8a99ae", 0.45, "#d5dde6", 330)
# arête intermédiaire, plus proche et plus rocheuse
mid = ridge(gx - 20, gx + gw + 20, 470, 0, 0.13,
            [(gx - 20, 380), (gx + 70, 360), (gx + 120, 392), (gx + 210, 368), (gx + 300, 410), (gx + gw + 20, 430)])
mountain(mid, 540, "#fbfcfd", "#8698b0", "#3f4b59", 0.8, "#dfe5eb", 450)

# câbles et pylône (derrière la forêt la plus proche)
(ax, ay), (bx, by) = LAYOUT["cable"]


def cable_y(xx, off=0.0):
    t = (xx - ax) / (bx - ax)
    return ay + (by - ay) * t + off + 10 * math.sin(math.pi * t)  # légère flèche


px = 590
py = cable_y(px)
lin("pylon", [(0, "#5b6470", 1), (1, "#353c45", 1)], 0, 0, 1, 0)
poly([(px - 5, py + 6), (px + 5, py + 6), (px + 9, 600), (px - 9, 600)], "url(#pylon)")
for k in range(5):
    yy = py + 14 + k * 26
    parts.append(f'<path d="M{f(px - 5 - k)} {f(yy)} L{f(px + 6 + k)} {f(yy + 22)} M{f(px + 5 + k)} {f(yy)} '
                 f'L{f(px - 6 - k)} {f(yy + 22)}" stroke="#2c323a" stroke-width="1" fill="none" stroke-opacity="0.7"/>')
rect(px - 26, py - 2, 52, 6, "#3a414b")
for sx in (px - 22, px - 8, px + 8, px + 22):
    parts.append(f'<circle cx="{sx}" cy="{f(py + 5)}" r="3" fill="#20252b"/>')
for off in (0.0, 14.0):
    d = "M" + " L".join(f"{f(xx)} {f(cable_y(xx, off))}" for xx in range(ax, bx + 1, 15))
    parts.append(f'<path d="{d}" stroke="#262b31" stroke-width="1.6" fill="none"/>')

# versant boisé au premier plan
slope = ridge(gx - 20, gx + gw + 20, 0, 0, 0.05,
              [(gx - 20, 470), (gx + 120, 500), (gx + 260, 520), (gx + gw + 20, 545)])
lin("snowSlope", [(0, "#eef2f6", 1), (1, "#c3cfdc", 1)], 0, 470, 0, 600, "userSpaceOnUse")
poly(slope + [(gx + gw + 20, 620), (gx - 20, 620)], "url(#snowSlope)")


def fir(cx, base, h, col, snow):
    w = h * 0.42
    tiers = 3
    for t in range(tiers):
        f0 = t / tiers
        top = base - h + h * f0 * 0.75
        bot = base - h * (1 - f0) * 0.55 + h * 0.08 - (tiers - 1 - t) * 0.0
        bot = top + h * 0.42
        ww = w * (0.45 + 0.55 * (t + 1) / tiers)
        poly([(cx, top), (cx + ww * 0.55, bot - h * 0.06), (cx + ww, bot), (cx - ww, bot), (cx - ww * 0.55, bot - h * 0.06)], col)
        poly([(cx, top), (cx - ww * 0.55, bot - h * 0.06), (cx - ww * 0.9, bot - h * 0.02), (cx - ww * 0.35, bot - h * 0.12)],
             snow, ' fill-opacity="0.85"')
    rect(cx - h * 0.03, base - h * 0.05, h * 0.06, h * 0.08, "#2a1e17")


def slope_y(xx):
    for (x1_, y1_), (x2_, y2_) in zip(slope, slope[1:]):
        if x1_ <= xx <= x2_:
            return y1_ + (y2_ - y1_) * (xx - x1_) / max(1e-6, x2_ - x1_)
    return slope[-1][1]


# lisière de forêt : rangées de sapins de plus en plus grands vers le bas
for row in range(4):
    count = 18 + row * 3
    for k in range(count):
        xx = gx - 10 + (gw + 20) * (k + R.uniform(0.1, 0.9)) / count
        if row < 2 and abs(xx - 470) < 50:
            continue  # trouée de piste
        base = slope_y(xx) + 8 + row * 20 + R.uniform(-4, 6)
        h = (16 + row * 11) * R.uniform(0.75, 1.25)
        col = R.choice(["#173230", "#1c3b35", "#14292a", "#21443b"])
        fir(xx, base, h, shade(col, -0.1 * row), shade("#e3eaf0", -0.04 * row))
# brume froide au pied
lin("coldHaze", [(0, "#dbe4ec", 0.0), (1, "#dbe4ec", 0.18)], 0, 420, 0, 600, "userSpaceOnUse")
rect(gx, 420, gw, gh - 206, "url(#coldHaze)")
rect(gx, gy, gw, gh, "#cfe0f0", ' fill-opacity="0.10"')  # froid bleuté de dehors
parts = saved
parts.append(f'<g clip-path="url(#glassClip)">{"".join(outside)}</g>')
# vitrage : reflets et givre (le reste du vitrage ajouté par les couches dynamiques passe dessous)
inner_glass: list[str] = []
saved = parts
parts = inner_glass
lin("glassSheen", [(0, "#ffffff", 0.0), (0.45, "#ffffff", 0.0), (0.5, "#ffffff", 0.10), (0.56, "#ffffff", 0.0), (1, "#ffffff", 0.0)],
    gx, gy, gx + gw, gy + gh, "userSpaceOnUse")
rect(gx, gy, gw, gh, "url(#glassSheen)")
rad("frost", [(0, "#ffffff", 0.0), (0.72, "#ffffff", 0.0), (1, "#eef4fa", 0.55)], gx + gw / 2, gy + gh / 2, gw * 0.78)
rect(gx, gy, gw, gh, "url(#frost)")
parts = saved

frame_from = len(parts)
# --- Fenêtre : menuiserie ---------------------------------------------------------------------------
lin("frameWood", [(0, "#8a5d3b", 1), (0.5, "#7a5034", 1), (1, "#5c3a25", 1)])
fx, fy, fw, fh = gx - 18, gy - 18, gw + 36, gh + 36
rect(fx - 3, fy - 3, fw + 6, fh + 6, "none", ' stroke="#1e130c" stroke-opacity="0.35" stroke-width="10" rx="4"')  # ombre portée
# cadre (4 montants)
rect(fx, fy, fw, 18, "url(#frameWood)")
rect(fx, fy + fh - 18, fw, 18, "url(#frameWood)")
rect(fx, fy, 18, fh, "url(#frameWood)")
rect(fx + fw - 18, fy, 18, fh, "url(#frameWood)")
parts.append(f'<g clip-path="url(#glassClip)">{"".join(inner_glass)}</g>')
# croisillons : 3 x 3 carreaux, avec neige tassée au bas de chaque carreau
pane_w = (gw - 2 * 8) / 3
pane_h = (gh - 2 * 8) / 3
for i in range(3):
    for j in range(3):
        px0 = gx + i * (pane_w + 8)
        py0 = gy + j * (pane_h + 8)
        # congère au pied du carreau (côté extérieur)
        hh = R.uniform(7, 14)
        d = (f"M{f(px0)} {f(py0 + pane_h)} L{f(px0)} {f(py0 + pane_h - hh)} "
             f"Q{f(px0 + 6)} {f(py0 + pane_h - hh * 0.35)} {f(px0 + pane_w * 0.35)} {f(py0 + pane_h - hh * 0.25)} "
             f"Q{f(px0 + pane_w * 0.7)} {f(py0 + pane_h - hh * 0.05)} {f(px0 + pane_w - 4)} {f(py0 + pane_h - hh * 0.55)} "
             f"L{f(px0 + pane_w)} {f(py0 + pane_h - hh * 0.8)} L{f(px0 + pane_w)} {f(py0 + pane_h)}Z")
        parts.append(f'<path d="{d}" fill="#f4f7fa"/>')
        parts.append(f'<path d="{d}" fill="#9fb0c2" fill-opacity="0.25" transform="translate(0 3)"/>')
for i in (1, 2):
    xm = gx + i * (pane_w + 8) - 8
    rect(xm, gy, 8, gh, "url(#frameWood)")
    rect(xm, gy, 1.2, gh, "#a87a52", ' fill-opacity="0.8"')
for j in (1, 2):
    ym = gy + j * (pane_h + 8) - 8
    rect(gx, ym, gw, 8, "url(#frameWood)")
    rect(gx, ym, gw, 1.2, "#a87a52", ' fill-opacity="0.8"')
# arêtes éclairées du cadre
rect(fx, fy, fw, 2, "#b0845c", ' fill-opacity="0.7"')
rect(gx - 1, gy - 2, gw + 2, 2, "#1a100a", ' fill-opacity="0.5"')
# appui de fenêtre
lin("sill", [(0, "#a0714a", 1), (0.35, "#7f5536", 1), (1, "#4a2e1c", 1)])
rect(fx - 14, fy + fh, fw + 28, 16, "url(#sill)", ' rx="2"')
rect(fx - 10, fy + fh + 16, fw + 20, 8, "#1a100a", ' fill-opacity="0.45"')

# --- Plaque de l'enseigne (le texte est posé par-dessus) ---------------------------------------------
sx, sy, sw, sh = LAYOUT["sign"]
for cx_ in (sx + 40, sx + sw - 40):  # chaînettes
    parts.append(f'<path d="M{cx_} 58 L{cx_} {sy + 6}" stroke="#2b2018" stroke-width="2.2" stroke-dasharray="4 2.5"/>')
rect(sx + 3, sy + 5, sw, sh, "#150d08", ' fill-opacity="0.45" rx="12"')
lin("enamel", [(0, "#f6efe0", 1), (1, "#e7dcc6", 1)])
rect(sx, sy, sw, sh, "url(#enamel)", ' rx="12"')
rect(sx + 7, sy + 7, sw - 14, sh - 14, "none", ' rx="8" stroke="#a8232c" stroke-width="4.5"')
rect(sx + 13, sy + 13, sw - 26, sh - 26, "none", ' rx="5" stroke="#a8232c" stroke-width="1" stroke-opacity="0.7"')
for cx_, cy_ in ((sx + 7, sy + sh / 2), (sx + sw - 7, sy + sh / 2)):
    parts.append(f'<circle cx="{f(cx_)}" cy="{f(cy_)}" r="3.4" fill="#b48a4a" stroke="#6c4f24" stroke-width="0.8"/>')
# éclats d'émail
for _ in range(5):
    ex = R.uniform(sx + 4, sx + sw - 4)
    ey = R.choice([sy + R.uniform(2, 6), sy + sh - R.uniform(2, 6)])
    parts.append(f'<ellipse cx="{f(ex)}" cy="{f(ey)}" rx="{f(R.uniform(1.5, 3.5))}" ry="{f(R.uniform(1, 2))}" fill="#3b2e22" fill-opacity="0.55"/>')

# --- Tableau des départs (cadre laiton, fond ardoise) ------------------------------------------------
board_from = len(parts)
bx0, by0, bw0, bh0 = LAYOUT["board"]
rect(bx0 + 3, by0 + 5, bw0, bh0, "#150d08", ' fill-opacity="0.5" rx="5"')
lin("brass", [(0, "#e3c27e", 1), (0.5, "#b8904a", 1), (1, "#7d5e2c", 1)])
rect(bx0, by0, bw0, bh0, "url(#brass)", ' rx="5"')
lin("slate", [(0, "#1d252c", 1), (1, "#141a1f", 1)])
rect(bx0 + 6, by0 + 6, bw0 - 12, bh0 - 12, "url(#slate)", ' rx="2"')
for cx_, cy_ in ((bx0 + 3.2, by0 + 3.2), (bx0 + bw0 - 3.2, by0 + 3.2), (bx0 + 3.2, by0 + bh0 - 3.2), (bx0 + bw0 - 3.2, by0 + bh0 - 3.2)):
    parts.append(f'<circle cx="{f(cx_)}" cy="{f(cy_)}" r="1.6" fill="#5e4520"/>')
# lignes des volets (palettes)
for k in range(1, 4):
    yy = by0 + 6 + (bh0 - 12) * k / 4
    rect(bx0 + 10, yy, bw0 - 20, 0.8, "#000", ' fill-opacity="0.55"')
# jauge : rainure de la barre (le remplissage est dynamique)
rect(bx0 + 14, by0 + bh0 - 22, bw0 - 28, 7, "#0b0f12", ' rx="3.5"')
rect(bx0 + 14, by0 + bh0 - 22, bw0 - 28, 7, "none", ' rx="3.5" stroke="#6d5426" stroke-width="1"')

# --- Horloge de gare (cadran ; les aiguilles sont dynamiques) ------------------------------------------
ccx, ccy, cr = LAYOUT["clock"]
parts.append(f'<path d="M{ccx} {ccy - cr - 6} L{ccx} {ccy - cr - 30} L{ccx + 30} {ccy - cr - 30}" stroke="#2a2018" stroke-width="4" fill="none"/>')
parts.append(f'<circle cx="{ccx + 3}" cy="{ccy + 5}" r="{cr + 4}" fill="#150d08" fill-opacity="0.45"/>')
parts.append(f'<circle cx="{ccx}" cy="{ccy}" r="{cr + 4}" fill="url(#brass)"/>')
rad("dial", [(0, "#fbf8f1", 1), (0.85, "#efe8da", 1), (1, "#d8ceb8", 1)], ccx - 8, ccy - 10, cr * 1.2)
parts.append(f'<circle cx="{ccx}" cy="{ccy}" r="{cr}" fill="url(#dial)"/>')
for k in range(60):
    a = k * math.pi / 30
    big_tick = k % 5 == 0
    r1 = cr - (9 if big_tick else 4)
    r2 = cr - 2.5
    parts.append(f'<path d="M{f(ccx + math.sin(a) * r1)} {f(ccy - math.cos(a) * r1)} L{f(ccx + math.sin(a) * r2)} {f(ccy - math.cos(a) * r2)}" '
                 f'stroke="#1b1b1b" stroke-width="{3 if big_tick else 1}"/>')

board_to = len(parts)

# --- Soubassement en pierre ----------------------------------------------------------------------------
STONE_TOP, STONE_BOT = WALL_BOTTOM, 944
rect(X0, STONE_TOP, X1 - X0, STONE_BOT - STONE_TOP, "#3e3730")
lin("stoneShade", [(0, "#ffffff", 0.16), (0.4, "#ffffff", 0.0), (1, "#000000", 0.32)])
y = STONE_TOP + 4
while y < STONE_BOT - 6:
    hrow = R.uniform(30, 44)
    x = X0 + R.uniform(-30, 0)
    while x < X1:
        w = R.uniform(46, 96)
        h = hrow - R.uniform(3, 7)
        col = R.choice(["#6f655a", "#655c52", "#7a6f62", "#5c544b", "#83786a", "#6a6157", "#746a5d"])
        j = [R.uniform(-3, 3) for _ in range(8)]
        d = (f"M{f(x + 6 + j[0])} {f(y + j[1])} L{f(x + w - 6 + j[2])} {f(y + j[3])} "
             f"Q{f(x + w + 1)} {f(y + 2)} {f(x + w + j[4] * 0.5)} {f(y + h * 0.5)} "
             f"Q{f(x + w + 1)} {f(y + h)} {f(x + w - 8 + j[5])} {f(y + h + j[6] * 0.5)} "
             f"L{f(x + 8 + j[7])} {f(y + h)} Q{f(x - 1)} {f(y + h)} {f(x)} {f(y + h * 0.5)} Q{f(x - 1)} {f(y)} {f(x + 6 + j[0])} {f(y + j[1])}Z")
        parts.append(f'<path d="{d}" fill="{col}"/>')
        x += w + R.uniform(3, 6)
    y += hrow
# lisse en bois au-dessus de la pierre
lin("rail", [(0, "#9a6c45", 1), (0.4, "#6e4a30", 1), (1, "#3a2517", 1)])
rect(X0, WALL_BOTTOM - 8, X1 - X0, 16, "url(#rail)")
lin("stoneDark", [(0, "#000", 0.35), (0.3, "#000", 0.0), (1, "#000", 0.3)])
rect(X0, STONE_TOP + 8, X1 - X0, STONE_BOT - STONE_TOP - 8, "url(#stoneDark)")

# --- Plancher ----------------------------------------------------------------------------------------
lin("floor", [(0, "#3d2719", 1), (1, "#22150d", 1)], 0, STONE_BOT, 0, 1000, "userSpaceOnUse")
rect(X0, STONE_BOT, X1 - X0, 1000 - STONE_BOT, "url(#floor)")
for k, yy in enumerate((STONE_BOT + 14, STONE_BOT + 32, STONE_BOT + 54)):
    rect(X0, yy, X1 - X0, 1.2, "#120a05", ' fill-opacity="0.6"')
rect(X0, STONE_BOT, X1 - X0, 3, "#120a05", ' fill-opacity="0.7"')

# --- Skis appuyés au mur (à gauche de la fenêtre) ------------------------------------------------------
def ski_pair(x_bot, y_bot, height, lean, col, tip):
    for k, dx in enumerate((0, 9)):
        xb = x_bot + dx
        xt = xb + lean
        yt = y_bot - height
        lin(f"ski{int(x_bot)}{k}", [(0, shade(col, 0.25), 1), (1, shade(col, -0.25), 1)], 0, 0, 1, 0)
        poly([(xt - 3, yt + 10), (xt, yt - 6), (xt + 4, yt + 8), (xb + 4, y_bot), (xb - 3, y_bot)], f"url(#ski{int(x_bot)}{k})")
        poly([(xt - 3, yt + 10), (xt, yt - 6), (xt + 4, yt + 8)], tip)
        rect(xt + (xb - xt) * 0.62 - 4, yt + height * 0.62 - 3, 9, 12, "#2d3238")
    parts.append(f'<path d="M{f(x_bot - 6)} {f(y_bot)} L{f(x_bot - 6 + lean * 0.7)} {f(y_bot - height * 0.75)}" stroke="#c9ccd0" stroke-width="2"/>')


ski_pair(262, 936, 280, 18, "#2b3f57", "#d9dde2")
ski_pair(228, 936, 300, 22, "#7a2026", "#e6e1d6")
ski_pair(-120, 936, 290, 20, "#d3c7a8", "#2b2b2b")

# --- Banc en bois ------------------------------------------------------------------------------------
lin("benchTop", [(0, "#a87c52", 1), (1, "#6a4528", 1)])
lin("benchBack", [(0, "#8a6040", 1), (1, "#5a3a24", 1)])
BX0, BX1 = 300, 720
for k in range(3):  # lattes du dossier
    yy = 780 + k * 15
    rect(BX0, yy, BX1 - BX0, 11, "url(#benchBack)", ' rx="2"')
    rect(BX0, yy + 11, BX1 - BX0, 2.5, "#140c07", ' fill-opacity="0.5"')
for xx in (BX0 + 20, BX1 - 34):  # montants
    rect(xx, 776, 14, 150, "#3b2616")
rect(BX0 - 10, 838, BX1 - BX0 + 20, 16, "url(#benchTop)", ' rx="3"')
rect(BX0 - 10, 854, BX1 - BX0 + 20, 10, "#3d2817")
rect(BX0 - 6, 864, BX1 - BX0 + 12, 6, "#140c07", ' fill-opacity="0.5"')
for xx in (BX0 + 4, BX1 - 18):  # pieds
    poly([(xx, 864), (xx + 14, 864), (xx + 16, 942), (xx - 2, 942)], "#33200f")
rect(BX0 - 20, 940, BX1 - BX0 + 40, 6, "#000", ' fill-opacity="0.35" rx="3"')
# plaid écossais rouge posé sur le banc (côté droit)
lin("plaid", [(0, "#b3262f", 1), (1, "#7d1820", 1)])
d = "M600 836 Q640 826 690 834 L700 840 Q706 870 698 905 Q680 912 662 900 Q648 884 640 862 Q620 852 598 852Z"
parts.append(f'<path d="{d}" fill="url(#plaid)"/>')
for k in range(4):
    xx = 612 + k * 22
    parts.append(f'<path d="M{xx} 834 Q{xx + 6} 868 {xx + 2} 904" stroke="#2a0a0d" stroke-opacity="0.35" stroke-width="3" fill="none"/>')
for yy in (846, 866, 886):
    parts.append(f'<path d="M604 {yy} Q650 {yy - 6} 700 {yy}" stroke="#e8c9a0" stroke-opacity="0.35" stroke-width="1.5" fill="none"/>')
# sac à dos / thermos sur le banc à gauche
rect(352, 806, 14, 32, "#3c5a4a", ' rx="3"')
rect(352, 802, 14, 6, "#9aa3a8", ' rx="2"')

# --- Décor latéral (visible en paysage) ----------------------------------------------------------------
# affiche encadrée à gauche
rect(-6, 250, 190, 270, "#1a100a", ' fill-opacity="0.45"')
rect(-12, 244, 190, 270, "#2e2015")
rect(-4, 252, 174, 254, "#e9dfc9")
poly([(-4, 430), (40, 360), (70, 390), (110, 320), (170, 410), (170, 506), (-4, 506)], "#355a78")
poly([(40, 360), (55, 382), (48, 380), (35, 372)], "#f4efe4")
poly([(110, 320), (128, 348), (112, 344), (100, 336)], "#f4efe4")
poly([(-4, 470), (60, 450), (170, 476), (170, 506), (-4, 506)], "#f4efe4")
rect(10, 270, 146, 26, "#a8232c")
# poêle en fonte à droite
rad("stoveGlow", [(0, "#ffb15c", 0.55), (1, "#ffb15c", 0.0)], 1060, 860, 200)
rect(860, 640, 400, 320, "url(#stoveGlow)")
rect(1010, 760, 100, 150, "#22201e", ' rx="8"')
rect(1030, 800, 60, 50, "#120c08", ' rx="4"')
rect(1036, 806, 48, 38, "#e07a2a", ' rx="3"')
rect(1036, 826, 48, 18, "#ffb64d", ' rx="3"')
rect(1048, 300, 24, 460, "#26221f")
for k in range(5):
    parts.append(f'<ellipse cx="{1140 + (k % 2) * 30}" cy="{f(930 - k * 14)}" rx="26" ry="8" fill="#6b4a30" stroke="#3a2617"/>')
# lanterne murale
rect(900, 360, 30, 46, "#2b2620", ' rx="4"')
rad("lantern", [(0, "#ffd894", 0.9), (1, "#ffd894", 0.0)], 915, 384, 70)
frame_to = len(parts)
parts.append('<circle cx="915" cy="384" r="70" fill="url(#lantern)"/>')

rad("warm2", [(0, "#ffc27a", 0.22), (1, "#ffb060", 0.0)], 500, 900, 420)
rect(X0, 640, X1 - X0, 360, "url(#warm2)")
lin("floorDark", [(0, "#000", 0.0), (1, "#000", 0.45)], 0, 700, 0, 1000, "userSpaceOnUse")
rect(X0, 700, X1 - X0, 300, "url(#floorDark)")
# suspension
parts.append('<path d="M500 44 L500 52" stroke="#1a120c" stroke-width="2"/>')

svg = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="-400 0 1800 1000" width="1800" height="1000" '
       'preserveAspectRatio="xMidYMid slice">'
       f'<defs>{"".join(defs)}</defs>{"".join(parts)}</svg>\n')
OUT.parent.mkdir(parents=True, exist_ok=True)
OUT.write_text(svg, encoding="utf-8")
print(f"{OUT} : {len(svg) / 1024:.1f} Ko")
# Variante de l'écran titre : sans tableau des départs ni horloge (le menu prend leur place).
title_parts = parts[:board_from] + parts[board_to:]
svg_title = svg.replace("".join(parts), "".join(title_parts))
(OUT.parent / "waiting_room_title.svg").write_text(svg_title, encoding="utf-8")

# --- Gabarit web : la même salle d'attente pendant le téléchargement du jeu ---------------------------
root_dir = OUT.parent.parent.parent
# Les télécabines et la neige passent DERRIÈRE la menuiserie : la couche dynamique s'insère avant le cadre.
DYN_MARK = "<!--%%WINDOW_DYN%%-->"
web_parts = parts[:frame_from] + [DYN_MARK] + parts[frame_from:]
inner = f'<defs>{"".join(defs)}</defs>{"".join(web_parts)}'
# Godot : la menuiserie seule (cadre, croisillons, reflets), dessinée par-dessus les télécabines.
front_svg = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="-400 0 1800 1000" width="1800" height="1000">'
             f'<defs>{"".join(defs)}</defs>{"".join(parts[frame_from:frame_to])}</svg>\n')
(OUT.parent / "window_front.svg").write_text(front_svg, encoding="utf-8")
cabin = (OUT.parent / "cabin.svg").read_text(encoding="utf-8")
cabin_inner = cabin[cabin.index(">") + 1:cabin.rindex("</svg>")]
tpl = (root_dir / "web" / "shell_template.html").read_text(encoding="utf-8")
dyn = ('<g clip-path="url(#glassClip)"><g id="snowFar"></g><g id="cabUp">%%CABIN%%</g>'
       '<g id="cabDown">%%CABIN%%</g><g id="snowNear"></g></g>')
shell = tpl.replace("%%ROOM%%", inner.replace(DYN_MARK, dyn)).replace("%%CABIN%%", cabin_inner)
(root_dir / "web" / "altitude_shell.html").write_text(shell, encoding="utf-8")
print(f"web/altitude_shell.html : {len(shell) / 1024:.1f} Ko")
