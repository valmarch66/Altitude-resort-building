#!/usr/bin/env python3
"""Génère les « cartes postales du jour » (étape 13, direction artistique d'affiche) en SVG statiques.

Une illustration par moment : matin doré, grand beau, heure dorée, nuit étoilée, jour de neige.
Aplats nets, sapins en strates chargées de neige, barres rocheuses sombres découpées sur la neige,
chalet rouge, ciel en dégradé. Aucun texte (le moteur SVG de Godot ne l'affiche pas) : le titre en
capitales est posé par-dessus (ui/waiting_room/postcard.gd).

Sortie : ui/waiting_room/postcard_<moment>.svg (importer="keep" : lus au vol par Image.load_svg_from_string).
Repère : viewBox 0 0 600 600 ; la vitre de la salle d'attente montre tout, le bilan du soir une bande.
Usage : python3 tools/gen_postcard.py
"""
import math
import pathlib
import random

OUT_DIR = pathlib.Path(__file__).resolve().parent.parent / "ui" / "waiting_room"

# Palette par moment : ciel (zénith, milieu, horizon), astre, neige au soleil / à l'ombre, chaîne
# lointaine (soleil / ombre), roche, sapins (clair / sombre), neige des sapins, fenêtres, astre (x, y, r).
MOMENTS = {
    "morning": {"sky": ("#3a69ad", "#9fc0df", "#f7d9a4"), "disc": "#fff3d2", "disc_at": (150, 262, 24),
                "lit": "#fcf2df", "shade": "#a7b5d4", "far": "#e9e2dc", "far_shade": "#b2bcd8",
                "rock": "#2f2c34", "fir": "#173b36", "fir_dark": "#0e2826", "fir_snow": "#fbf3e3",
                "window": "#ffd98a", "glow": 0.0, "stars": 0, "flakes": 0},
    "day": {"sky": ("#1c5cc4", "#5f9ae2", "#cfe3f6"), "disc": "#fffbea", "disc_at": (470, 96, 22),
            "lit": "#fcf9f1", "shade": "#a4bbe0", "far": "#eef2f8", "far_shade": "#b4c6e6",
            "rock": "#2b2c35", "fir": "#183d37", "fir_dark": "#0f2a28", "fir_snow": "#fdfbf4",
            "window": "#5a3a2a", "glow": 0.0, "stars": 0, "flakes": 0},
    "evening": {"sky": ("#34508f", "#d79c7c", "#f8c27d"), "disc": "#ffe2a6", "disc_at": (468, 282, 26),
                "lit": "#fde5c6", "shade": "#9ba2c8", "far": "#f1cdb4", "far_shade": "#9ea0c6",
                "rock": "#2c2533", "fir": "#1a3433", "fir_dark": "#102324", "fir_snow": "#fbe9d3",
                "window": "#ffd27a", "glow": 0.6, "stars": 0, "flakes": 0},
    "night": {"sky": ("#081130", "#16295a", "#30508c"), "disc": "#f4efd8", "disc_at": (420, 118, 30),
              "lit": "#c9d5ef", "shade": "#6a7cab", "far": "#8fa2cc", "far_shade": "#5a6b9a",
              "rock": "#131826", "fir": "#0d2027", "fir_dark": "#08161b", "fir_snow": "#d3ddf2",
              "window": "#ffcf6e", "glow": 1.0, "stars": 90, "flakes": 0},
    "snow": {"sky": ("#8a98ae", "#b6c0cf", "#d8dde5"), "disc": None, "disc_at": (0, 0, 0),
             "lit": "#f1f2f3", "shade": "#bcc5d3", "far": "#d0d6df", "far_shade": "#bcc4d1",
             "rock": "#4a4b55", "fir": "#2a4442", "fir_dark": "#1d3433", "fir_snow": "#f4f5f6",
             "window": "#ffd88c", "glow": 0.4, "stars": 0, "flakes": 140},
}


def f(v):
    return str(int(round(v))) if abs(v) >= 40 else (f"{v:.1f}".rstrip("0").rstrip(".") or "0")


class Card:
    def __init__(self):
        self.parts = []
        self.defs = []

    def poly(self, pts, fill, extra=""):
        d = "M" + " L".join(f"{f(x)} {f(y)}" for x, y in pts) + "Z"
        self.parts.append(f'<path d="{d}" fill="{fill}"{extra}/>')

    def circle(self, cx, cy, r, fill, extra=""):
        self.parts.append(f'<circle cx="{f(cx)}" cy="{f(cy)}" r="{f(r)}" fill="{fill}"{extra}/>')

    def rect(self, x, y, w, h, fill, extra=""):
        self.parts.append(f'<rect x="{f(x)}" y="{f(y)}" width="{f(w)}" height="{f(h)}" fill="{fill}"{extra}/>')

    def svg(self):
        return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 600 600" width="600" height="600">'
                f'<defs>{"".join(self.defs)}</defs>{"".join(self.parts)}</svg>\n')


def ridge_pts(x0, x1, base, peaks, rnd, step=14.0, rough=5.0):
    """Ligne de crête : maximum de pics triangulaires (x, hauteur, demi-largeur) + dents aléatoires."""
    pts = []
    x = x0
    while x <= x1 + 0.1:
        y = base
        for px, ph, pw in peaks:
            y = min(y, base - ph * max(0.0, 1.0 - abs(x - px) / pw))
        pts.append((x, y + rnd.uniform(-rough, rough) * (1 if y < base - 4 else 0)))
        x += step
    return pts


def fir(c, cx, base, h, p, rnd, tiers=6):
    """Sapin d'affiche : strates sombres à bord dentelé, chacune coiffée d'une calotte de neige."""
    w = h * 0.30
    c.rect(cx - h * 0.025, base - h * 0.08, h * 0.05, h * 0.1, "#2a1c16")
    for t in range(tiers):
        k = t / tiers                       # 0 en bas
        top = base - h * (0.30 + 0.70 * (t + 1) / tiers)
        bot = base - h * (0.06 + 0.78 * k)
        ww = w * (1.0 - 0.82 * k) * rnd.uniform(0.92, 1.06)
        teeth = 5
        pts = [(cx, top)]
        for i in range(teeth + 1):
            x = cx + ww - 2 * ww * i / teeth
            y = bot + (h * 0.035 if i % 2 == 0 else -h * 0.01)
            pts.append((x, y))
        c.poly(pts, p["fir_dark"] if t % 2 == 0 else p["fir"])
        # Neige : calotte qui couvre le haut de la strate et retombe en festons.
        sb = top + (bot - top) * 0.62
        sw = ww * 0.78
        snow = [(cx, top - 1)]
        for i in range(teeth + 1):
            x = cx + sw - 2 * sw * i / teeth
            y = sb + (h * 0.025 if i % 2 == 1 else -h * 0.008) + rnd.uniform(-1.5, 1.5)
            snow.append((x, y))
        c.poly(snow, p["fir_snow"])


def fir_row(c, x0, x1, base_fn, hmin, hmax, p, rnd, gap):
    x = x0
    while x < x1:
        fir(c, x, base_fn(x), rnd.uniform(hmin, hmax), p, rnd, tiers=4)
        x += gap * rnd.uniform(0.7, 1.2)


def build(name, p):
    rnd = random.Random(1313)
    c = Card()
    s0, s1, s2 = p["sky"]
    c.defs.append('<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">'
                  f'<stop offset="0" stop-color="{s0}"/><stop offset="0.38" stop-color="{s1}"/>'
                  f'<stop offset="0.6" stop-color="{s2}"/></linearGradient>')
    c.rect(0, 0, 600, 600, "url(#sky)")
    # Étoiles.
    for _ in range(p["stars"]):
        x, y = rnd.uniform(0, 600), rnd.uniform(0, 290) ** 1.0
        c.circle(x, y, rnd.choice([0.8, 1.0, 1.3, 1.8]), "#f4f1e6", f' fill-opacity="{rnd.uniform(0.5, 1):.2f}"')
    # Astre (soleil ou lune) avec halo en aplats concentriques.
    if p["disc"]:
        dx, dy, dr = p["disc_at"]
        for k, a in ((3.2, 0.10), (2.0, 0.16)):
            c.circle(dx, dy, dr * k, p["disc"], f' fill-opacity="{a}"')
        c.circle(dx, dy, dr, p["disc"])
    # Chaîne lointaine : aplat clair, versants à l'ombre en facettes.
    far_peaks = [(40, 70, 110), (175, 95, 120), (300, 60, 90), (520, 105, 130), (610, 60, 90)]
    far = ridge_pts(0, 600, 360, far_peaks, rnd, 12.0, 2.0)
    c.poly([(0, 600)] + far + [(600, 600)], p["far"])
    for px, ph, pw in far_peaks:
        top = (px, 360 - ph)
        c.poly([top, (px + pw * 0.85, 360), (px + pw * 0.15, 360), (px + 4, 360 - ph * 0.55)], p["far_shade"])
    # Grand sommet : face au soleil crème, face à l'ombre bleu-gris, arête nette.
    apex = (318, 128)
    left, right = (60, 430), (600, 400)
    lit_side = p["disc_at"][0] < 300 if p["disc"] else True
    ridge = [(318, 128), (300, 160), (286, 168), (262, 205), (250, 212), (214, 262), (150, 330), (60, 430)]
    shoulder = [(318, 128), (350, 170), (372, 176), (420, 236), (446, 246), (520, 322), (600, 360)]
    spine = [(318, 128), (322, 190), (314, 250), (326, 320), (318, 430)]
    face_l = ridge + [(318, 430)] + list(reversed(spine[1:-1]))
    face_r = shoulder + [(600, 430), (318, 430)] + list(reversed(spine[1:-1]))
    c.poly(face_l, p["lit"] if lit_side else p["shade"])
    c.poly(face_r, p["shade"] if lit_side else p["lit"])
    # Barres rocheuses sombres : couloirs effilés le long de la ligne de pente, puis deux bandes
    # horizontales brisées (vires) ; découpées net sur la neige.
    for i in range(16):
        side = i % 2
        line = ridge if side == 0 else shoulder
        t = rnd.uniform(0.08, 0.7)
        j = int(t * (len(line) - 1))
        a, b = line[j], line[j + 1]
        u = t * (len(line) - 1) - j
        x0, y0 = a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u
        ln = rnd.uniform(28, 75)
        wd = rnd.uniform(4, 11)
        dx = (8 if side == 0 else -8) * rnd.uniform(0.3, 1.2)
        c.poly([(x0 - wd * 0.5, y0 + 2), (x0 + wd * 0.5, y0 + 2), (x0 + dx + wd * 0.2, y0 + ln * 0.6),
                (x0 + dx * 1.4, y0 + ln), (x0 + dx - wd * 0.4, y0 + ln * 0.55)], p["rock"])
    for by, x_from, x_to in ((232, 236, 410), (292, 190, 470)):
        x = x_from
        while x < x_to:
            seg = rnd.uniform(14, 34)
            if rnd.random() < 0.72:
                th = rnd.uniform(4, 9)
                yy = by + (x - 318) * 0.05 + rnd.uniform(-4, 4)
                c.poly([(x, yy), (x + seg, yy + rnd.uniform(-2, 3)), (x + seg - 3, yy + th),
                        (x + 4, yy + th * 0.8)], p["rock"])
            x += seg + rnd.uniform(3, 10)
    # Pied du sommet : versant enneigé, combe et piste en S.
    hill = ridge_pts(0, 600, 470, [(120, 70, 240), (470, 50, 260)], rnd, 20.0, 0.0)
    c.poly([(0, 600)] + hill + [(600, 600)], p["lit"])
    c.poly([(330, 600), (420, 452), (520, 440), (600, 448), (600, 600)], p["shade"], ' fill-opacity="0.55"')
    # Traces de ski (fines lignes bleutées en S).
    c.parts.append(f'<path d="M300 300 C260 350 350 380 300 420 S250 480 290 530" fill="none" '
                   f'stroke="{p["shade"]}" stroke-width="2.4" stroke-linecap="round"/>')
    c.parts.append(f'<path d="M308 302 C272 352 362 384 312 424 S262 486 304 532" fill="none" '
                   f'stroke="{p["shade"]}" stroke-width="1.4" stroke-linecap="round" stroke-opacity="0.7"/>')
    # Forêt du milieu : rangée de petits sapins au pied du versant.
    fir_row(c, 330, 600, lambda x: 470 - 50 * max(0.0, 1 - abs(x - 470) / 260) + 22, 28, 46, p, rnd, 15)
    fir_row(c, 0, 150, lambda x: 470 - 70 * max(0.0, 1 - abs(x - 120) / 240) + 30, 26, 42, p, rnd, 14)
    # Chalet rouge (murs rouge alpin, toit chargé de neige, fenêtres).
    cx, cy = 214, 470
    c.rect(cx - 30, cy - 26, 60, 30, "#b8323a")
    c.rect(cx - 30, cy - 26, 60, 4, "#8e2229")
    c.poly([(cx - 46, cy - 20), (cx, cy - 58), (cx + 46, cy - 20)], "#4a2420")
    c.poly([(cx - 40, cy - 27), (cx, cy - 62), (cx + 40, cy - 27)], p["fir_snow"])
    for wx in (cx - 18, cx + 8):
        c.rect(wx, cy - 16, 10, 10, p["window"])
    if p["glow"] > 0:
        c.circle(cx, cy - 10, 46, p["window"], f' fill-opacity="{0.10 * p["glow"]:.2f}"')
    # Premier plan : grands sapins en strates sur les deux bords.
    for x, h in ((-6, 300), (52, 250), (104, 190), (560, 320), (500, 240), (452, 170)):
        fir(c, x, 612, h, p, rnd)
    # Neige qui tombe.
    for _ in range(p["flakes"]):
        c.circle(rnd.uniform(0, 600), rnd.uniform(0, 600), rnd.choice([1.0, 1.4, 2.0, 2.8]), "#ffffff",
                 f' fill-opacity="{rnd.uniform(0.55, 0.95):.2f}"')
    return c.svg()


IMPORT = """[remap]

importer="keep"
"""

if __name__ == "__main__":
    for name, pal in MOMENTS.items():
        path = OUT_DIR / f"postcard_{name}.svg"
        path.write_text(build(name, pal), encoding="utf-8")
        imp = path.with_suffix(".svg.import")
        if not imp.exists():
            imp.write_text(IMPORT, encoding="utf-8")
        print(f"{path.name} : {path.stat().st_size / 1024:.1f} Ko")
