"""Bâtiments publics du Hameau, dans le style du village. Façade principale vers +z, origine au sol, parvis compris.
Les teintes propres à chaque équipement (drapeaux, portes, bennes...) viennent de sa ligne de palette (render/civic_look.gd)."""
import math

import numpy as np

import batiments as B
import decor as D
from batiments import Wall, awning, chimney, frames, gable_fill, garland, lettres, planter, quoins, roof, skis, snow_cap, wreath
from kit import UP, V, Mesh, unit


def neuf(seed):
    m = Mesh(seed)
    m.coarse = not B.FINE
    return m


# ------------------------------------------------------------------------------------------------ outils
def mur(w, L, y0, y1, slot, ops=()):
    """Pan de mur et ses ouvertures : ("w", axe, appui, l, h, options), ("d", axe, l, h), ("s", axe, appui, l, h, travées), ("g", axe, l, h)."""
    holes = []
    for o in ops:
        u, v, a, h = (o[1], o[2], o[3], o[4]) if o[0] in "ws" else (o[1], 0., o[2], o[3])
        holes.append((u - a / 2, y0 + v, u + a / 2, y0 + v + h))
    w.fill(0, y0, L, y1, slot, holes, .25)
    for o, (a, c, b, d) in zip(ops, holes):
        u = o[1]
        if o[0] == "w":
            w.window(u, c, b - a, d - c, **{"shutters": False, "deco": slot == "plaster", **(o[5] if len(o) > 5 else {})})
        elif o[0] == "d":
            w.door(u, c, b - a, d - c)
        elif o[0] == "s":
            baie(w, a, c, b, d, o[5])
        else:
            porte_garage(w, a, c, b, d)


def baie(w, a, c, b, d, n, bar=.72, slot="shopglass"):
    """Grande baie vitrée à montants de bois."""
    if not B.FINE:
        w.rect(a - .1, c - .1, b + .1, d + .1, .03, "beam")
        for k in range(n):
            w.glass(a + (b - a) * k / n + .05, c + .03, a + (b - a) * (k + 1) / n - .05, d - .03, .06, slot)
        return
    w.glass(a, c, b, d, -.22, slot)
    for k in range(n + 1):
        x = a + (b - a) * k / n
        w.box(max(a, x - .05), c, -.24, min(b, x + .05), d, -.10, "beam", .01)
    if bar:
        w.box(a, c + (d - c) * bar, -.24, b, c + (d - c) * bar + .07, -.10, "beam")
    w.box(a - .1, c - .1, -.25, b + .1, c, .10, "ground", .015)
    w.box(a - .1, d, -.02, b + .1, d + .18, .08, "beam", .015)


def porte_garage(w, a, c, b, d):
    k = -.20 if B.FINE else .04
    w.rect(a, c, b, d, k, "door")
    n = 5
    for i in range(1, n):
        y = c + (d - c) * i / n
        w.box(a, y - .025, k, b, y + .025, k + .03, "frame" if i == 0 else "door")
    y0, y1 = c + (d - c) * 3 / n + .08, c + (d - c) * 4 / n - .08
    for i in range(4):
        w.glass(a + (b - a) * (i + .12) / 4, y0, a + (b - a) * (i + .88) / 4, y1, k + .035)
    w.box((a + b) / 2 - .2, c + .55, k, (a + b) / 2 + .2, c + .62, k + .07, "chrome")
    w.box(a - .14, c, -.02, a, d + .16, .08, "ground", .015)
    w.box(b, c, -.02, b + .14, d + .16, .08, "ground", .015)
    w.box(a - .14, d, -.02, b + .14, d + .22, .10, "ground", .015)


def disque(w, u, v, d, r, slot, r0=0., a0=0., a1=math.tau, n=20):
    """Disque ou couronne posé sur un mur."""
    if not B.FINE:
        n = max(6, n // 2)
    p = lambda t, q: w.pt(u + math.cos(t) * q, v + math.sin(t) * q, d)
    for i in range(n):
        s, t = a0 + (a1 - a0) * i / n, a0 + (a1 - a0) * (i + 1) / n
        if r0 > 0:
            w.m.quad(p(s, r0), p(s, r), p(t, r), p(t, r0), slot)
        else:
            w.m.tri(p(s, 0), p(s, r), p(t, r), slot)


def arc(w, u, v, r, vitre="glass"):
    """Imposte cintrée au-dessus d'une baie."""
    disque(w, u, v, .035, r + .20, "ground", r - .01, 0, math.pi)
    disque(w, u, v, .030, r, "frame", 0, 0, math.pi)
    n = 4
    for i in range(n):
        disque(w, u, v, .045, r - .07, vitre, .10, math.pi * i / n + .05, math.pi * (i + 1) / n - .05, 6)
    w.box(u - .12, v + r + .02, 0, u + .12, v + r + .34, .09, "ground", .015)


def horloge(w, u, v, r, d=.06):
    disque(w, u, v, d, r * 1.16, "beam")
    disque(w, u, v, d + .02, r * 1.08, "letters", r * .98)
    disque(w, u, v, d + .02, r, "frame")
    for i in range(12):
        t = math.tau * i / 12
        q = r * (.80 if i % 3 else .74)
        a, b = w.pt(u + math.cos(t) * q, v + math.sin(t) * q, d + .035), w.pt(u + math.cos(t) * r * .92, v + math.sin(t) * r * .92, d + .035)
        w.m.beam(a, b, .05 * r, .02, "tyre", up=w.n)
    c = w.pt(u, v, d + .05)
    for t, l, g in ((math.radians(68), .74, .06), (math.radians(150), .52, .09)):
        e = w.pt(u + math.cos(t) * r * l, v + math.sin(t) * r * l, d + .05)
        s = unit(np.cross(w.n, e - c)) * g * r
        w.m.quad(c - s, e - s * .5, e + s * .5, c + s, "tyre")


def tour(m, x, z, prof, slot, n=16):
    """Révolution lissée autour d'un axe vertical : prof = [(y, rayon)...], du bas vers le haut."""
    if not B.FINE:
        n = max(6, n // 2)
    f = lambda i, j: V(x + math.cos(math.tau * i / n) * prof[j][1], prof[j][0], z - math.sin(math.tau * i / n) * prof[j][1])
    m.surface(f, n, len(prof) - 1, slot, x=lambda i, j: .25)


def pans(m, x, z, r0, y0, r1, y1, slot, n=8, ph=.5, x_=0.):
    """Tronc de pyramide à n pans francs."""
    P = lambda k, r, y: V(x + math.cos((k + ph) * math.tau / n) * r, y, z - math.sin((k + ph) * math.tau / n) * r)
    for k in range(n):
        if r1 < .02:
            m.tri(P(k, r0, y0), P(k + 1, r0, y0), V(x, y1, z), slot, x=x_)
        elif r0 < .02:
            m.tri(V(x, y0, z), P(k + 1, r1, y1), P(k, r1, y1), slot, x=x_)
        else:
            m.quad(P(k, r0, y0), P(k + 1, r0, y0), P(k + 1, r1, y1), P(k, r1, y1), slot, x=x_)
    return P


def fleche(m, x, z, r, y, h, n=4):
    """Flèche à pans : dessous de bois, neige épaisse, pointe d'ardoise, épi doré. r : rayon aux angles."""
    pans(m, x, z, .01, y - .02, r, y, "beam", n)
    pans(m, x, z, r, y, r * 1.02, y + .16, "beam", n)
    pans(m, x, z, r * 1.05, y + .10, r * .98, y + .34, "snow", n, x_=.2)
    pans(m, x, z, r * .98, y + .34, r * .40, y + h * .62, "snow", n, x_=.25)
    pans(m, x, z, r * .36, y + h * .60, .0, y + h, "roof", n)
    tour(m, x, z, [(y + h - .15, .05), (y + h + .25, .04), (y + h + .30, .11), (y + h + .42, .13), (y + h + .54, .08), (y + h + 1.1, .01)], "letters", 8)


def corps(m, W, L, lv, pitch, ridge="z", side=.95, front=1.1, back=.7, gslot="siding", thick=.42, angles="ground", purlins=5, ornate=True, toit=True, gable=()):
    """Volume complet : niveaux [(hauteur, matière, {f, r, b, l: ouvertures})], bandeaux, angles, pignons, toit.
    Renvoie les 4 murs, la hauteur de l'égout et celle du faîte."""
    x0, x1, z0, z1 = -W / 2, W / 2, -L / 2, L / 2
    ws = frames(m, x0, x1, z0, z1)
    ln = (W, L, W, L)
    y = 0.
    for i, (h, slot, ops) in enumerate(lv):
        for w, q, k in zip(ws, ln, "frbl"):
            mur(w, q, y, y + h, slot, ops.get(k, ()))
            if i:
                w.box(-.09, y - .12, -.1, q + .09, y + .12, .11, "ground" if slot == "plaster" else "beam", .025)
        if slot == "siding" or angles == "beam":
            for x in (x0, x1):
                for z in (z0, z1):
                    m.box(V(x - .13, y, z - .13), V(x + .13, y + h, z + .13), "beam", .025 if B.FINE else 0)
        y += h
    if angles == "ground":
        k = sum(h for h, s, _ in lv if s != "siding")
        if k > 0:
            quoins(m, x0, x1, z0, z1, k)
    if not toit:
        return ws, y, y
    span = W if ridge == "z" else L
    gh = span / 2 * math.tan(math.radians(pitch))
    for w in (ws[0], ws[2]) if ridge == "z" else (ws[1], ws[3]):
        gable_fill(w, span, y, gh, gslot)
        w.box(-.05, y - .12, -.05, span + .05, y + .12, .09, "beam", .02)
        if gable:
            w.box(span / 2 - gable[0] / 2 - .18, y + gable[1] - .15, 0, span / 2 + gable[0] / 2 + .18, y + gable[1] + gable[2] + .16, .08, "beam")
            Wall(m, w.pt(0, 0, .24), w.n).window(span / 2, y + gable[1], gable[0], gable[2], shutters=False)
    if ridge == "x":
        m.push((0, 0, 0), 90)
    rg = roof(m, span, L if ridge == "z" else W, y, pitch, side=side, front=front, back=back, thick=thick, purlins=purlins, ornate=ornate)
    if ridge == "x":
        m.pop()
    return ws, y, rg


def parvis(m, hx, hz, chemins=(), slot="pave", neige=True):
    """Terrasse de pierre qui rattrape la pente ; le tour est enneigé, les chemins (x0, x1, z0, z1) sont déneigés."""
    m.box(V(-hx, -1.6, -hz), V(hx, .02, hz), "stone", .0, ((1, 1), (1, -1)))
    m.grid(V(-hx, .02, hz), V(hx, .02, hz), V(hx, .02, -hz), V(-hx, .02, -hz), "snow" if chemins else slot, 1.8 if B.FINE else 6)
    for a, b, c, d in chemins:
        m.grid(V(a, .05, d), V(b, .05, d), V(b, .05, c), V(a, .05, c), slot, 1.5 if B.FINE else 6)
        if neige:
            r = m.rng.random(40)
            for x, s in ((a, -1), (b, 1)):               # bourrelets de déneigement
                if abs(x) > hx - .3:
                    continue
                n = max(2, int((d - c) / 1.1)) if B.FINE else 2
                m.surface(lambda i, j: V(x + s * (.55 * j / 4 - .08), .02 + (.20 + .10 * r[i % 40]) * [0, .8, 1, .7, 0][j] * (0 if i in (0, n) else 1), c + (d - c) * i / n), n, 4, "snow",
                          x=lambda i, j: .2, flip=s < 0)


def drapeau(m, x, z, h, bandes, y=0., l=1.9, k=1.15):
    """Mât blanc et drapeau à bandes verticales, légèrement gonflé."""
    m.box(V(x - .055, y, z - .055), V(x + .055, y + h, z + .055), "chrome")
    tour(m, x, z, [(y + h, .06), (y + h + .08, .12), (y + h + .2, .01)], "letters", 8)
    n = len(bandes)
    q = 3
    for i in range(n):
        for j in range(q):
            f = lambda t: V(x + .06 + l * t, 0, z + .16 * math.sin(t * 5.2) * t)
            a, b = f((i + j / q) / n), f((i + (j + 1) / q) / n)
            p = [a + UP * (y + h - .15 - k), b + UP * (y + h - .15 - k - .05), b + UP * (y + h - .20), a + UP * (y + h - .15)]
            m.quad(*p, bandes[i])
            m.quad(*p[::-1], bandes[i])


def oriflamme(m, x, z, slot, h=4.6):
    m.box(V(x - .04, 0, z - .04), V(x + .04, h, z + .04), "chrome")
    p = [V(x + .05, h - 3., z), V(x + .72, h - 2.7, z + .10), V(x + .78, h - .3, z + .06), V(x + .05, h - .05, z)]
    m.quad(*p, slot)
    m.quad(*p[::-1], slot)


def panneau(w, texte, u, v, size, d=.10, large=None, slot="board"):
    l = large or len(texte) * size * 1.12 + .5
    w.box(u - l / 2, v - size * .55, 0, u + l / 2, v + size * 1.5, d, slot, .02)
    lettres(w, texte, u, v, size, d + .005)


def mobilier(m, bancs=(), lampes=()):
    if not B.FINE:
        return
    for x, z, a in bancs:
        m.merge(D.banc(), (x, .03, z), a)
    for x, z in lampes:
        m.merge(D.lampadaire(), (x, .03, z))


def marches(m, u0, u1, z, n=3, y=.42, d=.38):
    for i in range(n):
        m.box(V(u0 - .16 * i, -.02, z), V(u1 + .16 * i, y * (n - i) / n, z + d * (i + 1)), "ground", .02)


def poteau(m, x, z, y0, y1, e=.13, slot="beam", lien=0.):
    """Poteau de charpente, avec liens en travers sous la panne."""
    m.box(V(x - e, y0, z - e), V(x + e, y1, z + e), slot, .02 if B.FINE else 0)
    m.box(V(x - e - .06, y0, z - e - .06), V(x + e + .06, y0 + .35, z + e + .06), "ground", .02 if B.FINE else 0)
    for s in (-1, 1):
        if lien and B.FINE:
            m.beam(V(x, y1 - lien, z), V(x + s * lien, y1 - .05, z), .11, .12, slot)


# ------------------------------------------------------------------------------------------------ les équipements
F3 = ("coat", "fabric_b", "fabric_a")               # bleu, blanc, rouge


def mairie():
    m = neuf(31)
    parvis(m, 10.0, 7.6, [(-3.2, 3.2, 4.4, 7.6), (-9.2, 9.2, 5.2, 6.7)])
    W, L = 15.6, 8.6
    m.push((0, 0, -1.4))
    ax = (1.5, 3.9, 11.7, 14.1)
    ws, eave, rg = corps(m, W, L, [
        (3.7, "stone", {"f": [("w", u, .95, 1.25, 1.95, {"bars": 2}) for u in ax], "r": [("w", 2.4, 1., 1.1, 1.8), ("w", 6.2, 1., 1.1, 1.8)],
                        "l": [("w", 2.4, 1., 1.1, 1.8), ("w", 6.2, 1., 1.1, 1.8)], "b": [("w", u, 1., 1.1, 1.6) for u in (2, 5.6, 10, 13.6)]}),
        (3.3, "plaster", {"f": [("w", u, .75, 1.2, 1.85, {"shutters": True, "box": True, "bars": 2}) for u in ax], "r": [("w", 2.4, .8, 1.1, 1.7, {"shutters": True}), ("w", 6.2, .8, 1.1, 1.7, {"shutters": True})],
                          "l": [("w", 2.4, .8, 1.1, 1.7, {"shutters": True}), ("w", 6.2, .8, 1.1, 1.7, {"shutters": True})], "b": [("w", u, .8, 1.1, 1.6, {"shutters": True}) for u in (2, 5.6, 10, 13.6)]})],
        36, "x", gslot="plaster", gable=(1.1, .7, 1.2))
    f = ws[0]
    for u in (.75, W - .75):
        garland(m, f.pt(u, 7.0, .12), f.pt(W / 2 - 3 if u < 2 else W / 2 + 3, 7.0, .12), .25)
    # Avant-corps : porche cintré, balcon d'honneur, horloge au fronton.
    m.push((0, 0, 2.6))
    A = 5.4
    vs, e2, r2 = corps(m, A, 5.6, [(3.9, "stone", {"f": [("d", A / 2, 1.9, 2.7)], "r": [], "l": []}),
                                   (4.1, "plaster", {"f": [("w", A / 2, .10, 1.7, 2.35, {"panes": 2, "bars": 2, "snow": False}), ("w", .95, .85, .75, 1.6, {"panes": 1}), ("w", A - .95, .85, .75, 1.6, {"panes": 1})]})],
                       42, "z", side=.6, front=.75, back=.2, gslot="plaster", thick=.36, purlins=3)
    g = vs[0]
    arc(g, A / 2, 2.72, .95)
    horloge(g, A / 2, e2 + .72, .86)
    panneau(g, "MAIRIE", A / 2, 7.12, .42, .09, 3.4)
    g.balcony(.7, A - .7, 3.98, 1.05, carved=True)
    for s in (-1, 1):
        g.lantern(A / 2 + s * 1.45, 2.3)
        planter(g, A / 2 + s * 2.0, 1.0, 1.25)
        for k, sl in enumerate(F3 if s < 0 else ("coat", "coat", "letters")):   # pavois de façade
            a = g.pt(A / 2 + s * 1.7, 4.6, 1.02)
            q = [a + V(s * (.25 * k + .15), .55 + .20 * k, .55 + .22 * k), a + V(s * (.25 * k + .40), .75 + .20 * k, .77 + .22 * k)]
            p = [q[0] - UP * .95, q[1] - UP * .95, q[1], q[0]]
            m.quad(*p, sl)
            m.quad(*p[::-1], sl)
        m.beam(g.pt(A / 2 + s * 1.7, 4.6, 1.02), g.pt(A / 2 + s * 1.7, 4.6, 1.02) + V(s * 1.05, 1.42, 1.45), .05, .05, "chrome")
    marches(m, -1.7, 1.7, 2.8, 3, .24)
    m.pop()
    # Clocheton du faîtage.
    y = rg - .5
    m.box(V(-1.05, y - .6, -1.05), V(1.05, y + 1.0, 1.05), "siding", 0, ((1, -1),))
    for w in frames(m, -.92, .92, -.92, .92):
        w.box(-.06, y + 1.0, -.1, 1.90, y + 2.7, .0, "plaster")
        w.rect(.42, y + 1.25, 1.42, y + 2.2, .02, "tyre")
        disque(w, .92, y + 2.2, .02, .5, "tyre", 0, 0, math.pi, 10)
        for i in range(5):
            w.box(.42, y + 1.30 + .24 * i, .02, 1.42, y + 1.40 + .24 * i, .10, "beam")
        w.box(-.12, y + .92, -.1, 1.96, y + 1.08, .10, "beam", .02)
    fleche(m, 0, 0, 1.75, y + 2.7, 3.2)
    chimney(m, 5.4, -1.2, eave + 1.2, rg + .6)
    chimney(m, -5.4, -1.2, eave + 1.2, rg + .6)
    m.pop()
    drapeau(m, -7.6, 5.0, 7.6, F3)
    drapeau(m, 6.4, 5.0, 7.6, ("coat", "coat", "coat"))
    mobilier(m, [(-5.2, 4.2, 0), (5.0, 4.2, 0)], [(-3.6, 6.9), (3.6, 6.9)])
    return m


def ecole():
    m = neuf(32)
    parvis(m, 11.0, 8.9, [(-10.2, 1.9, -.6, 7.2), (3.4, 6.4, 6.4, 8.9), (-4.2, -1.8, 7.2, 8.9)])
    S = {"shutters": True, "bars": 2}
    m.push((-3.4, 0, -4.6))                                 # classes : longue aile basse à grandes baies
    ws, e, rg = corps(m, 13.6, 7.2, [(3.4, "stone", {"f": [("s", 2.5, .75, 3.2, 1.95, 4), ("s", 6.8, .75, 3.2, 1.95, 4), ("d", 9.7, 1.4, 2.5)], "l": [("w", 3.6, .9, 2.2, 1.6, {"panes": 3})],
                                                     "b": [("w", u, .95, 1.3, 1.5) for u in (2.2, 5.4, 8.6)]})], 36, "x", gable=(1.4, .5, 1.1))
    for u in (2.5, 6.8):
        garland(m, ws[0].pt(u - 1.6, 2.6, .05), ws[0].pt(u + 1.6, 2.6, .05), .15)
    ws[0].lantern(8.75, 2.2)
    for i in range(5):                                      # patères colorées et dessins derrière les vitres
        ws[0].box(8.0 + .2 * i, 1.0, 0, 8.1 + .2 * i, 1.35, .07, ("coat", "fabric_a", "letters", "trousers", "coat")[i])
    chimney(m, -3.6, -1., e + 1., rg + .7)
    m.pop()
    m.push((4.9, 0, -.7))                                   # corps principal à pignon sur la rue
    W = 8.6
    ws, e, rg = corps(m, W, 12.2, [
        (3.5, "stone", {"f": [("w", 1.6, .9, 1.35, 1.65, S), ("d", W / 2, 1.6, 2.5), ("w", W - 1.6, .9, 1.35, 1.65, S)], "r": [("w", u, .95, 1.4, 1.6, {"panes": 2}) for u in (2., 5., 8., 10.6)], "l": [("w", 10.3, .95, 1.3, 1.5)],
                        "b": [("w", 2.4, 1, 1.2, 1.4), ("w", 6.2, 1, 1.2, 1.4)]}),
        (3.1, "plaster", {"f": [("w", 1.6, .75, 1.3, 1.6, S), ("w", W / 2, .75, 2.0, 1.7, {"panes": 3, "bars": 2, "box": True}), ("w", W - 1.6, .75, 1.3, 1.6, S)], "r": [("w", u, .8, 1.3, 1.5, S) for u in (2., 5.6, 9.4)],
                          "l": [("w", u, .8, 1.3, 1.5, S) for u in (2., 10.)], "b": [("w", 2.4, .8, 1.2, 1.4, S), ("w", 6.2, .8, 1.2, 1.4, S)]})],
        38, "z", gable=(1.5, 1.0, 1.4))
    f = ws[0]
    panneau(f, "ÉCOLE", W / 2, 3.02, .40, .12, 3.2)
    horloge(f, W / 2, e + 3.0 - .1 + .25, .42, .02)
    for s in (-1, 1):
        f.lantern(W / 2 + s * 1.2, 2.0)
    wreath(f, W / 2, 1.6, .24, -.12)
    marches(m, -1.2, 1.2, 6.1, 2, .16)
    y = rg + .25                                             # clochette sur le faîtage
    for x in (-.5, .5):
        m.box(V(x - .08, y - .5, 3.9), V(x + .08, y + 1.0, 4.1), "beam")
    pans(m, 0, 4.0, 1.05, y + 1.0, 0, y + 1.9, "snow", 4, x_=.2)
    tour(m, 0, 4.0, [(y + .25, .30), (y + .35, .24), (y + .62, .18), (y + .80, .04)], "letters", 12)
    m.pop()
    # Préau entre les deux ailes, cour, marelle, toboggan, clôture.
    m.push((-7.4, 0, 1.5))
    for x in (-2.2, 2.2):
        for z in (-2.3, 2.2):
            poteau(m, x, z, 0, 2.55, .11, lien=.7)
    roof(m, 4.4, 4.6, 2.55, 24, side=.6, front=.6, back=.5, thick=.3, purlins=3)
    m.box(V(-1.5, .40, -1.2), V(1.5, .48, -.8), "rail", .01)
    m.pop()
    for i, (a, b) in enumerate(((0, 0), (0, 1), (-.5, 2), (.5, 2), (0, 3), (-.5, 4), (.5, 4), (0, 5))):
        x, z = -2.6 + a * .62, 5.6 - b * .62
        m.quad(V(x - .28, .065, z + .28), V(x + .28, .065, z + .28), V(x + .28, .065, z - .28), V(x - .28, .065, z - .28), ("fabric_b", "coat", "letters", "fabric_a")[i % 4])
    m.push((-7.6, 0, 5.8), 90)                              # toboggan
    for x in (-.35, .35):
        for z in (-1.3, -.8):
            m.box(V(x - .05, 0, z - .05), V(x + .05, 2.3, z + .05), "coat")
    m.box(V(-.42, 1.45, -1.4), V(.42, 1.53, -.7), "rail")
    pans(m, 0, -1.05, .72, 2.3, 0, 2.95, "fabric_a", 4)
    m.beam(V(0, 1.48, -.75), V(0, .25, 1.3), .62, .07, "letters")
    for s in (-1, 1):
        m.beam(V(s * .33, 1.62, -.75), V(s * .33, .39, 1.3), .06, .2, "letters")
    m.pop()
    cloture(m, [(-10.6, 7.6), (-4.4, 7.6)])
    cloture(m, [(-1.6, 7.6), (1.6, 7.6)])
    cloture(m, [(-10.6, 7.6), (-10.6, -.8)])
    drapeau(m, 10.2, 7.4, 6.4, F3)
    mobilier(m, [(-.4, 1.4, 180)], [(2.4, 7.9), (-9.9, 6.8)])
    return m


def cloture(m, pts, h=1.0, slot="rail"):
    """Clôture de bois à lisses et piquets, coiffée de neige."""
    for a, b in zip(pts, pts[1:]):
        a, b = V(a[0], 0, a[1]), V(b[0], 0, b[1])
        L = np.linalg.norm(b - a)
        d = (b - a) / L
        for y in (.35, .75):
            m.beam(a + UP * y, b + UP * y, .15 if not B.FINE else .06, .12, slot)
        m.beam(a + UP * (h + .03), b + UP * (h + .03), .16, .08, "snow")
        if B.FINE:
            for i in range(int(L / .24) + 1):
                p = a + d * min(L, i * .24)
                m.beam(p, p + UP * h, .10, .035, slot, up=np.cross(UP, d))
        for i in range(int(L / 2.4) + 1):
            p = a + d * min(L, i * 2.4)
            m.box(p + V(-.08, 0, -.08), p + V(.08, h + .15, .08), "beam")


def poste():
    m = neuf(33)
    parvis(m, 7.2, 6.4, [(-6.4, 4.4, 3.3, 6.4)])
    m.push((-.6, 0, -1.0))
    W = 10.2
    S = {"shutters": True}
    ws, e, rg = corps(m, W, 8.0, [
        (3.5, "stone", {"f": [("s", 2.4, .7, 3.2, 1.95, 3), ("d", W / 2 + .1, 1.4, 2.5), ("s", 7.9, .7, 3.0, 1.95, 3)], "r": [("w", 2.2, 1, 1.1, 1.4), ("w", 5.8, 1, 1.1, 1.4)], "l": [("w", 2.2, 1, 1.1, 1.4), ("w", 5.8, 1, 1.1, 1.4)]}),
        (2.9, "plaster", {"f": [("w", 1.8, .7, 1.2, 1.5, {**S, "box": True}), ("w", W / 2, .7, 1.2, 1.5, {**S, "box": True}), ("w", W - 1.8, .7, 1.2, 1.5, {**S, "box": True})], "r": [("w", 2.2, .7, 1.1, 1.4, S), ("w", 5.8, .7, 1.1, 1.4, S)],
                          "l": [("w", 2.2, .7, 1.1, 1.4, S), ("w", 5.8, .7, 1.1, 1.4, S)], "b": [("w", 2.8, .7, 1.1, 1.4, S), ("w", 7.4, .7, 1.1, 1.4, S)]})],
        36, "x", gable=(1.1, .7, 1.2))
    f = ws[0]
    panneau(f, "POSTE", W / 2 + .1, 3.02, .42, .16, W - .6, "coat")
    awning(f, 2.4, 2.68, 3.4, 1.0)
    awning(f, 7.9, 2.68, 3.2, 1.0)
    f.lantern(4.25, 2.1)
    f.lantern(6.15, 2.1)
    garland(m, f.pt(.3, 6.1, .12), f.pt(W - .3, 6.1, .12), .22)
    chimney(m, 2.8, -.9, e + 1.0, rg + .7)
    m.push((0, 0, 3.0))                                     # lucarne centrale
    g = Wall(m, (-1.0, 0, 0), (0, 0, 1))
    g.fill(0, e + .5, 2.0, e + 2.2, "siding")
    Wall(m, g.pt(0, 0, .24), g.n).window(1.0, e + .8, 1.2, 1.15, shutters=False)
    for w in (Wall(m, (1.0, 0, 0), (1, 0, 0)), Wall(m, (-1.0, 0, -2.6), (-1, 0, 0))):
        w.fill(0, e + .5, 2.6, e + 2.2, "siding")
    gable_fill(g, 2.0, e + 2.2, 1.0 * math.tan(math.radians(38)), "siding")
    m.push((0, 0, -1.5))
    roof(m, 2.0, 3.0, e + 2.2, 38, side=.35, front=.4, back=.1, thick=.26, purlins=3)
    m.pop()
    m.pop()
    # Boîte aux lettres, colis, chariot.
    q = V(-5.6, 0, 5.3)
    m.box(q + V(-.32, .45, -.24), q + V(.32, 1.45, .24), "coat", .05 if B.FINE else 0)
    m.box(q + V(-.08, 0, -.08), q + V(.08, .45, .08), "metal")
    m.box(q + V(-.22, 1.12, .24), q + V(.22, 1.20, .27), "tyre")
    m.box(q + V(-.24, .62, .24), q + V(.24, .98, .26), "trousers")
    snow_cap(m, q + V(0, 1.45, 0), .34, .26, .16)
    for x, z, a, s in ((3.0, 4.2, .42, 1.), (3.62, 4.25, .30, .8), (3.1, 4.2, .28, 2.)):
        y = .84 if s == 2. else .02
        m.box(V(x - a, y, z - a), V(x + a, y + a * 1.6, z + a), "rail", .02)
        m.box(V(x - .05, y, z - a - .01), V(x + .05, y + a * 1.6 + .01, z + a + .01), "frame")
    m.pop()
    drapeau(m, 4.9, 5.4, 6.0, ("coat",), l=1.4)
    mobilier(m, [], [(-6.3, 5.2)])
    return m


def medical():
    m = neuf(34)
    parvis(m, 9.4, 7.0, [(-8.6, 8.6, 3.6, 7.0)])
    m.push((-1.6, 0, -1.2))
    W = 12.6
    ws, e, rg = corps(m, W, 8.8, [
        (3.4, "stone", {"f": [("s", 2.7, .55, 3.8, 2.2, 4), ("s", 7.0, .05, 2.6, 2.75, 2), ("w", 10.6, .8, 2.2, 1.7, {"panes": 3})], "r": [("w", 2.4, .9, 1.9, 1.5, {"panes": 2}), ("w", 6.2, .9, 1.9, 1.5)], "l": [("w", 2.4, .9, 1.9, 1.5), ("w", 6.2, .9, 1.9, 1.5)],
                        "b": [("w", u, .9, 1.5, 1.4) for u in (2.5, 6.3, 10)]}),
        (3.0, "siding", {"f": [("w", u, .6, 1.9, 1.75, {"panes": 2, "bars": 0}) for u in (1.9, 4.6, 7.9, 10.7)], "r": [("w", 2.4, .7, 1.7, 1.5), ("w", 6.2, .7, 1.7, 1.5)], "l": [("w", 2.4, .7, 1.7, 1.5), ("w", 6.2, .7, 1.7, 1.5)],
                         "b": [("w", u, .7, 1.5, 1.4) for u in (2.5, 6.3, 10)]})],
        24, "z", side=1.3, front=1.7, back=.9, purlins=7)
    f = ws[0]
    m.box(V(7.0 - W / 2 - 2.2, 3.0, 4.4), V(7.0 - W / 2 + 2.2, 3.22, 7.0), "beam", .03 if B.FINE else 0)   # marquise
    m.box(V(7.0 - W / 2 - 2.25, 3.22, 4.3), V(7.0 - W / 2 + 2.25, 3.46, 7.05), "snow", .06 if B.FINE else 0)
    for s in (-1, 1):
        poteau(m, 7.0 - W / 2 + s * 2.0, 6.75, 0, 3.0, .10)
        planter(f, 7.0 + s * 1.75, .5, 1.1)
    panneau(f, "CENTRE MÉDICAL", 7.0, 3.05, .26, .02 + 2.60, 4.2)
    croix(f, W / 2, 7.72, .06, .82)
    f.balcony(.4, W - .4, 3.45, 1.1, posts=(.6, 4.3, W - 4.3, W - .6), top=e + .3)
    chimney(m, 3.4, -2.0, e + .5, rg + .5)
    m.pop()
    # Pharmacie de garde, petit pavillon à droite, croix lumineuse en potence.
    m.push((6.9, 0, -1.6))
    ws, e2, _ = corps(m, 4.2, 6.2, [(3.0, "plaster", {"f": [("s", 1.3, .5, 1.8, 2.0, 2), ("d", 3.15, 1.05, 2.3)], "r": [("w", 3.1, .9, 1.6, 1.3)]})], 28, "z", side=.6, front=.9, back=.4, purlins=3)
    awning(ws[0], 1.3, 2.55, 2.0, .9)
    m.pop()
    q = V(8.4, 0, 5.4)
    m.box(q + V(-.09, 0, -.09), q + V(.09, 3.2, .09), "metal")
    for n in ((0, 0, 1), (0, 0, -1)):
        croix(Wall(m, q, n), 0, 3.3, .0, .85)
    for x in (-8.0, -5.6, -3.2):                            # places de stationnement
        m.quad(V(x - .06, .07, 6.9), V(x + .06, .07, 6.9), V(x + .06, .07, 4.4), V(x - .06, .07, 4.4), "frame")
    mobilier(m, [(4.6, 3.9, 0)], [(3.6, 6.4)])
    return m


def croix(w, u, v, d, r):
    """Croix verte lumineuse."""
    for q, s, k in ((r * 1.0, "frame", 0), (r * .86, "letters", .06)):
        t = q * .36
        w.box(u - t, v - q, d - (.1 if k == 0 else 0), u + t, v + q, d + .06 + k, s)
        w.box(u - q, v - t, d - (.1 if k == 0 else 0), u + q, v + t, d + .06 + k, s)


def pompiers():
    m = neuf(35)
    parvis(m, 10.0, 7.7, [(-9.4, 9.4, 2.6, 7.7)])
    m.push((-1.6, 0, -2.4))
    W = 13.8
    ws, e, rg = corps(m, W, 9.2, [
        (4.1, "stone", {"f": [("g", 2.7, 3.5, 3.45), ("g", 6.9, 3.5, 3.45), ("g", 11.1, 3.5, 3.45)], "l": [("w", 2.6, 1.4, 1.2, 1.5), ("w", 6.6, 1.4, 1.2, 1.5)], "b": [("w", u, 1.4, 1.3, 1.4) for u in (2.7, 6.9, 11.1)]}),
        (2.8, "plaster", {"f": [("w", u, .65, 1.2, 1.5, {"shutters": True}) for u in (1.7, 4.4, 9.4, 12.1)] + [("w", 6.9, .65, 1.7, 1.5, {"panes": 3})], "l": [("w", 2.6, .7, 1.2, 1.4, {"shutters": True}), ("w", 6.6, .7, 1.2, 1.4, {"shutters": True})],
                          "r": [("w", 2.6, .7, 1.2, 1.4, {"shutters": True})], "b": [("w", u, .7, 1.2, 1.4) for u in (2.7, 6.9, 11.1)]})],
        33, "x", gable=(1.2, .8, 1.3))
    f = ws[0]
    panneau(f, "SAPEURS-POMPIERS", W / 2, 3.98 - .02, .40, .16, 9.4, "door")
    for u in (.55, 4.8, 9.0, W - .55):
        f.lantern(u, 2.9)
    chimney(m, -4.2, -1.2, e + 1.0, rg + .6)
    m.pop()
    m.push((7.2, 0, -.6))                                   # tour de séchage et de guet
    ws, e2, _ = corps(m, 3.6, 3.6, [(4.1, "stone", {"f": [("d", 1.8, 1.1, 2.4)], "r": [("w", 1.8, 1.4, .9, 1.3)]}),
                                    (5.6, "plaster", {k: [("w", 1.8, 1.0, .8, 1.3), ("w", 1.8, 3.5, .8, 1.3)] for k in "frl"}),
                                    (2.3, "siding", {k: [("w", 1.8, .55, 2.2, 1.25, {"panes": 3, "bars": 0})] for k in "frbl"})], 0, toit=False)
    ws[0].lantern(.55, 2.1)
    fleche(m, 0, 0, 3.15, e2, 4.0)
    m.box(V(-.18, e2 - 1.0, 1.95), V(.18, e2 - .6, 2.25), "coat")
    m.pop()
    m.push((-1.6 + 0, 0, 5.4), 0)
    camion(m)
    m.pop()
    drapeau(m, -9.2, 6.6, 6.6, F3)
    return m


def camion(m):
    """Fourgon-pompe rouge, 6,2 m, avant vers +z : cabine double, rideaux d'alu, échelle, gyrophares."""
    bv = .10 if B.FINE else 0
    m.box(V(-1.15, .55, -3.1), V(1.15, 2.75, 1.0), "paint", bv)
    m.box(V(-1.13, .50, 1.05), V(1.13, 2.45, 3.05), "paint", bv * 2.2)
    m.box(V(-1.10, .38, -3.0), V(1.10, .62, 3.0), "tyre")
    fr = Wall(m, (-1.13, 0, 3.05), (0, 0, 1))
    fr.box(.18, 1.42, -.05, 2.08, 2.18, .015, "carglass")
    fr.box(.1, .55, -.05, 2.16, .85, .10, "frame", bv * .4)
    fr.box(.55, 1.0, -.05, 1.71, 1.28, .02, "tyre")
    for u in (.32, 1.94):
        fr.box(u - .15, .95, -.05, u + .15, 1.15, .03, "headlight")
    for s in (-1, 1):
        w = Wall(m, (s * 1.15, 0, 1.0 if s > 0 else -3.1), (s, 0, 0))
        for i in range(3):
            a = .35 + 1.18 * i
            w.box(a, 1.02, -.02, a + 1.06, 2.45, .015, "chrome")
            for k in range(6 if B.FINE else 0):
                w.box(a, 1.12 + .22 * k, .015, a + 1.06, 1.15 + .22 * k, .025, "metal")
        w.box(0, .72, -.02, 4.1, .92, .012, "frame")
        c = Wall(m, (s * 1.13, 0, 3.05 if s > 0 else 1.05), (s, 0, 0))
        for a in ((.28, 1.0), (1.12, 1.80)):
            c.box(a[0], 1.45, -.05, a[1], 2.12, .012, "carglass")
        c.box(0, .72, -.02, 2.0, .92, .012, "frame")
        for z in (2.05, -1.85):
            if B.FINE:
                m.tube([V(s * .80, .50, z), V(s * 1.14, .50, z), V(s * 1.18, .50, z)], [.50, .50, .42], "tyre", 18)
                m.tube([V(s * 1.16, .50, z), V(s * 1.20, .50, z)], [.28, .24], "chrome", 12)
            else:
                m.box(V(s * .8, 0, z - .42), V(s * 1.18, .9, z + .42), "tyre")
        m.box(V(s * .75 - .18, 2.45, 2.2), V(s * .75 + .18, 2.62, 2.7), "coat", .02 if B.FINE else 0)
    for x in (-.32, .32):
        m.beam(V(x, 2.98, -3.2), V(x, 2.98, 2.2), .07, .09, "chrome")
    for i in range(14 if B.FINE else 0):
        m.beam(V(-.32, 2.98, -3.0 + .38 * i), V(.32, 2.98, -3.0 + .38 * i), .04, .04, "chrome")


def dechets():
    m = neuf(36)
    parvis(m, 10.0, 9.0, [(-9.6, 9.6, -1.0, 8.2)])
    # Quai haut en pierre, rampe, halle de bois au-dessus des bennes.
    m.box(V(-8.4, 0, -7.6), V(8.0, 1.35, -2.2), "stone")
    m.grid(V(-8.4, 1.36, -2.2), V(8.0, 1.36, -2.2), V(8.0, 1.36, -7.6), V(-8.4, 1.36, -7.6), "pave", 2.)
    m.box(V(-8.5, 1.30, -2.35), V(8.1, 1.48, -2.05), "ground", .02 if B.FINE else 0)
    for x in np.linspace(-8.2, 7.8, 6):
        for z in (-7.3, 1.6):
            poteau(m, x, z, 0 if z > 0 else 1.36, 4.6, .14, lien=.9)
        m.beam(V(x, 4.45, -7.3), V(x, 4.45, 1.6), .20, .26, "beam")
    for z in (-7.3, 1.6):
        m.beam(V(-8.6, 4.6, z), V(8.2, 4.6, z), .22, .28, "beam")
    m.push((-.2, 0, -2.85), 90)
    roof(m, 9.2, 16.4, 4.7, 20, side=.8, front=.7, back=.7, thick=.40, purlins=5)
    m.pop()
    for x in (-8.35, 7.95):                                # joues de bardage à claire-voie
        w = Wall(m, (x, 0, 1.6 if x > 0 else -7.3), (1 if x > 0 else -1, 0, 0))
        m.push((0, 0, 0))
        for i in range(16):
            y = 4.75
            u = .3 + i * .55
            t = y + (min(u, 8.9 - u)) * math.tan(math.radians(20)) - .1
            w.box(u - .11, 3.4, -.05, u + .11, t, .05, "siding")
        m.pop()
    for i, s in enumerate(("coat", "fabric_a", "trousers", "door")):
        benne(m, -6.1 + 3.95 * i, .15, s, i)
    for i in range(12):                                    # garde-corps du quai
        x = -8.2 + 1.46 * i
        m.box(V(x - .04, 1.4, -2.25), V(x + .04, 2.35, -2.17), "letters")
    m.beam(V(-8.3, 2.35, -2.21), V(7.9, 2.35, -2.21), .15, .15, "letters")
    # Loge du gardien, colonnes à verre, clôture et panneau.
    m.push((7.2, 0, 5.4))
    ws, e, rg = corps(m, 3.6, 3.4, [(2.6, "siding", {"f": [("w", 1.2, .9, 1.5, 1.2, {"box": True}), ("d", 2.85, .95, 2.05)], "l": [("w", 1.7, .9, 1.5, 1.2)], "r": [("w", 1.7, .9, 1.2, 1.1)]})], 32, "z", side=.6, front=.9, back=.4, purlins=3)
    ws[0].lantern(2.2, 1.9)
    chimney(m, -.8, -.6, e + .3, rg + .5, .5, .5)
    m.pop()
    for i, s in enumerate(("coat", "fabric_b", "trousers")):
        x = -8.4 + 1.75 * i
        tour(m, x, 5.6, [(.05, .62), (.15, .74), (1.1, .74), (1.55, .55), (1.72, .25), (1.74, .0)], s, 14)
        tour(m, x, 5.6, [(1.50, .60), (1.72, .42), (1.90, .16), (1.93, 0)], "snow", 12)
        q = Wall(m, (x, 0, 5.6), (0, 0, 1))
        disque(q, 0, 1.15, .75, .17, "tyre")
    w = Wall(m, (-3.2, 0, 7.4), (0, 0, 1))
    for u in (.2, 4.0):
        w.box(u - .07, 0, -.07, u + .07, 2.4, .07, "beam")
    w.box(0, 1.35, -.05, 4.2, 2.25, .06, "board", .02)
    lettres(w, "DÉCHETTERIE", 2.1, 1.65, .36, .065)
    w.box(-.05, 2.25, -.14, 4.25, 2.42, .14, "snow", .03 if B.FINE else 0)
    cloture(m, [(-9.7, 8.4), (-9.7, -8.5), (9.7, -8.5), (9.7, 2.6)], 1.25)
    cloture(m, [(-9.7, 8.4), (-3.6, 8.4)], 1.25)
    return m


def benne(m, x, z, slot, k):
    """Benne de tri à nervures, contenu visible sous un peu de neige."""
    a, b = [(-1.45, -1.9), (1.45, -1.9), (1.45, 1.1), (-1.45, 1.1)], [(-1.65, -2.15), (1.65, -2.15), (1.65, 1.75), (-1.65, 1.75)]
    P = lambda q, y: V(x + q[0], y, z + q[1])
    for i in range(4):
        j = (i + 1) % 4
        m.quad(P(a[j], .22), P(a[i], .22), P(b[i], 1.62), P(b[j], 1.62), slot)
        m.quad(P(b[i], 1.62), P(a[i], .9), P(a[j], .9), P(b[j], 1.62), slot)
        m.beam(P(b[i], 1.64), P(b[j], 1.64), .16, .14, slot)
        for t in np.linspace(.12, .88, 5) if B.FINE else ():
            p, q = P(a[i], .22) * (1 - t) + P(a[j], .22) * t, P(b[i], 1.6) * (1 - t) + P(b[j], 1.6) * t
            m.beam(p, q, .09, .09, slot)
    m.box(V(x - 1.2, .02, z - 1.7), V(x + 1.2, .24, z + 1.0), "tyre")
    m.surface(lambda i, j: V(x - 1.5 + 3. * i / 6, 1.25 + .28 * math.sin(i * 2.1 + k) * math.sin(j * 1.7 + k) + .3 * math.sin(math.pi * i / 6) * math.sin(math.pi * j / 6), z + 1.6 - 3.6 * j / 6),
              6, 6, "snow" if k % 2 else "bark", x=lambda i, j: .1)
    for i in range(9 if B.FINE else 0):
        c = V(x - 1.1 + 2.2 * m.rng.random(), 1.5, z - 1.4 + 2.6 * m.rng.random())
        m.push(c, 90 * m.rng.random())
        m.box(V(-.3, -.12, -.2), V(.3, .16 + .2 * m.rng.random(), .2), ("rail", "frame", "bark")[i % 3])
        m.pop()


def gare():
    m = neuf(37)
    parvis(m, 11.0, 8.0, [(-10.6, 10.6, -1.6, 8.0)], "ground")
    m.push((-2.2, 0, -4.7))                                 # bâtiment voyageurs
    W = 15.0
    ws, e, rg = corps(m, W, 5.6, [(3.9, "stone", {"f": [("s", 2.6, .5, 4.0, 2.6, 4), ("d", 5.6, 1.4, 2.6), ("s", 9.0, .5, 4.4, 2.6, 5), ("w", 13.0, 1, 1.5, 1.7)], "l": [("w", 2.8, 1, 1.6, 1.7)], "r": [("w", 2.8, 1, 1.6, 1.7)],
                                                  "b": [("w", u, 1.2, 1.3, 1.4) for u in (2.5, 5.8, 9.2, 12.5)]})], 38, "x", gable=(1.3, .5, 1.2))
    panneau(ws[0], "GARE ROUTIÈRE", W / 2, 3.32, .36, .14, 7.4)
    ws[0].lantern(4.75, 2.2)
    m.pop()
    m.push((6.9, 0, -4.6))                                  # pavillon de l'horloge
    ws, e2, _ = corps(m, 3.6, 3.8, [(3.9, "stone", {"f": [("d", 1.8, 1.3, 2.6)], "r": [("w", 1.9, 1, 1.2, 1.7)]}), (4.6, "siding", {k: [("w", 1.8, .7, 1.0, 1.4)] for k in "frl"})], 0, toit=False)
    for w, u in ((ws[0], 1.8), (ws[1], 1.9), (ws[3], 1.9)):
        horloge(w, u, e2 - 1.15, .85)
    fleche(m, 0, 0, 3.25, e2, 3.6)
    m.pop()
    # Grande marquise de bois sur deux files de poteaux.
    zs = (-.7, 5.3)
    for x in np.linspace(-9.4, 6.6, 6):
        for z in zs:
            poteau(m, x, z, 0, 4.7, .15, lien=1.1)
        m.beam(V(x, 4.75, -.9), V(x, 4.75, 5.5), .20, .28, "beam")
        m.beam(V(x, 4.8, 2.3), V(x, 5.9, 2.3), .16, .16, "beam")
        for s in (-1, 1):
            m.beam(V(x, 4.85, 2.3 + s * 1.9), V(x, 5.75, 2.3 + s * .1), .12, .14, "beam")
    for z in zs:
        m.beam(V(-9.9, 4.86, z), V(7.1, 4.86, z), .22, .26, "beam")
        garland(m, V(-9.6, 4.62, z + .15), V(-1.4, 4.62, z + .15), .3)
        garland(m, V(-1.4, 4.62, z + .15), V(6.8, 4.62, z + .15), .3)
    m.push((-1.4, 0, 2.3), 90)
    roof(m, 6.4, 16.6, 4.95, 20, side=.8, front=.8, back=.8, thick=.42, purlins=5)
    m.pop()
    for z0, z1 in ((-1.4, .2), (4.5, 6.0)):                 # quais
        m.box(V(-10.2, 0, z0), V(7.4, .22, z1), "pave", .02 if B.FINE else 0)
        m.box(V(-10.2, .0, z1 if z0 < 0 else z0 - .12), V(7.4, .235, z1 + .12 if z0 < 0 else z0), "letters")
    # Totem des départs, bancs, distributeur, passage piéton.
    q = V(9.2, 0, 5.6)
    m.box(q + V(-.62, 0, -.14), q + V(.62, 3.0, .14), "metal", .03 if B.FINE else 0)
    m.box(q + V(-.5, 1.35, .12), q + V(.5, 2.75, .16), "tyre")
    for i in range(5):
        m.box(q + V(-.42, 1.48 + .24 * i, .16), q + V(.10, 1.58 + .24 * i, .17), "letters")
        m.box(q + V(.18, 1.48 + .24 * i, .16), q + V(.42, 1.58 + .24 * i, .17), "letters")
    snow_cap(m, q + V(0, 3.0, 0), .64, .16, .14)
    m.box(V(4.4, .22, -1.2), V(5.2, 2.0, -.8), "coat", .03 if B.FINE else 0)
    mobilier(m, [(-7.6, -.9, 0), (-3.4, -.9, 0), (.8, -.9, 0)], [(9.6, 1.2), (-10.3, 7.0)])
    return m


def tourisme():
    m = neuf(38)
    parvis(m, 7.6, 6.7, [(-6.6, 6.6, 3.4, 6.7)])
    m.push((0, 0, -1.2))
    W, L, e = 10.0, 8.4, 2.5
    ws = frames(m, -W / 2, W / 2, -L / 2, L / 2)
    f = ws[0]
    pitch = 47
    t = math.tan(math.radians(pitch))
    mur(ws[1], L, 0, e, "stone", [("w", 2.4, .85, 1.5, 1.25), ("w", 6.0, .85, 1.5, 1.25)])
    mur(ws[3], L, 0, e, "stone", [("w", 2.4, .85, 1.5, 1.25), ("w", 6.0, .85, 1.5, 1.25)])
    mur(ws[2], W, 0, e, "stone", [("w", 3.0, .85, 1.2, 1.2), ("w", 7.0, .85, 1.2, 1.2)])
    gable_fill(ws[2], W, e, W / 2 * t, "siding")
    # Pignon entièrement vitré : croisées de bois jusqu'au faîte.
    h = lambda u: e + min(u, W - u) * t
    f.fill(0, 0, W, .5, "stone")
    n = 8
    d = -.12
    us = [W * i / n for i in range(n + 1)]
    ys = [.5, e, 4.2, 5.9, 7.6]
    for a, b in zip(us, us[1:]):
        top = lambda u: h(u) - .3
        for y0, y1 in zip(ys, ys[1:]):
            p0, p1 = min(y1, top(a)), min(y1, top(b))
            if max(p0, p1) <= y0:
                continue
            if min(p0, p1) <= y0:
                c = a + (b - a) * (y0 - p0) / (p1 - p0)
                q = [(c, y0), (b, y0), (b, p1)] if p1 > p0 else [(a, y0), (c, y0), (a, p0)]
                m.tri(*[f.pt(u, v, d) for u, v in q], "glass", [(u - a, v - y0) for u, v in q], x=float(m.rng.random()))
            else:
                q = [(a, y0), (b, y0), (b, p1), (a, p0)]
                m.quad(*[f.pt(u, v, d) for u, v in q], "glass" if y0 > 1 else "shopglass", [(u - a, v - y0) for u, v in q], x=float(m.rng.random()))
    for u in us:
        f.box(u - .08, 0, d - .05, u + .08, h(u) - .12, .06, "beam", .015)
    for y in ys[1:4]:
        k = max(0, (y - e) / t)
        f.box(k, y - .09, d - .05, W - k, y + .09, .08, "beam", .015)
    for s in (0, 1):
        a, b = f.pt(W * s, e, .0), f.pt(W / 2, h(W / 2), .0)
        m.beam(a, b, .22, .34, "beam", up=f.n)
    f.box(W / 2 - 1.25, 0, -.1, W / 2 + 1.25, 2.4, .10, "beam")
    for s in (-1, 1):
        g = Wall(m, f.pt(0, 0, .36 if B.FINE else .10), f.n)
        g.door(W / 2 + s * .56, 0, 1.0, 2.25)
    panneau(f, "OFFICE DE TOURISME", W / 2, 2.62, .30, .20, 6.4)
    disque(f, W / 2, 5.05, .10, .82, "frame")
    disque(f, W / 2, 5.05, .12, .74, "coat")
    f.box(W / 2 - .10, 4.62, .1, W / 2 + .10, 5.16, .17, "frame")
    f.box(W / 2 - .11, 5.27, .1, W / 2 + .11, 5.48, .17, "frame")
    rg = roof(m, W, L, e, pitch, side=1.0, front=1.9, back=.7, thick=.44, purlins=5)
    for x in (-4.9, 4.9):
        poteau(m, x, L / 2 + 1.5, 0, 2.55 - .1, .13)
    chimney(m, 2.0, -1.6, 5.4, rg + .5)
    skis(f, .75, .25, 4)
    planter(f, 3.0, .6, 1.2)
    planter(f, 7.0, .6, 1.2)
    m.pop()
    for i, s in enumerate(("fabric_a", "letters", "coat")):
        oriflamme(m, -6.9 + 1.05 * i, 5.9, s)
    # Plan du domaine sur pied.
    m.push((5.3, 0, 5.4), -18)
    w = Wall(m, (-1.1, 0, 0), (0, 0, 1))
    for u in (.15, 2.05):
        w.box(u - .06, 0, -.06, u + .06, 2.2, .06, "beam")
    w.box(0, .8, -.05, 2.2, 2.0, .05, "board", .02)
    w.rect(.12, .92, 2.08, 1.88, .06, "frame")
    for k, (a, b, c, d2, s) in enumerate(((.4, 1.0, 1.0, 1.75, "coat"), (.9, .98, 1.3, 1.7, "fabric_a"), (1.8, 1.0, 1.25, 1.75, "trousers"))):
        m.beam(w.pt(a, b, .07), w.pt(c, d2, .07), .05, .01, s, up=w.n)
    w.box(-.08, 2.0, -.2, 2.28, 2.12, .2, "beam")
    snow_cap(m, w.pt(1.1, 2.12, 0), 1.18, .2, .14)
    m.pop()
    mobilier(m, [(2.6, 5.9, 180)], [(-3.4, 6.1)])
    return m


def parc():
    m = neuf(39)
    H = 10.4
    m.box(V(-H, -1.6, -H), V(H, .02, H), "stone", 0, ((1, 1), (1, -1)))
    g = 22 if B.FINE else 8

    def relief(x, z):
        r = math.hypot(x, z)
        p = min(abs(x), abs(z))
        k = min(1, max(0, (p - 1.2) / 1.6)) * min(1, max(0, (r - 4.6) / 1.4)) * min(1, max(0, (H - max(abs(x), abs(z))) / .8))
        k *= min(1, max(0, (math.hypot(x - 6.2, z + 6.0) - 3.3) / 1.0))
        return .03 + k * (.30 + .22 * math.sin(x * .8 + 1) * math.sin(z * .7 + 2))
    m.surface(lambda i, j: V(-H + 2 * H * i / g, relief(-H + 2 * H * i / g, H - 2 * H * j / g), H - 2 * H * j / g), g, g, "snow", x=lambda i, j: .15)
    for a, b, c, d in ((-1.15, 1.15, -H, H), (-H, H, -1.15, 1.15)):
        m.grid(V(a, .07, d), V(b, .07, d), V(b, .07, c), V(a, .07, c), "pave", 2.)
    disque_sol(m, 0, 0, .08, 4.5, "pave", 24)
    # Kiosque à musique.
    pans(m, 0, 0, 3.05, .05, 3.0, .72, "stone")
    pans(m, 0, 0, 3.15, .66, 3.15, .80, "ground")
    disque_sol(m, 0, 0, .80, 3.15, "rail", 8, .5)
    P = lambda k, r, y: V(math.cos((k + .5) * math.tau / 8) * r, y, -math.sin((k + .5) * math.tau / 8) * r)
    for k in range(8):
        c = P(k, 2.75, 0)
        m.box(c + V(-.09, .8, -.09), c + V(.09, 3.7, .09), "frame", .02 if B.FINE else 0)
        a, b = P(k, 2.75, .8), P(k + 1, 2.75, .8)
        if k != 5:
            n = unit((a + b) / 2 * V(1, 0, 1))
            w = Wall(m, V(a[0], 0, a[2]), n)
            l = float(np.linalg.norm(b - a))
            if B.FINE:
                m.beam(a + UP * .85, b + UP * .85, .10, .08, "frame")
                m.beam(a + UP * .14, b + UP * .14, .06, .06, "frame")
                for i in range(1, 9):
                    p = a + (b - a) * i / 9
                    m.beam(p + UP * .12, p + UP * .84, .035, .035, "metal")
                    if i % 3 == 0:
                        disque(w, l * i / 9, 1.3, .02, .13, "metal", .09, n=10)
            else:
                m.quad(a + UP * .1, b + UP * .1, b + UP * .9, a + UP * .9, "rail", [(0, 0), (l, 0), (l, .92), (0, .92)], x=1.)
        for s in (0, 1):                                    # arcs légers entre les colonnes
            q = [a, b] if s == 0 else [b, a]
            m.beam(q[0] + UP * 2.15, q[0] * .62 + q[1] * .38 + UP * 2.72, .06, .08, "frame")
        m.beam(a + UP * 2.8, b + UP * 2.8, .14, .26, "frame")
        garland(m, a + UP * 2.62 + unit(a * V(1, 0, 1)) * .1, b + UP * 2.62 + unit(b * V(1, 0, 1)) * .1, .16)
    pans(m, 0, 0, .01, 3.66, 3.5, 3.70, "beam")
    pans(m, 0, 0, 3.5, 3.70, 3.55, 3.86, "coat")
    pans(m, 0, 0, 3.58, 3.84, 3.45, 4.10, "snow", x_=.25)
    pans(m, 0, 0, 3.45, 4.10, 1.6, 5.15, "snow", x_=.3)
    pans(m, 0, 0, 1.6, 5.15, .72, 6.0, "snow", x_=.2)
    pans(m, 0, 0, .70, 5.98, .62, 6.5, "coat")
    pans(m, 0, 0, .95, 6.5, .0, 7.4, "snow", x_=.2)
    tour(m, 0, 0, [(7.25, .05), (7.6, .04), (7.65, .13), (7.8, .15), (7.95, .08), (8.5, .01)], "letters", 8)
    marches(m, -.9, .9, 2.75, 3, .72, .3)
    # Étang gelé : margelle de galets, glace, trou de pêche.
    cx, cz = 6.2, -6.0
    disque_sol(m, cx, cz, .10, 3.0, "ice", 24)
    for i in range(30 if B.FINE else 14):
        n = 30 if B.FINE else 14
        t = math.tau * i / n
        r = 3.1 + .12 * m.rng.random()
        s = .24 + .12 * m.rng.random() + (0 if B.FINE else .2)
        c = V(cx + math.cos(t) * r, .05, cz + math.sin(t) * r)
        tour(m, c[0], c[2], [(.0, s), (.14, s * .95), (.24, s * .6), (.27, 0)], "stone", 7)
        if i % 3:
            tour(m, c[0], c[2], [(.20, s * .86), (.31, s * .6), (.35, 0)], "snow", 7)
    for t in (.4, 2.6, 4.4):                                # roseaux givrés
        for i in range(7 if B.FINE else 0):
            c = V(cx + math.cos(t + i * .05) * 2.85, .1, cz + math.sin(t + i * .05) * 2.85)
            m.tube([c, c + V(.12 * m.rng.random() - .06, .8 + .5 * m.rng.random(), .1 * m.rng.random())], [.02, .008], "bark", 4, False)
    bonhomme(m, -6.0, 5.6)
    for x, z in ((-2.0, 2.0), (2.0, 2.0), (-2.0, -2.0), (2.0, -2.0)):
        haie(m, x * 2.35, z * 1.05, 1.9, True)
        haie(m, x * 1.05, z * 2.35, 1.9, False)
    mobilier(m, [(-3.6, 1.9, 118), (3.7, 1.7, -115), (-1.9, -3.7, 28), (3.4, -2.2, 0)], [(-1.7, 6.2), (1.7, -6.4), (6.2, 1.7), (-6.4, -1.7)])
    return m


def disque_sol(m, x, z, y, r, slot, n=20, ph=0.):
    if not B.FINE and n > 12:
        n = 12
    p = lambda i, q: V(x + math.cos((i + ph) * math.tau / n) * q, y, z - math.sin((i + ph) * math.tau / n) * q)
    for i in range(n):
        m.tri(V(x, y, z), p(i, r), p(i + 1, r), slot)


def haie(m, x, z, l, along):
    """Buis taillé coiffé de neige."""
    a, b = (l / 2, .32) if along else (.32, l / 2)
    m.box(V(x - a, .05, z - b), V(x + a, .72, z + b), "foliage", .08 if B.FINE else 0)
    snow_cap(m, V(x, .68, z), a + .05, b + .05, .24)


def bonhomme(m, x, z):
    for y, r in ((.45, .55), (1.18, .40), (1.75, .27)):
        tour(m, x, z, [(y + r * math.sin(t), r * math.cos(t)) for t in np.linspace(-1.35, 1.57, 8)], "snow", 14)
    tour(m, x, z, [(1.93, .36), (1.97, .36), (1.98, .22), (2.32, .20), (2.33, 0)], "tyre", 12)
    m.beam(V(x, 1.76, z + .24), V(x, 1.74, z + .55), .07, .07, "letters")
    tour(m, x, z, [(1.45, .34), (1.52, .37), (1.60, .32)], "fabric_a", 12)
    for s in (-1, 1):
        m.beam(V(x + s * .32, 1.25, z), V(x + s * .95, 1.6, z + .1), .035, .035, "bark")
        m.beam(V(x + s * .09, 1.84, z + .25), V(x + s * .09, 1.88, z + .26), .05, .05, "tyre")


def fetes():
    m = neuf(40)
    parvis(m, 10.0, 7.7, [(-9.2, 9.2, 4.0, 7.7)])
    m.push((-.6, 0, -1.3))
    W, L = 13.4, 10.6
    B3 = [("s", u, .05, 2.3, 2.75, 2) for u in (3.4, 6.7, 10.0)]
    ws, e, rg = corps(m, W, L, [
        (4.2, "stone", {"f": B3, "r": [("s", u, .8, 2.0, 2.3, 2) for u in (2.2, 5.3, 8.4)], "l": [("s", u, .8, 2.0, 2.3, 2) for u in (2.2, 5.3, 8.4)], "b": [("w", 4.0, 1.2, 1.3, 1.6), ("w", 9.4, 1.2, 1.3, 1.6)]}),
        (1.7, "siding", {})], 33, "z", side=1.3, front=2.2, back=.8, purlins=7)
    f = ws[0]
    for u in (3.4, 6.7, 10.0):
        arc(f, u, 2.86, 1.15)
        wreath(f, u, 1.9, .3, .05)
    f.balcony(1.4, W - 1.4, 4.35, 1.3, posts=(1.6, 5.0, 8.4, W - 1.6), top=e + 1.0)
    # Pignon : grande verrière à croisillons sous la charpente apparente.
    g = Wall(m, f.pt(0, 0, .02), f.n)
    y0 = e + .25
    t = math.tan(math.radians(33))
    for i in range(6):
        a, b = 3.7 + i * 1.0, 4.7 + i * 1.0
        top = lambda u: e + min(u, W - u) * t - .75
        q = [(a, y0), (b, y0), (b, top(b)), (a, top(a))]
        m.quad(*[g.pt(u, v, .05) for u, v in q], "glass", [(u - a, v - y0) for u, v in q], x=.07 * i + .05)
        g.box(a - .06, y0, 0, a + .06, top(a), .14, "beam")
    g.box(9.64, y0, 0, 9.76, e + 3.7 * t - .75, .14, "beam")
    g.box(3.6, y0 + .95, 0, 9.8, y0 + 1.05, .12, "beam")
    for s in (3.7, 9.7):
        m.beam(g.pt(s, e + 3.7 * t - .72, .08), g.pt(W / 2, e + W / 2 * t - .72, .08), .16, .16, "beam", up=g.n)
    panneau(f, "SALLE DES FÊTES", W / 2, 4.62 + .0, .42, 1.42, 7.6)
    for s in (-1, 1):
        g2 = [f.pt(W / 2, e + W / 2 * t - .3, 2.0), f.pt(W / 2 + s * 7.4, e - .55, 2.0)]
        garland(m, g2[0], g2[1], .15)
        f.lantern(W / 2 + s * 1.65, 2.5)
        f.lantern(W / 2 + s * 5.0, 2.5)
        planter(f, W / 2 + s * 5.3, 1.0, 1.3)
    chimney(m, 3.6, -2.6, e + 1.0, rg + .4)
    m.pop()
    etal(m, 8.4, 4.0, -90, ("fabric_a", "fabric_b"))
    etal(m, 6.4, 6.6 - .2, 180, ("coat", "fabric_b"))
    for x, z in ((-7.4, 5.2), (-5.4, 6.2)):                 # mange-debout et tonneaux
        tour(m, x, z, [(.02, .30), (.45, .38), (.9, .30), (.92, .0)], "rail", 12)
        tour(m, x, z, [(.92, .02), (.95, .52), (1.0, .52), (1.01, 0)], "beam", 12)
    for x in (-9.2, 9.2):
        oriflamme(m, x, 7.0, "fabric_a" if x < 0 else "coat", 5.0)
    mobilier(m, [], [(-2.4, 7.0), (2.6, 7.0)])
    return m


def etal(m, x, z, yaw, cols):
    """Chalet de marché : comptoir garni, toile rayée, neige."""
    m.push((x, 0, z), yaw)
    for a in (-1.25, 1.25):
        for b in (-.75, .75):
            m.box(V(a - .07, 0, b - .07), V(a + .07, 2.35 if b < 0 else 2.1, b + .07), "beam")
    m.box(V(-1.3, 0, .35), V(1.3, .95, .8), "siding", .02 if B.FINE else 0)
    m.box(V(-1.4, .95, .25), V(1.4, 1.02, .95), "rail")
    m.box(V(-1.3, 0, -.82), V(1.3, 2.3, -.75), "siding")
    n = 9
    for i in range(n):
        a, b = -1.5 + 3. * i / n, -1.5 + 3. * (i + 1) / n
        q = [V(a, 2.05, 1.15), V(b, 2.05, 1.15), V(b, 2.65, -.95), V(a, 2.65, -.95)]
        m.quad(*q, cols[i % 2])
        m.quad(*[p - UP * .02 for p in q[::-1]], cols[i % 2])
        m.quad(V(a, 1.82, 1.16), V(b, 1.82, 1.16), V(b, 2.05, 1.16), V(a, 2.05, 1.16), cols[i % 2])
    m.surface(lambda i, j: V(-1.4 + 2.8 * i / 5, 2.60 - .33 * j / 4 + .13 * [0, .9, 1, .7, 0][j] * (0 if i in (0, 5) else 1) + .02, -.8 + 1.15 * j / 4), 5, 4, "snow", x=lambda i, j: .2, flip=True)
    for i in range(10 if B.FINE else 0):
        c = V(-1.15 + .25 * i, 1.02, .5 + .2 * (i % 2))
        tour(m, c[0], c[2], [(1.02, .07), (1.14, .09), (1.22, .03)], ("letters", "fabric_a", "foliage", "frame")[i % 4], 7)
    garland(m, V(-1.4, 2.05, 1.2), V(1.4, 2.05, 1.2), .12)
    m.pop()


def eglise():
    m = neuf(41)
    parvis(m, 8.6, 11.6, [(-3.0, 3.0, 7.4, 11.6), (-7.9, 7.9, 9.4, 10.9)])
    m.push((0, 0, -1.4))
    W, L = 9.4, 13.2
    ws, e, rg = corps(m, W, L, [(1.1, "stone", {}), (5.4, "plaster", {})], 44, "z", side=.8, front=.3, back=.7, gslot="plaster", thick=.44, ornate=False, purlins=0)
    for w in (ws[1], ws[3]):
        for i in range(4):
            u = L * (i + .5) / 4
            w.rect(u - .74, 2.0, u + .74, 4.75, .02, "ground")
            w.rect(u - .52, 2.2, u + .52, 4.75, .035, "glass", [(0, 0), (1.04, 0), (1.04, 2.5), (0, 2.5)], .11 + .2 * i)
            arc(w, u, 4.72, .54)
            w.box(u - .85, 1.9, 0, u + .85, 2.04, .16, "ground", .02)
            for k in range(4):
                w.box(u - .52, 2.6 + .5 * k, .03, u + .52, 2.64 + .5 * k, .07, "metal")
            w.box(u - .02, 2.2, .03, u + .02, 5.2, .07, "metal")
        for i in range(1, 4):                               # contreforts
            u = L * i / 4
            w.box(u - .32, 0, 0, u + .32, 4.4, .75, "ground", .03)
            w.box(u - .38, 4.4, 0, u + .38, 4.62, .84, "snow", .05 if B.FINE else 0)
    # Abside au chevet.
    z = -L / 2
    tour(m, 0, z, [(-.1, 3.55), (1.1, 3.55), (1.1, 3.4), (5.2, 3.4)], "plaster", 24)
    tour(m, 0, z, [(5.1, 3.4), (5.2, 3.9), (5.36, 3.95)], "beam", 24)
    tour(m, 0, z, [(5.30, 3.98), (5.55, 4.0), (5.75, 3.7), (7.6, 1.0), (8.0, .0)], "snow", 24)
    m.pop()
    # Clocher-porche à bulbe savoyard.
    m.push((0, 0, 6.6))
    T = 4.4
    ws, e2, _ = corps(m, T, T, [(5.0, "stone", {"f": [("d", T / 2, 1.8, 3.0)]}), (6.4, "plaster", {k: [("w", T / 2, .9, .8, 1.6, {"panes": 1})] for k in "frl"}), (4.4, "plaster", {})], 0, toit=False)
    arc(ws[0], T / 2, 3.02, .90)
    for w in ws:
        horloge(w, T / 2, 9.9, .82)
        for u in (T / 2 - .72, T / 2 + .72):                # baies du beffroi
            w.rect(u - .62, 12.0, u + .62, 14.1, .02, "ground")
            w.rect(u - .46, 12.15, u + .46, 14.1, .035, "tyre")
            disque(w, u, 14.1, .02, .62, "ground", 0, 0, math.pi, 12)
            disque(w, u, 14.1, .04, .46, "tyre", 0, 0, math.pi, 12)
            for k in range(6):
                w.box(u - .46, 12.25 + .32 * k, .035, u + .46, 12.37 + .32 * k, .13, "beam")
        w.box(-.22, e2 - .15, -.2, T + .22, e2 + .15, .24, "ground", .03)
        w.box(-.24, e2 + .15, -.2, T + .24, e2 + .28, .26, "snow", .04 if B.FINE else 0)
    c = e2 + .2
    pr = lambda k, dy=0.: [(c + y + dy, r * k) for y, r in ((0, 2.35), (.45, 1.95), (.8, 1.72), (1.2, 1.86), (1.75, 1.98), (2.3, 1.80), (2.85, 1.25), (3.25, .78), (3.55, .60))]
    tour(m, 0, 0, pr(1.), "roof", 20)
    tour(m, 0, 0, [(c + 1.95, 2.02), (c + 2.12, 2.04), (c + 2.45, 1.80), (c + 2.95, 1.25), (c + 3.3, .80)], "snow", 20)
    pans(m, 0, 0, .56, c + 3.5, .56, c + 4.6, "frame")
    for n in ((0, 0, 1), (1, 0, 0), (0, 0, -1), (-1, 0, 0)):
        w = Wall(m, np.asarray(n, float) * .54, n)
        w.rect(-.16, c + 3.65, .16, c + 4.45, .02, "lamp")
    tour(m, 0, 0, [(c + 4.55, .80), (c + 4.7, .70), (c + 4.95, .74), (c + 5.3, .60), (c + 5.8, .20), (c + 7.2, .03)], "roof", 14)
    tour(m, 0, 0, [(c + 5.08, .76), (c + 5.35, .60), (c + 5.75, .26)], "snow", 14)
    tour(m, 0, 0, [(c + 7.1, .03), (c + 7.2, .15), (c + 7.35, .17), (c + 7.5, .1), (c + 7.6, .0)], "letters", 10)
    m.box(V(-.05, c + 7.4, -.05), V(.05, c + 8.7, .05), "letters")
    m.box(V(-.36, c + 8.15, -.05), V(.36, c + 8.27, .05), "letters")
    marches(m, -1.6, 1.6, T / 2, 3, .30)
    for s in (-1, 1):
        ws[0].lantern(T / 2 + s * 1.35, 2.6)
    # Auvent du portail.
    m.push((0, 0, T / 2 + .55))
    roof(m, 2.6, 1.0, 4.25, 38, side=.35, front=.35, back=.0, thick=.26, purlins=0, ornate=False)
    for s in (-1, 1):
        m.beam(V(s * 1.45, 4.2, .4), V(s * 1.45, 3.4, -.5), .14, .14, "beam")
    m.pop()
    m.pop()
    for s in (-1, 1):                                       # murets du parvis
        m.box(V(s * 8.2 - .28, 0, -9.5), V(s * 8.2 + .28, .95, 8.6), "stone")
        m.box(V(s * 8.2 - .36, .95, -9.6), V(s * 8.2 + .36, 1.15, 8.7), "snow", .06 if B.FINE else 0)
    mobilier(m, [(-5.2, 8.6, 0), (5.2, 8.6, 0)], [(-3.6, 10.9), (3.6, 10.9)])
    return m


def place():
    m = neuf(42)
    H = 10.0
    m.box(V(-H, -1.6, -H), V(H, .02, H), "stone", 0, ((1, 1), (1, -1)))
    m.grid(V(-H, .04, H), V(H, .04, H), V(H, .04, -H), V(-H, .04, -H), "pave", 1.6 if B.FINE else 6)
    for r, y in ((5.2, .05), (3.9, .055)):
        disque_sol(m, 0, 0, y, r, "ground" if r > 4 else "pave", 28)
    # Fontaine de pierre : bassin octogonal, colonne, vasques et stalactites.
    pans(m, 0, 0, 2.5, .02, 2.45, .95, "stone")
    pans(m, 0, 0, 2.6, .90, 2.6, 1.08, "ground")
    P = pans(m, 0, 0, 2.6, 1.08, 2.15, 1.08, "ground")
    pans(m, 0, 0, 2.15, .6, 2.15, 1.08, "ground", 8)
    disque_sol(m, 0, 0, .92, 2.2, "ice", 8, .5)
    for k in range(8):
        if k % 3:
            a, b = P(k, 2.36, 1.10), P(k + 1, 2.36, 1.10)
            m.push((a + b) / 2, 90 + math.degrees(math.atan2(a[0] - b[0], a[2] - b[2])))
            snow_cap(m, V(0, 0, 0), .92, .24, .16)
            m.pop()
    tour(m, 0, 0, [(.9, .42), (1.2, .30), (2.3, .24), (2.45, .34), (2.6, .28)], "ground", 14)
    tour(m, 0, 0, [(2.2, .25), (2.45, 1.05), (2.62, 1.15), (2.66, 1.05), (2.60, .2)], "ground", 18)
    tour(m, 0, 0, [(2.62, .98), (2.78, .80), (2.86, .3)], "snow", 16)
    tour(m, 0, 0, [(2.7, .20), (3.4, .15), (3.55, .24), (3.62, .0)], "ground", 12)
    tour(m, 0, 0, [(3.55, .05), (3.7, .22), (3.95, .26), (4.2, .16), (4.5, .0)], "letters", 12)
    for i in range(26 if B.FINE else 0):
        t = i * 2.39996
        c = V(math.cos(t) * 1.12, 2.50, math.sin(t) * 1.12)
        m.tube([c, c - UP * (.25 + .8 * m.rng.random())], [.045, .006], "ice", 5, False)
    for x, z, a in ((-7.6, -7.4, 45), (7.6, -7.4, -45)):
        etal(m, x, z, a, ("fabric_a", "fabric_b"))
    for x, z in ((-8.6, 0), (8.6, 0), (0, -8.8)):           # bacs de pierre plantés
        m.box(V(x - 1.0, .02, z - .5), V(x + 1.0, .62, z + .5), "ground", .04 if B.FINE else 0)
        haie(m, x, z, 1.7, True)
    mobilier(m, [(-5.6, 3.6, 120), (5.6, 3.6, -120), (-5.8, -3.2, 60), (5.8, -3.2, -60)], [(-6.6, 6.6), (6.6, 6.6), (-4.6, -7.6), (4.6, -7.6)])
    return m


def pavillon():
    """Corps central des grands programmes (deux parcelles) : porche à arcade, verrière d'escalier, pignon ouvragé."""
    m = neuf(43)
    W = 8.6
    S = {"shutters": True, "box": True}
    ws, e, rg = corps(m, W, 14.4, [
        (3.6, "stone", {"f": [("d", W / 2, 2.0, 2.7), ("w", 1.45, .9, 1.2, 1.7), ("w", W - 1.45, .9, 1.2, 1.7)], "b": [("d", W / 2, 1.4, 2.4)]}),
        (5.8, "plaster", {"f": [("s", W / 2, .3, 2.6, 4.9, 3), ("w", 1.4, .7, 1.0, 1.5, S), ("w", W - 1.4, .7, 1.0, 1.5, S), ("w", 1.4, 3.55, 1.0, 1.5, S), ("w", W - 1.4, 3.55, 1.0, 1.5, S)],
                          "b": [("w", u, v, 1.1, 1.4, {"shutters": True}) for u in (2.2, 6.4) for v in (.7, 3.55)]}),
        (3.9, "siding", {"f": [("w", W / 2, .35, 2.6, 2.3, {"panes": 4, "bars": 1, "snow": False}), ("w", 1.4, .75, 1.0, 1.5, S), ("w", W - 1.4, .75, 1.0, 1.5, S)], "b": [("w", 2.2, .7, 1.1, 1.4), ("w", 6.4, .7, 1.1, 1.4)]})],
        41, "z", side=1.0, front=1.7, back=.8, gable=(2.2, .55, 1.6), purlins=5)
    f = ws[0]
    arc(f, W / 2, 2.72, 1.0)
    f.balcony(1.9, W - 1.9, 9.45, 1.1)
    f.balcony(2.4, W - 2.4, e - .02, .9)
    for k in range(2):
        garland(m, f.pt(1.95 + 2.4 * k, 10.35, 1.12), f.pt(4.3 + 2.4 * k, 10.35, 1.12), .2)
    for s in (-1, 1):
        f.lantern(W / 2 + s * 1.5, 2.3)
        planter(f, W / 2 + s * 1.7, .9, 1.35)
    marches(m, -1.6, 1.6, 7.2, 2, .16)
    chimney(m, 1.8, -3.2, e + 1.2, rg + .6)
    return m


PUBLICS = {"pavillon": pavillon, "mairie": mairie, "ecole": ecole, "poste": poste, "medical": medical, "pompiers": pompiers, "dechets": dechets, "gare": gare,
           "tourisme": tourisme, "parc": parc, "fetes": fetes, "eglise": eglise, "place": place}
