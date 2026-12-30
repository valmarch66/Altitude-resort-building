"""Supermarché du village et projets de prestige (sim/firms.gd, sim/prestige.gd). Façade vers +z, origine au sol.
Les noms des façades sont posés par le jeu (render/signs.gd) : ici, seulement leurs panneaux."""
import math

import numpy as np

import batiments as B
import casino as C
from batiments import Wall, awning, chimney, frames, gable_fill, garland, planter, roof, snow_cap
from kit import UP, V
from publics import arc, corps, disque, fleche, marches, mobilier, mur, neuf, oriflamme, parvis, poteau, tour


def cagette(m, x, z, y=0., slot="door"):
    m.box(V(x - .34, y, z - .24), V(x + .34, y + .30, z + .24), "rail", .01 if B.FINE else 0)
    for k in range(8 if B.FINE else 0):
        c = V(x - .24 + (k % 4) * .16, y + .30, z - .10 + (k // 4) * .2)
        m.tube([c, c + UP * .09], [.075, .05], slot, 6)


def chariots(m, x, z, n):
    """File de chariots emboîtés sous un petit auvent."""
    for i in range(n if B.FINE else 0):
        q = x + i * .34
        for s in (-.27, .27):
            m.beam(V(q - .38, .95, z + s), V(q + .42, .82, z + s), .03, .03, "chrome")
            m.beam(V(q - .30, .42, z + s), V(q + .38, .50, z + s), .03, .03, "chrome")
            m.beam(V(q + .42, .82, z + s), V(q + .38, .50, z + s), .03, .03, "chrome")
            m.beam(V(q - .36, .12, z + s), V(q + .34, .12, z + s), .04, .04, "metal")
            m.beam(V(q - .38, .95, z + s), V(q - .30, .12, z + s), .03, .03, "chrome")
        m.beam(V(q - .42, 1.0, z - .28), V(q - .42, 1.0, z + .28), .05, .05, "fabric_a")
    for a in (x - .7, x + n * .34 + .4):
        for s in (-.55, .55):
            m.box(V(a - .06, 0, z + s - .06), V(a + .06, 2.1, z + s + .06), "beam")
    m.box(V(x - .95, 2.1, z - .85), V(x + n * .34 + .65, 2.2, z + .85), "siding")
    snow_cap(m, V(x + n * .17 - .15, 2.2, z), n * .17 + .8, .85, .20)


def sherpa():
    m = neuf(91)
    parvis(m, 11.2, 9.6, [(-10.6, 10.6, 1.9, 9.4)], "ground")
    m.push((-1.0, 0, -3.2))
    W, L = 17.6, 9.4
    ws, e, rg = corps(m, W, L, [
        (4.3, "stone", {"f": [("s", 2.7, .45, 4.4, 2.75, 4), ("s", 14.9, .45, 4.4, 2.75, 4), ("d", 7.6, 1.5, 2.7), ("d", 10.0, 1.5, 2.7)],
                        "r": [("s", 2.6, .8, 3.2, 2.3, 3), ("w", 7.2, 1.2, 1.2, 1.4)], "l": [("w", 2.4, 1.2, 1.2, 1.4), ("w", 6.8, 1.2, 1.2, 1.4)],
                        "b": [("w", u, 1.9, 1.5, .9) for u in (3, 8.8, 14.6)]}),
        (1.5, "siding", {})], 25, "x", side=1.1, front=1.2, back=1.2, purlins=7, gable=(1.5, .35, .95))
    f = ws[0]
    # Avant-corps à pignon au-dessus de l'entrée : charpente apparente et grand panneau.
    m.push((0, 0, L / 2 + 1.0))
    for x in (-3.6, 3.6):
        poteau(m, x, .7, 0, 5.2, .17, lien=1.0)
        m.box(V(x - .42, 0, .28), V(x + .42, 1.1, 1.12), "stone", .03 if B.FINE else 0)
    m.box(V(-4.4, 3.35, .86), V(4.4, 5.02, 1.10), "fabric_a", .03 if B.FINE else 0)
    m.box(V(-4.55, 3.22, .84), V(4.55, 3.36, 1.16), "beam")
    m.box(V(-4.55, 5.02, .84), V(4.55, 5.16, 1.16), "beam")
    g = Wall(m, (-4.2, 0, .80), (0, 0, 1))
    gable_fill(g, 8.4, 5.1, 4.2 * math.tan(math.radians(30)), "siding")
    roof(m, 8.4, 4.4, 5.1, 30, side=.7, front=1.5, back=1.6, thick=.36, purlins=5)
    m.pop()
    awning(f, 2.7, 3.35, 4.8, 1.3)
    awning(f, 14.9, 3.35, 4.8, 1.3)
    for u in (5.3, 12.3):
        f.lantern(u, 2.6)
    # Étals sous les vitrines, sapin et bûches en promotion.
    for i, s in enumerate(("door", "fabric_a", "letters", "trousers")):
        for k in (0, 1):
            cagette(m, -7.6 + i * .8, L / 2 + .75 + k * .52, .50 - k * .32, s)
    m.box(V(-8.1, 0, L / 2 + .3), V(-4.8, .50, L / 2 + 1.0), "beam", .02 if B.FINE else 0)
    for i in range(3):
        for k in range(3 - i):
            m.tube([V(5.2 + (k + i / 2) * .32, .20 + i * .27, L / 2 + .4), V(5.2 + (k + i / 2) * .32, .20 + i * .27, L / 2 + 1.0)], .15, "bark", 7)
    for x in (-5.4, 5.0):
        chimney(m, x, -1.4, e + 1.0, rg + .3) if x > 0 else m.box(V(x - 1.0, rg - 1.5, -2.6), V(x + 1.0, rg - .1, -1.2), "metal", .04 if B.FINE else 0)
    m.pop()
    chariots(m, 6.6, 3.6, 7)
    # Quai de livraison et parking.
    m.box(V(8.4, 0, -6.6), V(10.4, 1.0, -2.4), "stone", .03 if B.FINE else 0)
    m.box(V(8.2, 3.1, -6.8), V(10.7, 3.28, -2.2), "beam")
    snow_cap(m, V(9.45, 3.28, -4.5), 1.25, 2.3, .22)
    for x in np.arange(-10.0, 3.2, 2.7):
        m.box(V(x - .05, .055, 5.6), V(x + .05, .065, 9.2), "frame")
    mobilier(m, [], [(-10.4, 3.4), (3.8, 8.8)])
    return m


def pignon_vitre(m, f, W, e, t, ys, n=8, porte=1.6):
    """Pignon entièrement vitré, croisées de bois jusqu'au faîte (même principe que l'office de tourisme)."""
    h = lambda u: e + min(u, W - u) * t
    f.fill(0, 0, W, .5, "stone")
    d = -.12
    us = [W * i / n for i in range(n + 1)]
    for a, b in zip(us, us[1:]):
        top = lambda u: h(u) - .3
        for y0, y1 in zip(ys, ys[1:]):
            p0, p1 = min(y1, top(a)), min(y1, top(b))
            if max(p0, p1) <= y0:
                continue
            q = [(a, y0), (b, y0), (b, p1), (a, p0)]
            if min(p0, p1) <= y0:
                c = a + (b - a) * (y0 - p0) / (p1 - p0)
                q = [(c, y0), (b, y0), (b, p1)] if p1 > p0 else [(a, y0), (c, y0), (a, p0)]
            uv = [(u - a, v - y0) for u, v in q]
            (m.tri if len(q) == 3 else m.quad)(*[f.pt(u, v, d) for u, v in q], "shopglass", uv, x=float(m.rng.random()))
    for u in us:
        f.box(u - .10, 0, d - .05, u + .10, h(u) - .12, .10, "beam", .015)
    for y in ys[1:-1]:
        k = max(0, (y - e) / t)
        f.box(k, y - .09, d - .05, W - k, y + .09, .11, "beam", .015)
    for s in (0, 1):
        m.beam(f.pt(W * s, e, .0), f.pt(W / 2, h(W / 2), .0), .26, .42, "beam", up=f.n)
    f.box(W / 2 - porte - .2, 0, -.1, W / 2 + porte + .2, 2.9, .10, "beam")
    g = Wall(m, f.pt(0, 0, .36 if B.FINE else .10), f.n)
    for s in (-1, 0, 1):
        g.door(W / 2 + s * porte * .68, 0, porte * .60, 2.65)


def palais():
    """Palais des festivals : grande nef vitrée, deux ailes, perron et tapis rouge."""
    m = neuf(92)
    parvis(m, 11.4, 10.2, [(-4.0, 4.0, 4.2, 10.0), (-10.6, 10.6, 5.6, 7.4)])
    for s in (-1, 1):                                            # ailes basses à grandes baies
        m.push((s * 7.7, 0, -3.2))
        ws, e, rg = corps(m, 6.4, 9.6, [
            (4.2, "stone", {"f": [("s", 3.2, .5, 4.2, 2.9, 4)], "r" if s > 0 else "l": [("s", 2.8, .6, 3.0, 2.7, 3), ("s", 6.8, .6, 3.0, 2.7, 3)], "b": [("w", 3.2, 1.2, 1.6, 1.7)]}),
            (2.3, "plaster", {"f": [("w", u, .5, 1.2, 1.4) for u in (1.6, 4.8)], "r" if s > 0 else "l": [("w", u, .5, 1.2, 1.4) for u in (2.0, 4.8, 7.6)]})],
            28, "z", side=.8, front=1.3, back=.8, purlins=5)
        ws[0].lantern(.45, 2.6)
        ws[0].lantern(5.95, 2.6)
        m.pop()
    m.push((0, 0, -2.2))
    W, L, e, p = 11.6, 13.0, 5.4, 48
    t = math.tan(math.radians(p))
    ws = frames(m, -W / 2, W / 2, -L / 2, L / 2)
    for w in (ws[1], ws[3]):
        mur(w, L, 0, e, "stone", [("s", 1.9, .8, 2.0, 3.4, 2)])
    mur(ws[2], W, 0, e, "stone", [("w", 3.4, 1.2, 1.4, 1.8), ("w", 8.2, 1.2, 1.4, 1.8)])
    gable_fill(ws[2], W, e, W / 2 * t, "siding")
    pignon_vitre(m, ws[0], W, e, t, [.5, 2.95, e, 7.3, 9.2, 11.0], 10)
    f = ws[0]
    disque(f, W / 2, 7.9, .16, 1.55, "chrome", 1.30)              # étoile du festival
    for k in range(5):
        a = math.tau * k / 5 + math.pi / 2
        c, l, r_ = f.pt(W / 2, 7.9, .20), a - math.pi / 5, a + math.pi / 5
        P = lambda ang, q: f.pt(W / 2 + math.cos(ang) * q, 7.9 + math.sin(ang) * q, .20)
        m.quad(c, P(l, .44), P(a, 1.12), P(r_, .44), "chrome")
    rg = roof(m, W, L, e, p, side=1.3, front=3.0, back=.9, thick=.52, purlins=7)
    for x in (-5.5, 5.5):
        poteau(m, x, L / 2 + 2.4, 0, e - .6, .19, lien=1.3)
        m.box(V(x - .45, 0, L / 2 + 1.95), V(x + .45, 1.0, L / 2 + 2.85), "stone", .03 if B.FINE else 0)
        garland(m, V(x, 4.5, L / 2 + 2.5), V(0, 4.9, L / 2 + 2.6), .5)
    C.lanternon(m, 0, 1.0, rg + .1, .95, 1.5)
    m.pop()
    marches(m, -2.9, 2.9, 4.3, 3, .42, .42)
    for i in range(3):
        m.box(V(-1.3, .43 - .14 * i, 4.3 + .42 * i), V(1.3, .47 - .14 * i, 4.74 + .42 * i), "fabric_a")
    m.box(V(-1.3, .04, 5.5), V(1.3, .09, 9.9), "fabric_a")
    for s in (-1, 1):
        for z in (6.2, 7.6, 9.0):
            c = V(s * 1.7, .05, z)
            tour(m, c[0], c[2], [(.05, .16), (.12, .035), (.95, .035), (.98, .08), (1.06, 0)], "chrome", 7)
        for i, x in enumerate((5.6, 7.4, 9.2)):
            oriflamme(m, s * x, 8.6, ("fabric_a", "coat", "letters")[i], 6.2)
    mobilier(m, [(-7.4, 6.4, 180), (7.4, 6.4, 180)], [(-4.6, 9.2), (4.6, 9.2)])
    return m


def belvedere():
    """Tour panoramique : fût de bois et de pierre, salon tout en verre au-dessus des sapins, flèche."""
    m = neuf(93)
    parvis(m, 9.8, 9.8, [(-2.4, 2.4, 4.4, 9.6), (-8.8, 8.8, 5.8, 7.4)])
    n = 24 if B.FINE else 12
    # Pavillon rond d'accueil.
    tour(m, 0, 0, [(0, 6.1), (.9, 6.1), (.92, 5.8), (1.0, 5.75)], "stone", n)
    tour(m, 0, 0, [(.98, 5.6), (3.2, 5.6)], "shopglass", n)
    for k in range(n):
        a = math.tau * k / n
        c = V(math.sin(a) * 5.68, 0, math.cos(a) * 5.68)
        m.box(c + V(-.10, .9, -.10), c + V(.10, 3.3, .10), "beam")
    tour(m, 0, 0, [(3.15, 6.0), (3.45, 6.9), (3.60, 6.9), (3.62, 6.7)], "beam", n)
    tour(m, 0, 0, [(3.58, 6.75), (3.86, 6.6), (4.35, 4.6), (4.75, 2.4), (4.76, 2.2)], "snow", n)
    # Fût : pierre en bas, lames de bois montantes, bandeaux de cuivre.
    H = 25.5
    r = lambda y: 2.35 - .75 * math.sin(math.pi * min(1, max(0, (y - 4) / (H - 4))) ** .8) + .15
    ys = np.linspace(4, H, 9 if B.FINE else 5)
    tour(m, 0, 0, [(y, r(y)) for y in ys], "stone", n)
    for k in range(16 if B.FINE else 8):
        a0 = math.tau * k / (16 if B.FINE else 8)
        pts = []
        for y in np.linspace(4, H, 12 if B.FINE else 6):
            a = a0 + (y - 4) * .075
            q = r(y) + .16
            pts.append(V(math.sin(a) * q, y, math.cos(a) * q))
        for a, b in zip(pts, pts[1:]):
            m.beam(a, b, .20, .26, "siding", up=V(a[0], 0, a[2]))
    for y in (9.5, 15., 20.5):
        tour(m, 0, 0, [(y, r(y) + .05), (y + .05, r(y) + .36), (y + .35, r(y) + .36), (y + .4, r(y) + .05)], "chrome", n)
        tour(m, 0, 0, [(y + .36, r(y) + .34), (y + .48, r(y) + .26), (y + .56, r(y) + .05)], "snow", n)
    # Salon panoramique.
    y = H
    tour(m, 0, 0, [(y - 1.6, 2.0), (y - .2, 4.9), (y, 5.3), (y + .35, 5.3), (y + .36, 5.0)], "siding", n)
    tour(m, 0, 0, [(y + .35, 4.8), (y + 3.3, 5.2)], "shopglass", n)
    for k in range(n):
        a = math.tau * k / n
        d = V(math.sin(a), 0, math.cos(a))
        m.beam(d * 4.86 + UP * (y + .3), d * 5.26 + UP * (y + 3.35), .12, .12, "beam", up=d)
    tour(m, 0, 0, [(y + 1.35, 5.0), (y + 1.36, 5.08), (y + 1.44, 5.1), (y + 1.45, 5.0)], "beam", n)
    tour(m, 0, 0, [(y + .36, 5.3), (y + .38, 6.4), (y + .12, 6.4), (y + .05, 5.2)][::-1], "beam", n)                     # terrasse
    for q in (.75, 1.1, 1.42):
        tour(m, 0, 0, [(y + q, 6.28), (y + q + .01, 6.36), (y + q + .07, 6.36), (y + q + .08, 6.28)], "metal", n)
    for k in range(n):
        a = math.tau * (k + .5) / n
        d = V(math.sin(a), 0, math.cos(a)) * 6.32
        m.beam(d + UP * (y + .35), d + UP * (y + 1.45), .06, .06, "metal")
    y += 3.3
    tour(m, 0, 0, [(y - .05, 5.1), (y + .05, 6.5), (y + .30, 6.6), (y + .32, 6.4)], "beam", n)
    tour(m, 0, 0, [(y + .28, 6.55), (y + .62, 6.35), (y + 1.5, 4.4), (y + 2.6, 2.3), (y + 3.4, 1.15), (y + 3.5, 1.0)], "snow", n)
    tour(m, 0, 0, [(y + 3.3, 1.05), (y + 4.6, .85), (y + 4.7, 1.15), (y + 4.85, 1.15), (y + 4.9, .5)], "chrome", 12)
    tour(m, 0, 0, [(y + 4.8, .42), (y + 8.4, .10), (y + 11.2, .03), (y + 11.3, 0)], "chrome", 8)
    tour(m, 0, 0, [(y + 8.3, .0), (y + 8.4, .24), (y + 8.6, .24), (y + 8.7, 0)], "lamp", 8)
    # Entrée.
    w = Wall(m, (-2.2, 0, 5.75), (0, 0, 1))
    w.box(0, 0, -.6, 4.4, 3.1, .35, "beam", .02)
    for s in (-1, 1):
        Wall(m, w.pt(0, 0, .62 if B.FINE else .36), w.n).door(2.2 + s * .85, 0, 1.5, 2.5)
    w.box(-.5, 3.1, -.4, 4.9, 4.35, .60, "board", .03)
    snow_cap(m, w.pt(2.2, 4.35, .1), 2.75, .55, .2)
    for s in (-1, 1):
        oriflamme(m, s * 4.6, 8.4, "coat", 5.4)
    mobilier(m, [(-5.6, 7.6, 0), (5.0, 7.6, 0)], [(-3.4, 8.8), (3.4, 8.8)])
    return m


def palace():
    """Grand palace : six niveaux crépis, brisis d'ardoise, deux tours d'angle, marquise et jardin."""
    m = neuf(94)
    parvis(m, 11.6, 10.0, [(-3.4, 3.4, 4.0, 9.8), (-10.8, 10.8, 5.0, 8.4)])
    x0, x1, z0, z1 = -9.6, 9.6, -8.0, 2.4
    W, L = x1 - x0, z1 - z0
    ws = frames(m, x0, x1, z0, z1)
    fin = B.FINE
    H0, H, nf = 4.4, 3.15, 4
    simple = {"bars": 1, "snow": False, "deco": False}
    us = [W * (i + .5) / 7 for i in range(7)]
    ls = [L * (i + .5) / 4 for i in range(4)]
    mur(ws[0], W, 0, H0, "stone", [("s", u, .6, 1.7, 2.6, 2) for i, u in enumerate(us) if i != 3] + [("d", W / 2, 2.2, 3.1)])
    for w, l, q in ((ws[1], L, ls), (ws[3], L, ls), (ws[2], W, us)):
        B.fine(fin and w is not ws[2])
        mur(w, l, 0, H0, "stone", [("w", u, 1.1, 1.3, 2.0, simple) for u in q])
    B.fine(fin)
    f = ws[0]
    for i, u in enumerate(us):
        if i != 3:
            arc(f, u, 3.22, .85, "shopglass")
    for k in range(nf):
        y = H0 + k * H
        for w, l, q in ((ws[0], W, us), (ws[1], L, ls), (ws[3], L, ls), (ws[2], W, us)):
            B.fine(fin and w is not ws[2])
            big = w is ws[0] and k in (0, 2)
            mur(w, l, y, y + H, "plaster", [("w", u, .10 if big else .75, 1.35, 2.35 if big else 1.6, {"bars": 2 if big else 1, "snow": False, "deco": False, "box": w is ws[0] and k in (1, 3)}) for u in q])
        B.fine(fin)
        for w, l in ((ws[0], W), (ws[1], L), (ws[2], W), (ws[3], L)):
            C.bande(w, -.08, y - .14, l + .08, y + .12, .15, "ground")
        if k in (0, 2):                                         # balcons filants, garde-corps ouvragés
            m.box(V(x0 + .5, y + .02, z1), V(x1 - .5, y + .16, z1 + 1.15), "ground")
            C.balustrade(m, V(x0 + .65, 0, z1 + 1.0), V(x1 - .65, 0, z1 + 1.0), y + .14, .74)
            C.ampoules(m, [V(x, y - .06, z1 + 1.12) for x in np.arange(x0 + .9, x1 - .6, 1.1)], .06)
    y = H0 + nf * H
    C.corniche(m, x0, x1, z0, z1, y, .5, .46)
    C.brisis(m, x0 + .1, x1 - .1, z0 + .1, z1 - .1, y + .05, 3.2, 1.35)
    for u in us:
        C.oeil(m, x0 + u, y + 1.45, z1 - .35)
    for s in (-1, 1):                                          # tours d'angle à flèche
        x, z = s * 9.3, z1 - .3
        n = 16
        tour(m, x, z, [(0, 2.35), (1.0, 2.35), (1.02, 2.15), (H0, 2.15)], "stone", n)
        tour(m, x, z, [(H0, 2.1), (y + 2.6, 2.1)], "plaster", n)
        for k in range(nf + 1):
            yy = H0 + k * H
            tour(m, x, z, [(yy - .16, 2.1), (yy - .14, 2.34), (yy + .12, 2.34), (yy + .14, 2.1)], "ground", n)
            for a in (-.75, 0, .75) if k <= nf else ():
                d = V(math.sin(a + s * .35), 0, math.cos(a + s * .35))
                w = Wall(m, V(x, yy + .7, z) + d * 2.08 - np.cross(UP, d) * .42, d)
                w.box(-.10, -.10, 0, .94, 1.72, .07, "ground")
                w.glass(0, 0, .84, 1.6, .09, "glass")
        tour(m, x, z, [(y + 2.5, 2.1), (y + 2.6, 2.75), (y + 2.85, 2.75), (y + 2.9, 2.4)], "ground", n)
        tour(m, x, z, [(y + 2.8, 2.6), (y + 4.2, 1.9), (y + 6.6, .85), (y + 9.0, .12)], "roof", n)
        tour(m, x, z, [(y + 2.95, 2.72), (y + 3.25, 2.55), (y + 4.3, 2.0), (y + 5.6, 1.42), (y + 6.1, 1.12), (y + 6.12, 1.0)], "snow", n)
        C.epi(m, x, z, y + 8.9, 1.5)
    # Corps central et son dôme, enseigne en façade.
    f.box(W / 2 - 4.6, y - .95, 0, W / 2 + 4.6, y + .35, .42, "door", .03)
    C.lanternon(m, 0, (z0 + z1) / 2, y + 3.3, 1.35, 1.9)
    for x in (-5.6, 5.6):
        chimney(m, x, -4.6, y + 2.4, y + 5.2)
    # Marquise, marches, tapis, jardinières et drapeaux.
    marches(m, -2.3, 2.3, z1, 3, .30, .42)
    C.marquise(m, 0, z1, 3.75, 6.6, 3.4)
    m.box(V(-1.0, .03, z1 + 1.2), V(1.0, .09, 9.6), "fabric_a")
    for s in (-1, 1):
        for z in (4.8, 6.6, 8.4):
            planter(Wall(m, (s * 2.0 - .5, 0, z), (0, 0, 1)), .5, 0, 1.0)
        for x in (5.4, 7.6, 9.8):
            oriflamme(m, s * x, 9.0, "fabric_a" if x != 7.6 else "letters", 6.4)
        f.lantern(W / 2 + s * 1.7, 2.6)
    mobilier(m, [(-6.4, 7.4, 180), (6.4, 7.4, 180)], [(-4.2, 9.0), (4.2, 9.0), (-10.6, 6.0), (10.6, 6.0)])
    return m


GRANDS = {"sherpa": sherpa, "palais": palais, "belvedere": belvedere, "palace": palace}
