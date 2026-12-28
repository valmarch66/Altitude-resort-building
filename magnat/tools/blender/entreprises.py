"""Bâtiments des entreprises du groupe (sim/firms.gd), dans le style du village. Façade principale vers +z, origine au sol, cour comprise.
Les teintes propres viennent de leur ligne de palette (render/civic_look.gd)."""
import math

import numpy as np

import batiments as B
from batiments import Wall, awning, chimney, planter, roof, snow_cap
from kit import UP, V
from publics import arc, cloture, corps, disque, etal, fleche, mobilier, neuf, oriflamme, panneau, parvis, poteau, tour


def tube(m, *a, **k):
    """Tube gardé aussi dans la version lointaine (grumes, conduite)."""
    c, m.coarse = m.coarse, False
    m.tube(*a, **k)
    m.coarse = c


def rondin(m, a, b, r, neige=False):
    """Grume : écorce, coupe claire aux deux bouts."""
    n = 9 if B.FINE else 5
    tube(m, [a, b], r, "bark", n, False)
    d = (b - a) / np.linalg.norm(b - a)
    side = np.cross(UP, d)
    side /= np.linalg.norm(side)
    up = np.cross(d, side)
    for c, s in ((a, -1), (b, 1)):
        ring = [c + (side * math.cos(t) + up * math.sin(t)) * r for t in np.linspace(0, math.tau, n + 1)]
        for i in range(n):
            p, q = (ring[i], ring[i + 1]) if s > 0 else (ring[i + 1], ring[i])
            m.tri(c, p, q, "rail")


def grumes(m, x, z, l, rows, r=.36, seed=0):
    """Tas de grumes couchées selon x, calé par des pieux, coiffé de neige."""
    rng = np.random.default_rng(seed)
    for k in range(rows):
        for i in range(rows - k):
            zz = z + (i - (rows - k - 1) / 2) * r * 2.02
            yy = r + k * r * 1.74
            q = r * (.88 + .16 * rng.random())
            dx = .35 * (rng.random() - .5)
            rondin(m, V(x - l / 2 + dx, yy, zz), V(x + l / 2 + dx, yy, zz), q)
    w = rows * r
    for sx in (-l * .32, l * .32):
        for s in (-1, 1):
            m.beam(V(x + sx, 0, z + s * (w + .16)), V(x + sx, 1.5, z + s * (w + .30)), .14, .14, "beam")
    top = r + (rows - 1) * r * 1.74 + r
    m.surface(lambda i, j: V(x - l * .47 + l * .94 * i / 8, top - .06 + .15 * math.sin(math.pi * i / 8) ** .5 * [0, 1, 1, 0][j], z - r * .75 + r * 1.5 * j / 3), 8, 3, "snow", x=lambda i, j: .2, flip=True)


def planches(m, x, z, l, w, n, yaw=0.):
    """Pile de planches sur tasseaux, sous un peu de neige."""
    m.push((x, 0, z), yaw)
    y = .18
    for i in range(n):
        m.box(V(-l / 2, y, -w / 2), V(l / 2, y + .26, w / 2), "rail" if i % 2 else "siding", .01 if B.FINE else 0)
        for t in (-.36, 0, .36) if B.FINE else ():
            m.box(V(t * l - .05, y - .09, -w / 2 - .02), V(t * l + .05, y, w / 2 + .02), "beam")
        y += .35
    snow_cap(m, V(0, y - .09, 0), l / 2 + .05, w / 2 + .05, .16)
    m.pop()


def halle(m, W, L, h, pitch, nx, side=.9, front=.9, slot="beam"):
    """Halle de charpente ouverte : poteaux, sablières, fermes et toit enneigé (faîte selon x)."""
    for x in np.linspace(-W / 2, W / 2, nx):
        for z in (-L / 2, L / 2):
            poteau(m, x, z, 0, h, .16, slot, lien=.95)
        m.beam(V(x, h - .12, -L / 2), V(x, h - .12, L / 2), .20, .28, slot)
        k = L / 2 * math.tan(math.radians(pitch))
        m.beam(V(x, h, 0), V(x, h + k - .1, 0), .16, .16, slot)
        for s in (-1, 1):
            m.beam(V(x, h, s * L * .25), V(x, h + k * .5, s * L * .25), .13, .13, slot)
    for z in (-L / 2, L / 2):
        m.beam(V(-W / 2 - .3, h + .02, z), V(W / 2 + .3, h + .02, z), .22, .28, slot)
    m.push((0, 0, 0), 90)
    roof(m, L, W, h + .1, pitch, side=side, front=front, back=front, thick=.42, purlins=5)
    m.pop()


def cuve(m, x, z, y, r, h, slot, dome=.5, n=18):
    tour(m, x, z, [(y, r * .86), (y + .12, r), (y + h, r), (y + h + dome * .55, r * .80), (y + h + dome, r * .22), (y + h + dome + .35, r * .16), (y + h + dome + .36, 0)], slot, n if B.FINE else 9)
    for t in (.18, .82):
        tour(m, x, z, [(y + h * t, r * 1.0), (y + h * t + .02, r * 1.03), (y + h * t + .10, r * 1.03), (y + h * t + .12, r)], "metal", n if B.FINE else 9)


def tonneau(m, x, z, r=.34, y=0.):
    tour(m, x, z, [(y, r * .8), (y + .45, r), (y + .9, r * .8), (y + .91, 0)], "rail", 12 if B.FINE else 7)
    for t in (.12, .30, .60, .78) if B.FINE else ():
        q = r * (1 - .2 * abs(t - .45) / .45)
        tour(m, x, z, [(y + t, q), (y + t + .01, q + .015), (y + t + .05, q + .015), (y + t + .06, q)], "metal", 12)


def palette_sacs(m, x, z, slot, n=3, yaw=0.):
    m.push((x, 0, z), yaw)
    m.box(V(-.6, .02, -.5), V(.6, .16, .5), "rail")
    for k in range(n):
        for i in (-1, 1):
            m.box(V(i * .29 - .27, .17 + .24 * k, -.46), V(i * .29 + .27, .39 + .24 * k, .46), slot, .06 if B.FINE else 0)
    snow_cap(m, V(0, .17 + .24 * n, 0), .56, .46, .10)
    m.pop()


W2 = {"shutters": True}


def scierie():
    m = neuf(61)
    parvis(m, 11.0, 9.4, [(-10.4, 10.4, 2.2, 9.0)])
    m.push((-2.4, 0, -3.6))
    halle(m, 14.0, 8.6, 4.8, 27, 5)
    for i in range(24):                                      # fond en bardage à claire-voie
        x = -6.9 + i * .6
        m.box(V(x - .24, .1, -4.32), V(x + .24, 4.6, -4.24), "siding")
    m.box(V(-7.0, 0, -4.4), V(7.0, .8, -4.2), "stone")
    # Banc de scie : rails, chariot, grume entamée, lame à ruban et sa capote.
    for z in (-.55, .55):
        m.box(V(-6.6, .55, z - .06), V(6.6, .68, z + .06), "metal")
    for x in np.linspace(-6.2, 6.2, 8):
        m.box(V(x - .10, 0, -.75), V(x + .10, .55, .75), "beam")
    rondin(m, V(-6.0, 1.12, 0), V(-.6, 1.12, 0), .44)
    for k in range(3):
        m.box(V(.8, .72 + .24 * k, -.42), V(5.6, .90 + .24 * k, .42), "rail", .01)
    m.box(V(-.45, .4, -1.35), V(.35, 3.0, -.62), "coat", .08 if B.FINE else 0)
    m.box(V(-.45, 2.15, -.70), V(.35, 3.0, .75), "coat", .08 if B.FINE else 0)
    m.box(V(-.08, .7, -.1), V(-.02, 2.2, .1), "chrome")
    for x in (-4.6, 0, 4.6):
        tour(m, x, 1.2, [(4.05, .30), (4.25, .10), (4.4, .03)], "metal", 10)
        tour(m, x, 1.2, [(4.0, .0), (4.02, .22), (4.08, .22)], "lamp", 10)
    m.pop()
    m.push((7.4, 0, -4.8))                                    # bureau
    ws, e, rg = corps(m, 5.0, 6.0, [(1.0, "stone", {}), (2.4, "siding", {"f": [("w", 1.5, .2, 1.2, 1.3, W2)], "r": [("w", 1.9, .2, 1.1, 1.3), ("w", 4.2, .2, 1.1, 1.3)]})], 36, "z", gable=(1.1, .4, 1.0))
    ws[0].door(3.6, 0, 1.1, 2.2)
    ws[0].lantern(2.7, 2.2)
    chimney(m, -1.2, -1.2, e + .6, rg + .6)
    m.pop()
    # Convoyeur et tas de sciure.
    m.beam(V(-9.0, .9, -1.2), V(-9.6, 3.6, 3.4), .7, .16, "metal")
    for t in (.25, .7):
        q = V(-9.0, .9, -1.2) * (1 - t) + V(-9.6, 3.6, 3.4) * t
        m.box(V(q[0] - .08, 0, q[2] - .08), V(q[0] + .08, q[1], q[2] + .08), "beam")
    tour(m, -9.5, 4.4, [(0, 1.5), (.5, 1.15), (1.3, .55), (1.75, .1), (1.78, 0)], "rail", 16 if B.FINE else 8)
    tour(m, -9.5, 4.4, [(1.05, .72), (1.45, .48), (1.86, .10), (1.88, 0)], "snow", 12)
    grumes(m, -3.9, 6.5, 6.2, 5, seed=3)
    planches(m, 2.8, 4.0, 4.4, 1.3, 5)
    planches(m, 2.8, 6.6, 4.4, 1.3, 4)
    planches(m, 7.6, 4.6, 3.6, 1.3, 6, 90)
    w = Wall(m, (-2.4 - 7.0, 0, .85), (0, 0, 1))
    panneau(w, "SCIERIE", 7.0, 3.62, .42, .12, 3.6)
    return m


def menuiserie():
    m = neuf(62)
    parvis(m, 9.6, 8.4, [(-4.6, 5.6, 3.0, 8.4)])
    m.push((-.8, 0, -1.8))
    W, L = 12.0, 9.4
    ws, e, rg = corps(m, W, L, [
        (3.7, "plaster", {"f": [("g", 3.0, 3.6, 3.0), ("d", 6.3, 1.1, 2.4), ("s", 9.3, .55, 3.7, 2.2, 4)], "r": [("w", u, 1.0, 1.5, 1.6) for u in (2.2, 4.8, 7.4)], "l": [("w", u, 1.0, 1.5, 1.6) for u in (2.2, 7.4)], "b": [("w", u, 1.1, 1.4, 1.4) for u in (2.4, 6, 9.6)]}),
        (1.5, "siding", {})], 38, "z", side=1.2, front=1.9, back=.8, purlins=7)
    f = ws[0]
    f.balcony(1.6, W - 1.6, 3.85, 1.2, posts=(1.8, W - 1.8), top=e + .9)
    g = Wall(m, f.pt(0, 0, .02), f.n)
    t = math.tan(math.radians(38))
    for i in range(5):                                       # verrière de l'atelier du haut
        a, b = 3.5 + i, 4.5 + i
        top = lambda u: e + min(u, W - u) * t - .9
        q = [(a, e - .6), (b, e - .6), (b, top(b)), (a, top(a))]
        m.quad(*[g.pt(u, v, .05) for u, v in q], "glass", [(u - a, v - e) for u, v in q], x=.09 * i + .05)
        g.box(a - .06, e - .6, 0, a + .06, top(a), .13, "beam")
    g.box(8.44, e - .6, 0, 8.56, top(8.5), .13, "beam")
    panneau(f, "MENUISERIE", W / 2 + .2, 3.12, .40, .16, 5.2)
    for u in (.5, 5.3, W - .5):
        f.lantern(u, 2.4)
    chimney(m, 3.0, -2.0, e + 1.0, rg + .5)
    m.pop()
    # Appentis de séchage, planches, fenêtres et porte en attente de pose.
    m.push((7.4, 0, -2.0))
    for z in (-3.4, 0, 3.4):
        poteau(m, 1.5, z, 0, 2.6, .12, lien=.6)
    m.quad(V(-2.0, 3.5, 4.0), V(1.9, 2.6, 4.0), V(1.9, 2.6, -4.0), V(-2.0, 3.5, -4.0), "roof")
    m.quad(V(-2.0, 3.42, -4.0), V(1.9, 2.52, -4.0), V(1.9, 2.52, 4.0), V(-2.0, 3.42, 4.0), "siding")
    m.surface(lambda i, j: V(-2.0 + 3.95 * i / 5, 3.52 - .9 * i / 5 * .985 + .26 * (0 if i == 5 else 1) * [0, 1, 1, 1, 1, 0][j], 4.05 - 8.1 * j / 5), 5, 5, "snow", x=lambda i, j: .2)
    m.pop()
    planches(m, 7.6, -3.8, 3.2, 1.6, 6, 90)
    planches(m, 7.6, .4, 3.2, 1.6, 5, 90)
    for i, x in enumerate((-8.3, -7.0)):
        q = Wall(m, (x - .55, .05, 3.2), (0, .0, 1))
        q.box(0, 0, -.06, 1.1, 1.7, .06, "frame", .02)
        for a in (.10, .60):
            for b in (.10, .92):
                q.glass(a, b, a + .40, b + .68, .07)
    m.box(V(-9.0, 0, 2.8), V(-6.2, .08, 3.6), "rail")
    planter(Wall(m, (0, 0, 3.0), (0, 0, 1)), 1.2, .6, 1.1)
    mobilier(m, [(3.2, 3.6, 0)], [(6.4, 6.8)])
    cloture(m, [(-9.2, 6.8), (-9.2, -7.8), (9.2, -7.8)], 1.1)
    return m


def btp():
    m = neuf(63)
    parvis(m, 11.0, 9.2, [(-10.4, 10.4, .8, 9.0)], "ground")
    m.push((-2.6, 0, -4.2))
    W = 14.6
    ws, e, rg = corps(m, W, 8.6, [
        (4.4, "stone", {"f": [("g", 2.7, 3.7, 3.7), ("g", 7.3, 3.7, 3.7), ("g", 11.9, 3.7, 3.7)], "l": [("w", 2.4, 1.5, 1.4, 1.5), ("w", 6.2, 1.5, 1.4, 1.5)], "b": [("w", u, 1.6, 1.6, 1.3) for u in (2.7, 7.3, 11.9)]}),
        (1.5, "siding", {"f": [("w", u, .3, 2.0, .9, {"panes": 3, "bars": 0}) for u in (2.7, 7.3, 11.9)]})], 30, "x", side=1.1, front=1.0, back=.9, gable=(1.2, .4, 1.1))
    f = ws[0]
    panneau(f, "BÂTIMENT ET TRAVAUX", W / 2, 4.05, .38, .16, 9.6)
    for u in (.45, 5.0, 9.6, W - .45):
        f.lantern(u, 3.1)
    chimney(m, 4.6, -1.0, e + 1.0, rg + .4)
    m.pop()
    m.push((7.6, 0, -4.4))                                    # bureaux
    ws, e, rg = corps(m, 5.2, 7.4, [(3.0, "plaster", {"f": [("d", 1.4, 1.1, 2.3), ("w", 3.5, .9, 1.6, 1.5)], "r": [("w", 2.0, .9, 1.3, 1.5), ("w", 5.2, .9, 1.3, 1.5)]}),
                                   (2.7, "siding", {"f": [("w", 1.4, .7, 1.2, 1.4, W2), ("w", 3.7, .7, 1.2, 1.4, W2)], "r": [("w", 2.0, .7, 1.2, 1.4, W2), ("w", 5.2, .7, 1.2, 1.4, W2)]})], 34, "z", side=.8, front=1.3, purlins=5)
    m.pop()
    # Potence de levage à flèche tournante.
    x, z = -9.3, 4.6
    m.box(V(x - .7, 0, z - .7), V(x + .7, .5, z + .7), "ground", .03)
    n = 9 if B.FINE else 3
    for a, b in ((-.32, -.32), (.32, -.32), (.32, .32), (-.32, .32)):
        m.beam(V(x + a, .5, z + b), V(x + a, 8.6, z + b), .10, .10, "letters")
    for i in range(n):
        y0, y1 = .5 + 8.1 * i / n, .5 + 8.1 * (i + 1) / n
        for s in (-.32, .32):
            m.beam(V(x - .32, y0, z + s), V(x + .32, y1, z + s), .06, .06, "letters")
            m.beam(V(x + s, y0, z + .32), V(x + s, y1, z - .32), .06, .06, "letters")
    for s in (-.28, .28):
        m.beam(V(x - 2.2, 8.7, z + s), V(x + 8.4, 8.7, z + s), .10, .10, "letters")
    m.beam(V(x - 2.2, 9.5, z), V(x + 8.4, 9.1, z), .10, .10, "letters")
    for i in range(14 if B.FINE else 5):
        k = 14 if B.FINE else 5
        a, b = x - 2.2 + 10.6 * i / k, x - 2.2 + 10.6 * (i + 1) / k
        for s in (-.28, .28):
            m.beam(V(a, 8.7, z + s), V((a + b) / 2, 9.3, z), .05, .05, "letters")
            m.beam(V((a + b) / 2, 9.3, z), V(b, 8.7, z + s), .05, .05, "letters")
    m.box(V(x - 2.4, 7.9, z - .5), V(x - 1.2, 8.8, z + .5), "ground", .03)
    m.beam(V(x + 6.4, 8.6, z), V(x + 6.4, 3.3, z), .04, .04, "metal")
    m.box(V(x + 5.3, 2.9, z - .5), V(x + 7.5, 3.3, z + .5), "rail", .01)
    # Casiers de sable et gravier, briques, tuyaux, bétonnière.
    for i in range(4):
        m.box(V(1.6 + 2.5 * i, 0, 6.2), V(1.8 + 2.5 * i, 1.2, 8.4), "stone")
    m.box(V(1.6, 0, 8.3), V(9.3, 1.2, 8.55), "stone")
    for i, s in enumerate(("rail", "stone", "ground")):
        tour(m, 2.95 + 2.5 * i, 7.3, [(0, 1.05), (.45, .75), (1.0, .2), (1.1, 0)], s, 12 if B.FINE else 7)
        tour(m, 2.95 + 2.5 * i, 7.3, [(.78, .45), (1.05, .25), (1.18, 0)], "snow", 10)
    for i in range(3):
        palette_sacs(m, -6.4 + 1.6 * i, 7.6, ("fabric_a", "fabric_b", "fabric_a")[i], 3 + i % 2)
    m.push((-1.2, 0, 6.9), 20)
    m.box(V(-.5, .0, -.4), V(.5, .5, .4), "coat", .03)
    m.tube([V(-.55, .75, 0), V(-.1, 1.05, 0), V(.55, 1.45, 0)], .48, "letters", 12 if B.FINE else 7)
    m.pop()
    return m


def hydro():
    m = neuf(64)
    parvis(m, 10.4, 9.0, [(-6.2, 4.4, 2.6, 9.0)])
    # Salle des machines : pierre, hautes baies cintrées.
    m.push((-1.6, 0, -2.2))
    W, L = 11.6, 8.8
    B3 = [("s", u, 1.0, 1.8, 3.0, 2) for u in (2.1, 9.5)]
    ws, e, rg = corps(m, W, L, [(5.6, "stone", {"f": B3, "r": [("s", u, 1.0, 1.7, 3.0, 2) for u in (2.2, 6.6)], "l": [("s", u, 1.0, 1.7, 3.0, 2) for u in (2.2, 6.6)]})], 40, "z", side=.8, front=.9, back=.7, gslot="stone", ornate=False)
    for w, us in ((ws[0], (2.1, 9.5)), (ws[1], (2.2, 6.6)), (ws[3], (2.2, 6.6))):
        for u in us:
            arc(w, u, 4.06, .88)
    f = ws[0]
    f.door(W / 2, 0, 2.2, 3.2)
    arc(f, W / 2, 3.26, 1.08)
    panneau(f, "CENTRALE DES CIMES", W / 2, 5.05, .38, .12, 7.8)
    disque(f, W / 2, e + 2.1, .06, .95, "ground", .72)
    disque(f, W / 2, e + 2.1, .05, .74, "glass")
    for u in (4.1, 7.5):
        f.lantern(u, 2.6)
    m.pop()
    # Conduite forcée qui descend du talus, sur ses massifs.
    pts = [V(7.6, 6.6, -9.4), V(7.0, 4.4, -6.6), V(6.4, 2.2, -3.8), V(5.6, 1.2, -2.0), V(4.0, 1.1, -1.4)]
    tube(m, pts, .62, "coat", 14 if B.FINE else 8)
    for i in (1, 2):
        p = pts[i]
        m.box(V(p[0] - .95, -.4, p[2] - .55), V(p[0] + .95, p[1] - .1, p[2] + .55), "stone", .04 if B.FINE else 0)
        m.tube([p - unit3(pts[i + 1] - p) * .12, p + unit3(pts[i + 1] - p) * .12], .74, "metal", 14 if B.FINE else 8)
    m.surface(lambda i, j: (pts[0] * (1 - i / 6) + pts[2] * (i / 6)) + V((j - 1.5) * .34, .58 - .10 * (j - 1.5) ** 2 + .05, 0), 6, 3, "snow", x=lambda i, j: .2, flip=True)
    # Canal de fuite : l'eau claire repart en marches.
    for k in range(4):
        z0, z1, y = -1.0 + 2.5 * k, 1.5 + 2.5 * k, .42 - .12 * k
        m.grid(V(6.2, y, z1), V(9.4, y, z1), V(9.4, y, z0), V(6.2, y, z0), "ice", 1.2)
        m.quad(V(6.2, y - .12, z1 + .01), V(9.4, y - .12, z1 + .01), V(9.4, y, z1 + .01), V(6.2, y, z1 + .01), "snow")
    for x in (6.0, 9.6):
        m.box(V(x - .22, -.2, -1.2), V(x + .22, .85, 9.0), "stone", .04 if B.FINE else 0)
        m.box(V(x - .26, .85, -1.2), V(x + .26, .97, 9.0), "snow", .04 if B.FINE else 0)
    m.box(V(5.7, .85, 2.6), V(9.9, 1.0, 4.0), "rail", .02)
    for z in (2.6, 4.0):
        m.beam(V(5.8, 1.9, z), V(9.8, 1.9, z), .09, .09, "beam")
        for x in (5.9, 7.8, 9.7):
            m.beam(V(x, 1.0, z), V(x, 1.9, z), .09, .09, "beam")
    # Poste de transformation et départ de ligne.
    m.box(V(-9.6, 0, -4.2), V(-8.0, 1.9, -2.2), "shutter", .04 if B.FINE else 0)
    for i in range(5):
        m.box(V(-9.75, .3, -4.0 + .4 * i), V(-7.85, 1.6, -3.9 + .4 * i), "metal")
    for z in (-3.8, -3.2, -2.6):
        tour(m, -8.8, z, [(1.9, .10), (2.05, .16), (2.15, .09), (2.3, .15), (2.4, .08), (2.55, .13), (2.65, .03)], "door", 9)
    poteau(m, -8.8, 1.4, 0, 8.2, .15)
    m.beam(V(-8.8, 7.5, .3), V(-8.8, 7.5, 2.5), .14, .16, "beam")
    for z in (.5, 1.4, 2.3):
        tour(m, -8.8, z, [(7.58, .10), (7.72, .14), (7.86, .04)], "door", 8)
        m.beam(V(-8.8, 2.65, -3.8 + (z - .5) * .66), V(-8.8, 7.8, z), .03, .03, "metal")
    cloture(m, [(-10.0, 3.2), (-10.0, -5.2), (-7.4, -5.2)], 1.2)
    mobilier(m, [], [(-5.6, 7.6), (4.2, 7.6)])
    return m


def unit3(v):
    return v / np.linalg.norm(v)


def fromagerie():
    m = neuf(65)
    parvis(m, 9.6, 8.8, [(-6.6, 6.6, 2.8, 8.8)])
    m.push((0, 0, -2.2))
    W, L = 12.6, 9.6
    ws, e, rg = corps(m, W, L, [
        (3.5, "stone", {"f": [("s", 2.8, .7, 3.4, 2.1, 3), ("d", 6.3, 1.4, 2.5), ("s", 9.8, .7, 3.4, 2.1, 3)], "r": [("w", u, 1.0, 1.2, 1.4) for u in (2.4, 7.2)], "l": [("w", u, 1.0, 1.2, 1.4) for u in (2.4, 7.2)], "b": [("w", u, 1.2, 1.0, 1.1) for u in (3, 6.3, 9.6)]}),
        (2.7, "siding", {"f": [("w", u, .75, 1.1, 1.4, W2) for u in (2.2, 4.7, 7.9, 10.4)], "r": [("w", u, .75, 1.1, 1.4, W2) for u in (2.4, 7.2)], "l": [("w", u, .75, 1.1, 1.4, W2) for u in (2.4, 7.2)]})],
        27, "z", side=1.5, front=2.3, back=.9, purlins=7, gable=(1.5, .35, 1.2))
    f = ws[0]
    f.balcony(.8, W - .8, 3.62, 1.35, posts=(1.0, 4.4, 8.2, W - 1.0), top=e + .8)
    for u in (2.8, 9.8):
        awning(f, u, 3.0, 3.6, 1.1)
    panneau(f, "FROMAGERIE", W / 2, 3.88, .46, 1.44, 6.0)
    for u in (5.2, 7.4):
        f.lantern(u, 2.3)
    chimney(m, 3.4, -2.6, e + .8, rg + .5)
    chimney(m, -3.2, -.4, e + .8, rg + .7, .6, .6)
    m.pop()
    # Étal de meules, bidons de lait, chaudron de cuivre sur son foyer.
    etal(m, -7.0, 5.0, 90, ("fabric_a", "fabric_b"))
    for i in range(3):
        for k in range(3 - i):
            tour(m, 5.2 + .74 * k + .37 * i, 3.9, [(.02 + .22 * i, .34), (.04 + .22 * i, .36), (.20 + .22 * i, .36), (.22 + .22 * i, .34), (.221 + .22 * i, 0)], "letters", 14 if B.FINE else 8)
    for i, (x, z) in enumerate(((7.9, 4.0), (8.5, 4.6), (7.8, 5.0), (8.6, 3.4))):
        tour(m, x, z, [(.03, .24), (.62, .25), (.78, .15), (.92, .15), (.94, .20), (1.0, .20), (1.02, 0)], "metal", 12 if B.FINE else 7)
    tour(m, 6.0, 6.8, [(0, .62), (.42, .60), (.44, .2)], "stone", 12)
    tour(m, 6.0, 6.8, [(.42, .30), (.55, .56), (.95, .68), (1.22, .70), (1.26, .74), (1.28, .66), (1.05, .60), (1.0, 0)], "chrome", 16 if B.FINE else 9)
    for x in (-3.6, 3.6):
        oriflamme(m, x, 7.6, "fabric_a", 4.6)
    mobilier(m, [(-3.6, 5.4, 0), (3.2, 5.4, 0)], [(-5.6, 7.8), (5.6, 7.9)])
    return m


def brasserie():
    m = neuf(66)
    parvis(m, 10.8, 9.0, [(-10.2, 6.0, 2.0, 9.0)])
    m.push((-1.6, 0, -3.2))
    W, L = 14.0, 8.8
    ws, e, rg = corps(m, W, L, [
        (1.0, "stone", {}),
        (4.0, "plaster", {"r": [("w", u, .6, 1.4, 1.7) for u in (2.4, 6.4)], "l": [("w", u, .6, 1.4, 1.7) for u in (2.4, 6.4)], "b": [("w", u, .8, 1.3, 1.5) for u in (2.8, 7, 11.2)],
                          "f": [("w", 12.3, .4, 1.5, 2.0)]}),
        (1.2, "siding", {})], 33, "x", side=1.1, front=1.0, back=1.0, gable=(1.4, .5, 1.2))
    f = ws[0]
    # Salle de brassage : cuves de cuivre derrière un grand vitrage.
    f.box(1.0, .5, .0, 7.4, 4.6, .10, "ground", .03)
    for i in range(5):
        a, b = 1.2 + 1.22 * i, 1.2 + 1.22 * (i + 1)
        f.glass(a + .04, .7, b - .04, 4.4, .13, "shopglass")
        f.box(a - .05, .7, .10, a + .05, 4.4, .22, "beam", .01)
    f.box(7.25, .7, .10, 7.35, 4.4, .22, "beam", .01)
    f.box(1.2, 2.9, .10, 7.3, 3.0, .20, "beam")
    f.door(9.2, 0, 1.6, 2.6)
    panneau(f, "BRASSERIE", 9.6, 5.35, .52, .16, 5.6)
    for u in (8.0, 10.4, 13.6):
        f.lantern(u, 2.5)
    chimney(m, 4.0, -1.4, e + 1.0, rg + .8)
    m.pop()
    for i, x in enumerate((-6.6, -4.2)):                      # deux cuves en vitrine, dehors sous l'auvent
        cuve(m, x, 2.2, .2, .82, 1.5, "chrome", .7)
        m.tube([V(x, 3.0, 2.2), V(x, 3.6, 2.2), V(x, 3.75, 1.7), V(x, 3.7, 1.25)], .09, "chrome", 8)
    # Silos à malt.
    for x in (7.3, 9.4):
        for a in np.linspace(0, math.tau, 5)[:4] + .78:
            m.beam(V(x + math.cos(a) * .7, 0, -5.4 + math.sin(a) * .7), V(x + math.cos(a) * .7, 1.7, -5.4 + math.sin(a) * .7), .12, .12, "metal")
        tour(m, x, -5.4, [(.9, .16), (1.7, .92), (6.2, .92), (6.25, .95)], "metal", 18 if B.FINE else 9)
        tour(m, x, -5.4, [(6.2, .98), (6.75, .55), (7.1, .08), (7.12, 0)], "snow", 16 if B.FINE else 8)
    m.beam(V(7.3, 6.6, -5.4), V(5.0, 5.6, -4.4), .22, .22, "metal")
    # Terrasse : tables, bancs, tonneaux, guirlandes.
    for i, (x, z) in enumerate(((-7.6, 5.4), (-4.4, 5.4), (-1.2, 5.4), (-6.0, 7.7), (-2.8, 7.7))):
        m.box(V(x - 1.1, .72, z - .36), V(x + 1.1, .80, z + .36), "rail", .01)
        for s in (-1, 1):
            m.box(V(x + s * .8 - .06, 0, z - .3), V(x + s * .8 + .06, .72, z + .3), "beam")
            m.box(V(x - 1.1, .42, z + s * .72 - .14), V(x + 1.1, .48, z + s * .72 + .14), "rail", .01)
            for u in (-.8, .8):
                m.box(V(x + u - .04, 0, z + s * .72 - .1), V(x + u + .04, .42, z + s * .72 + .1), "beam")
    for x, z, y in ((7.0, 3.0, 0), (7.8, 3.0, 0), (8.6, 3.0, 0), (7.4, 3.0, .92), (8.2, 3.0, .92), (7.8, 3.0, 1.84)):
        tonneau(m, x, z, .38, y)
    from batiments import garland
    for a, b in ((-9.6, -4.4), (-4.4, .8)):
        garland(m, V(a, 3.4, 6.6), V(b, 3.4, 6.6), .35)
    for x in (-9.6, -4.4, .8):
        poteau(m, x, 6.6, 0, 3.5, .08)
    mobilier(m, [], [(3.4, 7.4)])
    return m


def cars():
    m = neuf(67)
    parvis(m, 11.2, 9.4, [(-10.8, 10.8, .4, 9.2)], "ground")
    m.push((-2.2, 0, -4.4))
    W = 14.8
    ws, e, rg = corps(m, W, 8.6, [
        (4.9, "plaster", {"f": [("g", 2.8, 3.9, 4.2), ("g", 7.4, 3.9, 4.2), ("g", 12.0, 3.9, 4.2)], "l": [("w", 2.4, 1.8, 1.5, 1.7), ("w", 6.2, 1.8, 1.5, 1.7)], "b": [("w", u, 2, 1.8, 1.5) for u in (2.8, 7.4, 12.0)]}),
        (1.3, "siding", {})], 26, "x", side=1.2, front=1.0, back=.9, gable=(1.3, .3, .9))
    f = ws[0]
    panneau(f, "AUTOCARS DES CIMES", W / 2, 5.4, .46, .14, 10.4)
    for u in (.45, 5.1, 9.7, W - .45):
        f.lantern(u, 3.4)
    m.pop()
    m.push((7.9, 0, -4.6))                                    # guichet et salle d'attente
    ws, e, rg = corps(m, 5.4, 7.2, [(3.4, "stone", {"f": [("s", 1.7, .6, 2.2, 2.0, 2), ("d", 4.1, 1.2, 2.4)], "r": [("s", 2.3, .7, 2.6, 1.9, 3), ("w", 5.4, 1.0, 1.2, 1.5)]})], 34, "z", side=.8, front=1.5, purlins=5, gable=(1.3, .3, 1.0))
    ws[0].lantern(3.2, 2.3)
    m.pop()
    # Auvent de la pompe et pompe à gazole.
    for x in (6.4, 9.4):
        poteau(m, x, 3.6, 0, 3.5, .12)
    m.box(V(5.6, 3.5, 2.0), V(10.2, 3.75, 5.2), "beam", .02)
    snow_cap(m, V(7.9, 3.75, 3.6), 2.4, 1.7, .26)
    m.box(V(7.3, 0, 3.0), V(8.5, .16, 4.2), "ground", .02)
    m.box(V(7.6, .16, 3.35), V(8.2, 1.7, 3.85), "coat", .05 if B.FINE else 0)
    m.box(V(7.68, 1.1, 3.85), V(8.12, 1.5, 3.88), "board")
    m.tube([V(8.22, 1.2, 3.6), V(8.45, .6, 3.6), V(8.35, 1.3, 3.75)], .035, "tyre", 6)
    # Pneus et portique de lavage.
    for k in range(3):
        tour(m, -9.9, -1.2, [(.02 + .28 * k, .30), (.02 + .28 * k, .50), (.14 + .28 * k, .55), (.26 + .28 * k, .50), (.26 + .28 * k, .30)], "tyre", 14 if B.FINE else 7)
    mobilier(m, [(9.6, -.2, 0)], [(-10.2, 8.4), (10.2, 8.4)])
    return m


def blanchisserie():
    m = neuf(68)
    parvis(m, 9.4, 8.2, [(-8.8, 5.0, 2.4, 8.2)])
    m.push((-1.0, 0, -2.4))
    W, L = 12.4, 8.8
    ws, e, rg = corps(m, W, L, [
        (3.6, "plaster", {"f": [("s", 2.4, .8, 2.8, 2.0, 3), ("d", 5.2, 1.2, 2.4), ("g", 9.2, 3.8, 3.0)], "r": [("w", u, 1.0, 1.4, 1.5) for u in (2.3, 6.5)], "l": [("w", u, 1.0, 1.4, 1.5) for u in (2.3, 6.5)], "b": [("w", u, 1.3, 1.4, 1.3) for u in (2.6, 6.2, 9.8)]}),
        (2.4, "siding", {"f": [("w", u, .6, 1.2, 1.3, W2) for u in (2.4, 5.2, 8.0, 10.4)]})], 32, "x", side=1.1, front=1.0, back=.9, gable=(1.2, .5, 1.1))
    f = ws[0]
    panneau(f, "BLANCHISSERIE", 4.2, 3.42, .38, .16, 6.4)
    for u in (3.95, 6.2, 11.7):
        f.lantern(u, 2.3)
    for x in (-3.6, 0, 3.6):                                  # cheminées de vapeur
        chimney(m, x, -1.6, e + .9, rg + .5, .6, .6)
    m.pop()
    # Étendoir : draps gonflés par le vent.
    for z in (1.0, -2.4, -5.6):
        poteau(m, 7.6, z, 0, 2.5, .09)
        m.beam(V(6.4, 2.45, z), V(8.8, 2.45, z), .10, .10, "beam")
    n = 6 if B.FINE else 2
    for x in (6.6, 7.6, 8.6):
        m.beam(V(x, 2.5, 1.0), V(x, 2.5, -5.6), .03, .03, "metal")
        for k, (a, b) in enumerate(((.8, -1.0), (-1.2, -2.2), (-2.6, -4.2), (-4.4, -5.4))):
            s = ("fabric_b", "fabric_a", "fabric_b", "coat")[(k + int(x)) % 4]
            for fl in (False, True):
                m.surface(lambda i, j: V(x + .16 * math.sin(i * 1.1 + k) * j / 4 + (.008 if fl else 0), 2.48 - 1.55 * j / 4, a + (b - a) * i / n), n, 4, s, flip=fl)
    # Chariots de linge.
    for i, (x, z) in enumerate(((-6.2, 3.6), (-4.9, 3.9), (3.9, 3.2))):
        m.push((x, 0, z), 15 * i - 10)
        for a in (-.35, .35):
            for b in (-.5, .5):
                m.box(V(a - .05, 0, b - .05), V(a + .05, .16, b + .05), "tyre")
                m.box(V(a - .03, .16, b - .03), V(a + .03, 1.2, b + .03), "chrome")
        m.box(V(-.42, .2, -.58), V(.42, .95, .58), "coat" if i % 2 else "fabric_a", .05 if B.FINE else 0)
        m.surface(lambda p, q: V(-.40 + .8 * p / 4, .95 + .28 * math.sin(math.pi * p / 4) * math.sin(math.pi * q / 4), .55 - 1.1 * q / 4), 4, 4, "fabric_b")
        m.pop()
    mobilier(m, [], [(5.2, 7.2), (-8.6, 7.2)])
    cloture(m, [(5.6, 2.0), (9.0, 2.0), (9.0, -7.6), (-9.0, -7.6)], 1.1)
    return m


FIRMS = {"scierie": scierie, "menuiserie": menuiserie, "btp": btp, "hydro": hydro, "fromagerie": fromagerie, "brasserie": brasserie, "cars": cars, "blanchisserie": blanchisserie}
