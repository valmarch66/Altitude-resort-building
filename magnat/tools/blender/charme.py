"""Espaces de charme des quartiers (une parcelle chacun) et petit décor de rue : marché, patinoire, lavoir, verger, jeux,
salon de plein air, square d'Auguste ; traîneau, brasero, sapin décoré, fontaine de quartier, tonneaux, bûcher."""
import math

import numpy as np

import batiments as B
import decor as D
from batiments import garland, snow_cap
from kit import UP, V, Mesh, unit
from publics import bonhomme, disque_sol, etal, haie, mobilier, neuf, oriflamme, pans, poteau, tour

H = 10.4


def fin(a, b):
    return a if B.FINE else b


def rad(t, r, y=0., x=0., z=0.):
    return V(x + math.cos(t) * r, y, z - math.sin(t) * r)


def socle(m, sol="pave", bord=1.3):
    """Dalle au ras du trottoir ; une bande de neige tout autour si `bord`."""
    m.box(V(-H, -1.6, -H), V(H, .02, H), "stone", 0, ((1, 1), (1, -1)))
    s = fin(1.7, 6)
    if sol == "snow":
        g = fin(18, 7)
        k = lambda q: min(1, max(0, (H - abs(q)) / 1.2))
        f = lambda x, z: .03 + k(x) * k(z) * (.16 + .13 * math.sin(x * .7 + 1) * math.sin(z * .8 + 2))
        m.surface(lambda i, j: V(-H + 2 * H * i / g, f(-H + 2 * H * i / g, H - 2 * H * j / g), H - 2 * H * j / g), g, g, "snow", x=lambda i, j: .15)
        return
    i = H - bord
    m.grid(V(-i, .05, H), V(i, .05, H), V(i, .05, -i), V(-i, .05, -i), sol, s)
    for a, b, c, d in ((-H, -i, -H, H), (i, H, -H, H), (-i, i, -H, -i)):
        m.grid(V(a, .04, d), V(b, .04, d), V(b, .04, c), V(a, .04, c), "snow", s)
        n = fin(12, 4)
        if b - a < 3:
            r = m.rng.random(40)
            m.surface(lambda p, j: V(a + (b - a) * j / 4, .04 + (.26 + .14 * r[p]) * [0, .8, 1, .7, 0][j] * (0 if p in (0, n) else 1), c + (d - c) * p / n), n, 4, "snow", x=lambda p, j: .2, flip=False)


def allee(m, x0, x1, z0, z1, slot="pave", y=.24):
    m.box(V(x0, -.1, z0), V(x1, y, z1), slot)


def bougie(m, x, z, h=3.4):
    """Mât de bois portant les guirlandes, lanterne en tête."""
    m.box(V(x - .09, 0, z - .09), V(x + .09, h, z + .09), "beam", fin(.02, 0))
    tour(m, x, z, [(h, .16), (h + .06, .16), (h + .34, .12), (h + .36, 0)], "lamp", 6)
    tour(m, x, z, [(h + .34, .22), (h + .52, .03), (h + .6, 0)], "metal", 6)


def tonneau(m, x, z, h=.95, plateau=False, y=0.):
    tour(m, x, z, [(y, .28), (y + h * .5, .38), (y + h, .29), (y + h + .01, 0)], "rail", fin(14, 7))
    for q in (.2, .78):
        tour(m, x, z, [(y + h * q, .36), (y + h * q + .06, .365)], "metal", fin(14, 7))
    if plateau:
        tour(m, x, z, [(y + h, .05), (y + h + .04, .52), (y + h + .10, .52), (y + h + .11, 0)], "beam", fin(16, 8))
        for k in range(fin(3, 0)):
            c = rad(k * 2.1 + .4, .28, 0, x, z)
            tour(m, c[0], c[2], [(y + h + .1, .05), (y + h + .24, .06), (y + h + .25, .0)], ("fabric_a", "frame", "letters")[k], 7)


def brasero(m, x, z, y=0., r=.55):
    for k in range(4):
        m.beam(rad(k * 1.571 + .7, r * .9, y, x, z), rad(k * 1.571 + .7, r * .55, y + .55, x, z), .06, .06, "metal")
    tour(m, x, z, [(y + .32, r * .35), (y + .42, r * .8), (y + .68, r), (y + .72, r * 1.04), (y + .70, r * .9), (y + .56, r * .5)], "metal", fin(16, 8))
    disque_sol(m, x, z, y + .60, r * .86, "lamp", 10)
    for k in range(fin(6, 3)):
        t = k * 1.05
        m.beam(rad(t, r * .6, y + .60, x, z), rad(t + 2.6, r * .15, y + .95, x, z), .09, .09, "bark")
    for k in range(5):                                       # flammes
        c = rad(k * 1.257, r * .30, y + .62, x, z)
        h = .35 + .28 * m.rng.random()
        tour(m, c[0], c[2], [(y + .62, .12), (y + .62 + h * .4, .10), (y + .62 + h, 0)], "lamp", 5)


def fauteuil(m, x, z, yaw, slot="fabric_b"):
    """Fauteuil de montagne en bois et peau de mouton."""
    m.push((x, 0, z), yaw)
    for s in (-.36, .36):
        m.beam(V(s, .0, .42), V(s, .62, .30), .07, .09, "rail")
        m.beam(V(s, .0, -.45), V(s, 1.0, -.30), .07, .09, "rail")
        m.box(V(s - .07, .60, -.42), V(s + .07, .66, .46), "rail")
    m.box(V(-.34, .36, -.34), V(.34, .44, .40), "rail")
    m.quad(V(-.32, .47, .42), V(.32, .47, .42), V(.32, .42, -.26), V(-.32, .42, -.26), slot)
    m.quad(V(-.32, .42, -.26), V(.32, .42, -.26), V(.32, 1.12, -.48), V(-.32, 1.12, -.48), slot)
    m.quad(V(.34, .36, -.34), V(-.34, .36, -.34), V(-.34, 1.10, -.54), V(.34, 1.10, -.54), "rail")
    m.pop()


def parasol(m, x, z, slot="fabric_a", h=2.7, r=1.75):
    m.box(V(x - .045, 0, z - .045), V(x + .045, h + .1, z + .045), "beam")
    tour(m, x, z, [(0, .42), (.10, .42), (.14, .1)], "ground", fin(12, 6))
    n = 8
    p = lambda k, q, y: rad(k * math.tau / n, q, y, x, z)
    for k in range(n):
        m.tri(p(k, r, h - .42), p(k + 1, r, h - .42), V(x, h + .12, z), slot if k % 2 else "fabric_b")
        m.tri(p(k + 1, r, h - .44), p(k, r, h - .44), V(x, h + .08, z), "fabric_b")
        m.quad(p(k, r, h - .60), p(k + 1, r, h - .60), p(k + 1, r, h - .42), p(k, r, h - .42), slot if k % 2 else "fabric_b")
    tour(m, x, z, [(h - .20, r * .66), (h + .10, r * .30), (h + .22, 0)], "snow", fin(10, 6))


def muret(m, a, b, h=.72, e=.24):
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = unit(b - a)
    r = V(-d[2], 0, d[0])
    l = float(np.linalg.norm(b - a))
    m.obox((a + b) / 2 + UP * (h / 2 - .1), (r, UP, np.cross(r, UP)), (e, h / 2 + .1, l / 2), "stone", fin(.03, 0))
    n = fin(max(3, int(l / .9)), 2)
    q = m.rng.random(60)
    m.surface(lambda i, j: a + d * l * i / n + r * (-e - .06 + (2 * e + .12) * j / 4) + UP * (h - .02 + (.15 + .08 * q[i % 60]) * [0, .85, 1, .85, 0][j]), n, 4, "snow", x=lambda i, j: .2)


def sapin_lumiere(h=7.6, seed=5):
    """Boules et ampoules d'un grand sapin : l'arbre lui-même est posé par le jeu."""
    m = Mesh(seed)
    n = fin(120, 40)
    for i in range(n):
        f = (i + .5) / n
        y = .11 * h + .84 * h * f
        r = h * .245 * (1 - f) ** .82 + .12
        c = rad(i * 2.39996 * 1.02, r, y)
        s = .085 if i % 3 else .15
        slot = "lamp" if i % 3 else ("fabric_a", "letters")[i // 3 % 2]
        tour(m, c[0], c[2], [(y - s, 0), (y, s), (y + s, 0)], slot, fin(6, 4))
    for k in range(5):                                       # étoile
        a = math.pi / 2 + k * math.tau / 5
        q = lambda t, r: V(math.cos(t) * r, h + .25 + math.sin(t) * r, .0)
        for z in (.07, -.07):
            t = [q(a, .48) + V(0, 0, 0), q(a + .628, .2), V(0, h + .25, z)]
            m.tri(*(t if z > 0 else t[::-1]), "lamp")
            t = [q(a - .628, .2), q(a, .48), V(0, h + .25, z)]
            m.tri(*(t if z > 0 else t[::-1]), "lamp")
    return m


def buches(m, x, z, yaw, l=2.2, h=1.1):
    """Bûcher couvert, rondins apparents."""
    m.push((x, 0, z), yaw)
    for s in (-1, 1):
        m.box(V(s * l / 2 - .06, 0, -.35), V(s * l / 2 + .06, h + .25, .35), "beam")
    r = .11
    nx, ny = int(l / (2 * r)), int(h / (2 * r * .9))
    if B.FINE:
        for j in range(ny):
            for i in range(nx):
                c = V(-l / 2 + r + 2 * r * i + (r if j % 2 else 0), .1 + r + j * 2 * r * .88, 0)
                if c[0] > l / 2 - r * .5:
                    continue
                k = r * (.82 + .2 * m.rng.random())
                e = .30 + .05 * m.rng.random()
                for zz, sg in ((e, 1), (-e, -1)):
                    p = [c + V(math.cos(t * math.tau / 7) * k * sg, math.sin(t * math.tau / 7) * k, zz) for t in range(7)]
                    for t in range(7):
                        m.tri(p[t], p[(t + 1) % 7], c + V(0, 0, zz), "rail")
        m.box(V(-l / 2, .05, -.27), V(l / 2, h, .27), "bark")
    else:
        m.box(V(-l / 2, .05, -.3), V(l / 2, h, .3), "rail")
    m.box(V(-l / 2 - .2, h + .2, -.55), V(l / 2 + .2, h + .28, .55), "beam")
    snow_cap(m, V(0, h + .28, 0), l / 2 + .2, .55, .22)
    m.pop()


def traineau():
    """Vieux traîneau de ferme garni de sapin, de cadeaux et d'une lanterne."""
    m = Mesh(6)
    for s in (-.55, .55):
        pts = [V(s, .12, -1.5), V(s, .05, -.9), V(s, .05, 1.0), V(s, .16, 1.45), V(s, .46, 1.75), V(s, .80, 1.70)]
        for a, b in zip(pts, pts[1:]):
            m.beam(a, b, .07, .10, "beam")
        for z in (-1.1, 0., .9):
            m.beam(V(s, .08, z), V(s * .9, .52, z), .07, .07, "beam")
    m.box(V(-.62, .50, -1.4), V(.62, .58, 1.2), "rail")
    for s in (-1, 1):
        m.box(V(s * .62 - .03, .58, -1.4), V(s * .62 + .03, 1.0, 1.0), "door", fin(.01, 0))
    m.box(V(-.62, .58, -1.45), V(.62, 1.25, -1.38), "door")
    for x, z, a, h, c in ((-.3, -.95, .28, .42, "fabric_a"), (.28, -.9, .24, .58, "letters"), (-.1, -.35, .33, .34, "coat"), (.35, .0, .2, .30, "fabric_b"), (-.34, .25, .24, .44, "fabric_a")):
        m.box(V(x - a, .58, z - a), V(x + a, .58 + h, z + a), c, fin(.02, 0))
        m.box(V(x - .04, .58, z - a - .01), V(x + .04, .59 + h, z + a + .01), "letters" if c != "letters" else "fabric_a")
    for i in range(fin(7, 3)):
        c = V(-.5 + .17 * i, .60, .75 + .1 * (i % 2))
        tour(m, c[0], c[2], [(.58, .18), (.8, .16), (1.08, .0)], "foliage", 6)
    snow_cap(m, V(0, 1.24, -1.42), .66, .08, .12)
    bougie(m, 0, 1.15, .9)
    return m


def brasero_rue():
    m = Mesh(7)
    brasero(m, 0, 0)
    for k in range(3):
        c = rad(k * 2.094 + .5, 1.35)
        tour(m, c[0], c[2], [(0, .26), (.42, .24), (.43, 0)], "bark", fin(9, 6))
        disque_sol(m, c[0], c[2], .44, .23, "rail", fin(9, 6))
        disque_sol(m, c[0], c[2], .46, .19, "fabric_b", fin(9, 6))
    return m


def tonneaux():
    m = Mesh(8)
    tonneau(m, 0, 0, 1.0, True)
    tonneau(m, 1.15, .25, .8)
    for i in range(fin(5, 2)):
        tour(m, 1.15 - .12 + .12 * (i % 3), .25 + .1 * (i % 2), [(.8, .10), (1.0, .11), (1.28 + .06 * i, .0)], "foliage", 6)
    return m


def fontaine():
    """Fontaine de village : bassin taillé dans un tronc, borne de pierre, filet d'eau gelé."""
    m = Mesh(9)
    m.box(V(-1.5, 0, -.55), V(1.5, .18, .55), "ground", fin(.03, 0))
    m.box(V(-1.35, .18, -.42), V(1.35, .78, .42), "rail", fin(.05, 0))
    m.box(V(-1.20, .66, -.28), V(1.20, .785, .28), "ice")
    m.box(V(-.28, 0, -1.0), V(.28, 1.55, -.46), "stone", fin(.04, 0))
    tour(m, 0, -.73, [(1.55, .38), (1.62, .38), (1.75, .26), (1.95, .0)], "ground", fin(10, 6))
    m.beam(V(0, 1.18, -.5), V(0, 1.12, -.02), .07, .07, "chrome")
    m.tube([V(0, 1.10, -.02), V(0, .95, .02), V(0, .70, .03)], [.05, .06, .10], "ice", 6, False)
    for x in (-.9, .9):
        tour(m, x, -.85, [(0, .22), (.40, .30), (.41, 0)], "beam", fin(10, 6))
        for k in range(fin(5, 1)):
            c = rad(k * 1.3, .15, 0, x, -.85)
            tour(m, c[0], c[2], [(.38, .14), (.62, .12), (.82, 0)], "foliage", 6)
    snow_cap(m, V(0, 1.72, -.73), .26, .26, .18)
    return m


def bucher():
    m = Mesh(10)
    buches(m, 0, 0, 0)
    return m


# ------------------------------------------------------------------------------------------------ espaces d'une parcelle
def marche():
    m = neuf(61)
    socle(m, "pave")
    disque_sol(m, 0, 0, .06, 4.0, "ground", 28)
    disque_sol(m, 0, 0, .065, 3.1, "pave", 28)
    pans(m, 0, 0, 1.5, .05, 1.4, .62, "stone")
    pans(m, 0, 0, 1.6, .58, 1.6, .74, "rail")
    disque_sol(m, 0, 0, .70, 1.5, "snow", 8, .5)
    m.merge(sapin_lumiere(7.6), (0, .6, 0))
    for i, (x, z, a) in enumerate(((-6.9, -6.4, 35), (0, -8.2, 0), (6.9, -6.4, -35), (-7.8, 1.2, 90), (7.8, 1.2, -90))):
        etal(m, x, z, a, (("fabric_a", "fabric_b"), ("coat", "fabric_b"))[i % 2])
    for k in range(6):
        c = rad(k * math.tau / 6 + .52, 6.1)
        bougie(m, c[0], c[2], 3.6)
        d = rad((k + 1) * math.tau / 6 + .52, 6.1)
        garland(m, c + UP * 3.55, d + UP * 3.55, .55)
        garland(m, c + UP * 3.55, V(0, 5.6, 0) + unit(c) * .9, .7)
    for x, z in ((-3.4, 5.9), (3.6, 6.2), (-5.4, 4.4)):
        tonneau(m, x, z, .95, True)
    brasero(m, 5.4, 4.6)
    mobilier(m, [(-4.2, -3.0, 50), (4.2, -3.0, -50)], [])
    return m


def glace():
    m = neuf(62)
    socle(m, "snow")
    allee(m, -2.0, 2.0, 5.5, H)
    a, b = 8.0, 5.9
    n = fin(40, 20)
    P = lambda i, k=1., y=.30: V(math.copysign(abs(math.cos(i * math.tau / n)) ** .75, math.cos(i * math.tau / n)) * a * k, y,
                                 -.9 - math.copysign(abs(math.sin(i * math.tau / n)) ** .75, math.sin(i * math.tau / n)) * b * k)
    for i in range(n):
        m.tri(V(0, .30, -.9), P(i, .97), P(i + 1, .97), "ice")
        if not 28 * n / 40 <= i <= 31 * n / 40:             # portillon côté rue
            p, q = P(i, 1.), P(i + 1, 1.)
            m.beam(p + UP * .35, q + UP * .35, .12, .72, "rail")
            m.beam(p + UP * .74, q + UP * .74, .20, .09, "beam")
            o = unit((p + q) / 2 - V(0, 0, -.9))
            m.quad(p + UP * .79 + o * .1, q + UP * .79 + o * .1, q + UP * .79 - o * .1, p + UP * .79 - o * .1, "snow")
    for i in range(0, n, n // 8):
        c, d = P(i, 1.06, .2), P(i + n // 8, 1.06, .2)
        bougie(m, c[0], c[2], 3.7)
        garland(m, c + UP * 3.4, d + UP * 3.4, .5)
    # Cabane des patins.
    m.push((-6.6, .1, 7.6), 0)
    m.box(V(-2.4, 0, -1.5), V(2.4, 2.5, 1.5), "siding", fin(.03, 0))
    m.box(V(-1.9, 1.0, 1.5), V(.5, 2.0, 1.56), "shopglass")
    m.box(V(-2.1, .88, 1.45), V(.7, 1.0, 1.95), "beam")
    m.box(V(1.1, .05, 1.5), V(1.95, 2.1, 1.56), "door")
    for s in (-1, 1):
        q = [V(-2.9, 2.35, s * 2.1), V(2.9, 2.35, s * 2.1), V(2.9, 3.45, 0), V(-2.9, 3.45, 0)]
        m.quad(*(q if s > 0 else q[::-1]), "roof")
        q = [p + UP * .26 for p in q]
        m.quad(*(q if s > 0 else q[::-1]), "snow")
        e = [V(-2.9, 2.35, s * 2.1), V(2.9, 2.35, s * 2.1), V(2.9, 2.61, s * 2.1), V(-2.9, 2.61, s * 2.1)]
        m.quad(*(e if s > 0 else e[::-1]), "snow")
    for x, s in ((-2.4, -1), (2.4, 1)):
        t = [V(x, 2.5, 1.5), V(x, 2.5, -1.5), V(x, 3.35, 0)]
        m.tri(*(t if s > 0 else [t[1], t[0], t[2]]), "siding")
        for z in (-1, 1):
            m.beam(V(s * 2.9, 2.45, z * 2.1), V(s * 2.9, 3.55, 0), .10, .30, "beam")
    garland(m, V(-2.5, 2.35, 2.1), V(2.5, 2.35, 2.1), .2)
    m.pop()
    mobilier(m, [(3.6, 7.6, 180), (6.4, 7.6, 180)], [])
    brasero(m, 8.6, 8.4, .1)
    return m


def lavoir():
    m = neuf(63)
    socle(m, "pave")
    m.push((0, 0, -3.2))
    m.box(V(-5.2, 0, -3.3), V(5.2, .16, 3.0), "ground", fin(.03, 0))
    m.box(V(-3.9, .16, -1.7), V(3.9, .86, 1.5), "stone", fin(.05, 0))
    m.box(V(-4.1, .80, -1.9), V(4.1, .95, -1.35), "ground", fin(.03, 0))
    m.box(V(-4.1, .80, 1.15), V(4.1, .95, 1.7), "ground", fin(.03, 0))
    for s in (-1, 1):
        m.box(V(s * 3.55, .80, -1.35), V(s * 4.1, .95, 1.15), "ground", fin(.03, 0))
    m.box(V(-3.55, .70, -1.35), V(3.55, .885, 1.15), "ice")
    m.box(V(-5.0, .16, -3.2), V(5.0, 2.5, -2.8), "stone", fin(.03, 0))
    for x in (-1.9, 1.9):
        m.beam(V(x, 1.55, -2.8), V(x, 1.5, -1.5), .09, .09, "chrome")
        m.tube([V(x, 1.47, -1.5), V(x, 1.2, -1.42), V(x, .9, -1.4)], [.05, .07, .13], "ice", 6, False)
    for x in (-4.7, 0, 4.7):
        poteau(m, x, 2.5, .16, 3.0, .14, "beam", .8)
    for x in (-4.7, 4.7):
        m.beam(V(x, 3.05, 2.9), V(x, 3.05, -3.4), .22, .26, "beam")
    m.beam(V(-5.4, 3.0, 2.5), V(5.4, 3.0, 2.5), .24, .28, "beam")
    y, t = 3.15, .62
    for s in (-1, 1):
        q = [V(-6.0, y - .25, s * 3.9 - .2), V(6.0, y - .25, s * 3.9 - .2), V(6.0, y + 2.1, -.2), V(-6.0, y + 2.1, -.2)]
        m.grid(*(q if s > 0 else [q[1], q[0], q[3], q[2]]), "roof", fin(1.6, 6))
        m.grid(*([p - UP * .1 for p in (q if s < 0 else [q[1], q[0], q[3], q[2]])]), "siding", fin(3., 8))
        g = fin(9, 3)
        r = m.rng.random(20)
        m.surface(lambda i, j: V(-6.1 + 12.2 * i / g, y - .25 + 2.35 * j / 4 + (.34 + .08 * r[i]) * (0 if i in (0, g) else 1) * (.2 if j == 0 else 1), s * (4.0 - 4.0 * j / 4) - .2), g, 4, "snow", x=lambda i, j: .3, flip=s < 0)
        for x in (-6.0, 6.0):
            m.beam(V(x, y - .28, s * 3.9 - .2), V(x, y + 2.1, -.2), .14, .32, "beam")
    for x, s in ((-4.9, -1), (4.9, 1)):
        tr = [V(x, 3.15, 3.0), V(x, 3.15, -3.3), V(x, 5.0, -.2)]
        m.tri(*(tr if s > 0 else [tr[1], tr[0], tr[2]]), "siding")
    garland(m, V(-5.2, 2.85, 2.75), V(0, 2.85, 2.75), .35)
    garland(m, V(0, 2.85, 2.75), V(5.2, 2.85, 2.75), .35)
    m.pop()
    m.merge(traineau(), (-5.6, .05, 5.4), 60)
    for x in (-8.3, 8.3):
        haie(m, x, 3.6, 3.4, False)
        haie(m, x, 7.8, 3.2, False)
    tonneau(m, 5.4, 3.0, .9)
    mobilier(m, [(3.2, 6.4, 180), (6.0, 6.0, -140), (0, 5.2, 180)], [(-3.0, 7.9), (3.0, 9.0), (7.0, -7.4)])
    return m


def arbre(m, x, z, h, slot="bark"):
    """Fruitier nu, branches soulignées de neige."""
    g = m.rng
    top = V(x + .1, h * .42, z)
    m.tube([V(x, 0, z), V(x + .05, h * .2, z), top], [.16, .12, .10], slot, fin(7, 5), False)
    for k in range(fin(7, 4)):
        t = k * 2.4 + g.random()
        e = top + V(math.cos(t) * h * .30, h * (.26 + .22 * g.random()), math.sin(t) * h * .30)
        mid = (top + e) / 2 + UP * .12 * h * (g.random() - .2)
        m.tube([top, mid, e], [.07, .05, .02], slot, 5, False)
        for q in range(fin(4, 0)):
            b = mid + (e - mid) * (.15 + .25 * q)
            f = b + V(math.cos(t + (1 if q % 2 else -1)) * h * .13, h * .11, math.sin(t + (1 if q % 2 else -1)) * h * .13)
            m.tube([b, f], [.03, .008], slot, 4, False)
            m.beam(b + UP * .045, f + UP * .03, .05, .05, "snow")
        m.beam(top + UP * .08, mid + UP * .075, .10, .05, "snow")
        m.beam(mid + UP * .075, e + UP * .04, .08, .05, "snow")


def verger():
    m = neuf(64)
    socle(m, "snow")
    allee(m, -1.1, 1.1, -4.5, H)
    for a, b in ((V(-H + .4, 0, H - .5), V(-1.9, 0, H - .5)), (V(1.9, 0, H - .5), V(H - .4, 0, H - .5)), (V(-H + .4, 0, H - .5), V(-H + .4, 0, -H + .5)), (V(H - .4, 0, H - .5), V(H - .4, 0, -H + .5)),
                 (V(-H + .4, 0, -H + .5), V(H - .4, 0, -H + .5))):
        muret(m, a, b)
    for s in (-1, 1):                                        # portail de bois
        m.box(V(s * 1.7 - .14, 0, H - .65), V(s * 1.7 + .14, 2.9, H - .35), "beam", fin(.02, 0))
    m.beam(V(-2.3, 2.95, H - .5), V(2.3, 2.95, H - .5), .26, .24, "beam")
    snow_cap(m, V(0, 3.07, H - .5), 2.3, .16, .16)
    bougie(m, 2.9, H - 1.5, 2.2)
    for x in (-7.0, -3.7, 3.7, 7.0):
        for z in (6.4, 2.6, -1.2):
            if (x, z) != (7.0, -1.2):
                arbre(m, x + .5 * (m.rng.random() - .5), z + .5 * (m.rng.random() - .5), 3.9 + .7 * m.rng.random())
    for i, c in enumerate(("coat", "letters", "fabric_a", "fabric_b", "trousers")):      # ruches
        x = -7.6 + 2.0 * i
        for s in (-.3, .3):
            m.box(V(x + s - .05, 0, -7.4), V(x + s + .05, .5, -6.8), "beam")
        m.box(V(x - .46, .45, -7.55), V(x + .46, 1.25, -6.65), c, fin(.02, 0))
        m.box(V(x - .25, .52, -6.66), V(x + .25, .58, -6.55), "beam")
        m.box(V(x - .54, 1.25, -7.62), V(x + .54, 1.33, -6.58), "metal")
        snow_cap(m, V(x, 1.33, -7.1), .54, .52, .26)
    m.push((6.2, 0, -5.6))                                   # cabane du jardinier
    m.box(V(-1.8, 0, -1.6), V(1.8, 2.3, 1.6), "siding", fin(.03, 0))
    m.box(V(-1.2, .1, 1.6), V(-.2, 2.0, 1.66), "door")
    m.box(V(.3, 1.0, 1.6), V(1.3, 1.8, 1.66), "glass")
    for s in (-1, 1):
        q = [V(s * 2.3, 2.0, 2.1), V(s * 2.3, 2.0, -2.1), V(0, 3.7, -2.1), V(0, 3.7, 2.1)]
        m.quad(*(q if s > 0 else q[::-1]), "roof")
        m.quad(*[p + UP * .24 for p in (q if s > 0 else q[::-1])], "snow")
        m.beam(V(s * 2.3, 2.05, 2.1), V(0, 3.75, 2.1), .10, .34, "beam")
    for z, s in ((1.6, 1), (-1.6, -1)):
        t = [V(-1.8, 2.3, z), V(1.8, 2.3, z), V(0, 3.6, z)]
        m.tri(*(t if s > 0 else [t[1], t[0], t[2]]), "siding")
    m.pop()
    buches(m, 2.6, -7.0, 0, 2.4)
    mobilier(m, [(-2.0, -3.4, 90)], [])
    m.merge(traineau(), (7.4, .1, -1.0), -70)
    return m


def jeux():
    m = neuf(65)
    socle(m, "snow")
    allee(m, -1.3, 1.3, 1.0, H)
    # Tour-chalet et toboggan.
    m.push((-4.4, .1, -4.2))
    for x in (-1.3, 1.3):
        for z in (-1.3, 1.3):
            m.box(V(x - .11, 0, z - .11), V(x + .11, 4.0, z + .11), "beam", fin(.02, 0))
    m.box(V(-1.5, 1.85, -1.5), V(1.5, 2.0, 1.5), "rail")
    for a, b in ((V(-1.3, 0, -1.3), V(1.3, 0, -1.3)), (V(-1.3, 0, -1.3), V(-1.3, 0, 1.3))):
        for y in (2.35, 2.75):
            m.beam(a + UP * y, b + UP * y, .08, .22, "fabric_a" if y > 2.5 else "letters")
    for s in (-1, 1):
        q = [V(-1.9, 3.8, s * 1.9), V(1.9, 3.8, s * 1.9), V(1.9, 5.2, 0), V(-1.9, 5.2, 0)]
        m.quad(*(q if s > 0 else q[::-1]), "trousers")
        m.quad(*[p - UP * .06 for p in (q[::-1] if s > 0 else q)], "siding")
        m.quad(*[p + UP * .22 for p in (q if s > 0 else q[::-1])], "snow")
    n = 8
    sl = lambda i: V(1.4 + 4.4 * i / n, 2.0 * (1 - i / n) ** 1.25 + .28 * (i / n), 0)
    for i in range(n):
        a, b = sl(i), sl(i + 1)
        m.quad(a + V(0, 0, .45), b + V(0, 0, .45), b - V(0, 0, .45), a - V(0, 0, .45), "chrome")
        for s in (-.48, .48):
            m.beam(a + V(0, .16, s), b + V(0, .16, s), .07, .34, "fabric_a")
    for i in range(6):
        m.beam(V(-.5, .3 + .3 * i, 1.55 + .6 * (1 - i / 5.5)), V(.5, .3 + .3 * i, 1.55 + .6 * (1 - i / 5.5)), .07, .07, "rail")
    for s in (-.5, .5):
        m.beam(V(s, 0, 2.2), V(s, 2.0, 1.5), .08, .10, "beam")
    m.pop()
    # Balançoires.
    m.push((5.2, .1, -5.6))
    for x in (-2.6, 2.6):
        for s in (-1, 1):
            m.beam(V(x, 0, s * 1.3), V(x, 3.0, 0), .13, .13, "beam")
    m.beam(V(-2.9, 3.0, 0), V(2.9, 3.0, 0), .16, .16, "beam")
    m.beam(V(-2.9, 3.11, 0), V(2.9, 3.11, 0), .16, .07, "snow")
    for x, t in ((-1.3, .25), (1.3, -.12)):
        o = V(0, .55 + .1 * abs(t), 2.45 * t)
        m.box(V(x - .32, o[1], o[2] - .14), V(x + .32, o[1] + .05, o[2] + .14), "fabric_a")
        for s in (-.28, .28):
            m.beam(V(x + s, 3.0, 0), V(x + s, o[1], o[2]), .025, .025, "metal")
    m.pop()
    # Butte à luges et deux luges.
    tour(m, 5.9, 4.6, [(.05, 3.7), (.16, 3.5), (.45, 2.9), (.95, 2.1), (1.38, 1.3), (1.56, .6), (1.62, .02)], "snow", fin(18, 9))
    for x, z, a, c in ((3.0, 7.4, 20, "fabric_a"), (2.3, 4.6, -50, "coat")):
        m.push((x, .18, z), a)
        for s in (-.22, .22):
            m.beam(V(s, .05, -.55), V(s, .05, .5), .04, .06, "beam")
            m.beam(V(s, .05, .5), V(s, .28, .72), .04, .06, "beam")
        m.box(V(-.28, .2, -.55), V(.28, .26, .5), c)
        m.pop()
    bonhomme(m, -6.4, 4.4)
    for a, b in ((V(-H + .3, .1, H - .4), V(-2.0, .1, H - .4)), (V(2.0, .1, H - .4), V(H - .3, .1, H - .4)), (V(-H + .3, .1, -H + .3), V(H - .3, .1, -H + .3)), (V(-H + .3, .1, H - .4), V(-H + .3, .1, -H + .3)),
                 (V(H - .3, .1, H - .4), V(H - .3, .1, -H + .3))):
        k = max(2, int(np.linalg.norm(b - a) / 2.0))
        for i in range(k + 1):
            c = a + (b - a) * i / k
            m.box(c - V(.07, .2, .07), c + V(.07, .95, .07), "rail")
        for y in (.42, .8):
            m.beam(a + UP * y, b + UP * y, .06, .12, "rail")
    mobilier(m, [(-3.0, 3.0, 100), (-2.6, 6.8, 90)], [(-2.0, 1.2), (8.8, -8.8)])
    return m


def salon():
    m = neuf(66)
    socle(m, "snow")
    allee(m, -1.6, 1.6, 6.0, H)
    m.box(V(-8.6, 0, -8.2), V(8.6, .34, 6.2), "rail", fin(.03, 0), ((1, 1),))
    m.grid(V(-8.6, .34, 6.2), V(8.6, .34, 6.2), V(8.6, .34, -8.2), V(-8.6, .34, -8.2), "rail", fin(1.7, 5))
    m.push((0, .34, 0))
    # Foyer central et banquette ronde.
    pans(m, 0, -1.0, 1.15, 0, 1.05, .46, "stone", 12)
    pans(m, 0, -1.0, 1.22, .44, 1.22, .56, "ground", 12)
    disque_sol(m, 0, -1.0, .50, 1.0, "lamp", 12)
    for k in range(6):
        c = rad(k * 1.047, .42, 0, 0, -1.0)
        tour(m, c[0], c[2], [(.50, .17), (.80, .14), (1.25 + .3 * m.rng.random(), 0)], "lamp", 5)
        m.beam(rad(k * 1.047, .7, .55, 0, -1.0), rad(k * 1.047 + 2.7, .2, .85, 0, -1.0), .13, .13, "bark")
    n = fin(24, 12)
    for i in range(n):
        if i in (int(n * .72), int(n * .72) + 1, int(n * .72) + 2):
            continue
        a, b = i * math.tau / n, (i + 1) * math.tau / n
        R = lambda t, r, y: rad(t, r, y, 0, -1.0)
        m.quad(R(a, 3.5, .52), R(b, 3.5, .52), R(b, 2.5, .52), R(a, 2.5, .52), "fabric_b" if i // 3 % 2 else "fabric_a")
        m.quad(R(b, 2.5, 0), R(a, 2.5, 0), R(a, 2.5, .52), R(b, 2.5, .52), "siding")
        m.quad(R(b, 3.35, .52), R(a, 3.35, .52), R(a, 3.5, 1.12), R(b, 3.5, 1.12), "siding")
        m.quad(R(a, 3.5, 0), R(b, 3.5, 0), R(b, 3.55, 1.12), R(a, 3.55, 1.12), "siding")
        m.quad(R(a, 3.6, 1.14), R(b, 3.6, 1.14), R(b, 3.3, 1.14), R(a, 3.3, 1.14), "beam")
    for x, z in ((-6.3, 3.2), (6.3, 3.2), (-6.3, -5.6), (6.3, -5.6)):
        parasol(m, x, z, "fabric_a")
        for k in range(3):
            c = rad(k * 2.094 + .5, 1.35, 0, x, z)
            fauteuil(m, c[0], c[2], math.degrees(math.atan2(x - c[0], z - c[2])))
        tonneau(m, x + .55, z, .55, True)
    for k, (x, z) in enumerate(((-8.3, 5.9), (8.3, 5.9), (8.3, -7.9), (-8.3, -7.9))):
        bougie(m, x, z, 3.5)
        x2, z2 = ((8.3, 5.9), (8.3, -7.9), (-8.3, -7.9), (-8.3, 5.9))[k]
        garland(m, V(x, 3.4, z), V(x2, 3.4, z2), .7)
    # Buvette au fond.
    m.box(V(-2.6, 0, -7.9), V(2.6, 1.05, -7.1), "siding", fin(.02, 0))
    m.box(V(-2.8, 1.05, -8.0), V(2.8, 1.14, -6.9), "beam")
    for x in (-2.6, 2.6):
        m.box(V(x - .08, 0, -7.95), V(x + .08, 2.7, -7.8), "beam")
    m.box(V(-3.0, 2.65, -8.2), V(3.0, 2.78, -6.5), "beam")
    snow_cap(m, V(0, 2.78, -7.35), 3.0, .85, .28)
    garland(m, V(-2.9, 2.6, -6.5), V(2.9, 2.6, -6.5), .2)
    m.pop()
    for x in (-5.2, 5.2):
        haie(m, x, 7.6, 5.2, True)
    return m


def auguste():
    """Square d'Auguste : le fondateur en bronze, skis sur l'épaule, tourné vers la montagne."""
    m = neuf(67)
    socle(m, "pave")
    disque_sol(m, 0, -.6, .06, 5.0, "ground", 28)
    disque_sol(m, 0, -.6, .065, 4.3, "pave", 28)
    pans(m, 0, -.6, 2.3, .05, 2.3, .30, "ground", 8)
    pans(m, 0, -.6, 1.8, .30, 1.8, .55, "ground", 8)
    m.box(V(-.95, .55, -1.55), V(.95, 2.35, .35), "stone", fin(.05, 0))
    m.box(V(-1.1, 2.35, -1.7), V(1.1, 2.55, .5), "ground", fin(.04, 0))
    m.box(V(-.55, 1.15, .35), V(.55, 1.75, .40), "chrome")
    s = D.passant(3, 1.80, skis=True)
    o = Mesh(1)
    for i in range(len(s.p)):
        o.p.append([q * 1.75 for q in s.p[i]])
        o.n.append(s.n[i])
        o.uv.append(s.uv[i])
        o.s.append(30)                                       # tout en bronze (« chrome », teinté par le lieu)
        o.x.append(s.x[i])
    m.merge(o, (0, 2.55, -.6))
    for k in range(4):
        t = k * math.pi / 2 + math.pi / 4
        c = rad(t, 7.2, 0, 0, -.6)
        m.push((c[0], 0, c[2]), math.degrees(t) + 90)
        m.box(V(-2.1, 0, -.75), V(2.1, .55, .75), "ground", fin(.04, 0))
        haie(m, 0, 0, 3.6, True)
        m.pop()
    for x in (-6.2, 6.2):
        oriflamme(m, x, 8.6, "fabric_a", 4.8)
    mobilier(m, [(-4.9, -.6, 90), (4.9, -.6, -90), (0, -5.9, 0)], [(-3.3, 5.6), (3.3, 5.6), (-3.3, -6.6), (3.3, -6.6)])
    return m


ESPACES = {"marche": marche, "glace": glace, "lavoir": lavoir, "verger": verger, "jeux": jeux, "salon": salon, "auguste": auguste}


def boules():
    return sapin_lumiere(4.6)


DECOR = {"traineau": traineau, "brasero": brasero_rue, "tonneaux": tonneaux, "fontaine": fontaine, "bucher": bucher, "boules": boules}
