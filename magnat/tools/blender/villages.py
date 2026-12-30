"""Architecture propre à chaque territoire (façade vers +z, origine au sol). Cinq familles inventées pour le jeu :
  sol (Soléane)   : larges toits doux débordants, balcons filants fleuris à chaque étage, bois miel ;
  val (Valmire)   : villas du lac, crépis pastel, toits brisés d'ardoise, ferronneries et corniches ;
  forge (Forgeval): brique, acier, grandes verrières d'atelier, toits en dents de scie ;
  bois (Aulneval) : cabanes de rondins sombres, toits de bardeaux très pentus qui descendent presque au sol ;
  cime (Hautecime): pierre sombre et bois brûlé, grandes baies, toits plans inclinés à longs débords, garde-corps de verre."""
import math

import numpy as np

import batiments as B
from batiments import Wall, chimney, frames, gable_fill, planter, quoins, roof
from kit import UP, V, Mesh, unit

hole = lambda c: (c[0] - c[2] / 2, c[1], c[0] + c[2] / 2, c[1] + c[3])


def new(seed):
    m = Mesh(seed)
    m.coarse = not B.FINE
    return m


def win(w, u, v, a, h, panes=2, bars=1, shutters=False, box=False, trim="beam", depth=.2):
    """Fenêtre sobre : tableau, cadre, petits bois, appui ; volets et jardinière en option."""
    if not B.FINE:
        w.window(u, v, a, h, shutters=shutters, panes=panes, box=box)
        return
    x0, x1, t = u - a / 2, u + a / 2, .06
    w.glass(x0, v, x1, v + h, -depth + .02)
    d0, d1, k = -depth + .02, -depth + .09, ((2, -1),)
    for q in ((x0, v, x0 + t, v + h), (x1 - t, v, x1, v + h), (x0 + t, v, x1 - t, v + t), (x0 + t, v + h - t, x1 - t, v + h)):
        w.box(q[0], q[1], d0, q[2], q[3], d1, "frame", skip=k)
    for i in range(1, panes):
        c = x0 + a * i / panes
        w.box(c - .03, v + t, d0, c + .03, v + h - t, d1, "frame", skip=k + ((1, 1), (1, -1)))
    for i in range(1, bars + 1):
        c = v + h * i / (bars + 1)
        w.box(x0 + t, c - .02, d0, x1 - t, c + .02, d1 - .02, "frame", skip=k + ((0, 1), (0, -1)))
    if trim:
        w.box(x0 - .10, v - .10, -depth, x1 + .10, v, .11, trim, skip=k)
        w.box(x0 - .10, v + h, -.02, x1 + .10, v + h + .15, .06, trim, skip=k)
    if box:
        flowers(w, x0, x1, v)
    if shutters:
        sw = a / 2 * .96
        for q in (x0 - .05 - sw, x1 + .05):
            w.box(q, v - .02, .01, q + sw, v + h + .02, .055, "shutter", skip=k)
            for y in (.18, .82):
                w.box(q + .03, v + h * y - .04, .055, q + sw - .03, v + h * y + .04, .08, "shutter", skip=k)


def flowers(w, a, b, v, d=.10):
    """Jardinière : bac et rangée de fleurs ; l'hiver, la neige la coiffe."""
    w.box(a, v - .04, d, b, v + .16, d + .22, "rail", skip=((2, -1),))
    n = max(2, int((b - a) / .45)) if B.FINE else 1
    for i in range(n):
        p, q = a + (b - a) * i / n, a + (b - a) * (i + 1) / n
        for s_, o, z in (("foliage", .0, .15), ("fabric_a", .05, .24)):
            e = (.16 + .08 * w.m.rng.random()) if s_ == "foliage" else .12
            w.m.quad(w.pt(p, v + .13 + o, d + z), w.pt(q, v + .13 + o, d + z), w.pt(q, v + .16 + o + e, d + z - .1), w.pt(p, v + .16 + o + e, d + z - .1), s_, [(0, 0)] * 4)
    w.snow_strip(a, b, v + .30, d, d + .22, .07)


def balcony(w, u0, u1, v, deep, kind, bed=False, slab="beam"):
    """Balcon filant : garde-corps en planches ajourées (bois), barreaux fins (fer) ou panneaux de verre."""
    m = w.m
    w.box(u0, v - .16, 0, u1, v - .02, deep, slab)
    if B.FINE and slab == "beam":
        n = max(1, int((u1 - u0) / 2.4))
        for i in range(n + 1):
            u = u0 + .15 + (u1 - u0 - .3) * i / n
            m.beam(w.pt(u, v - .75, .03), w.pt(u, v - .22, deep * .6), .10, .12, "beam")
    sides = [(w.pt(u0, v, deep - .05), w.pt(u1, v, deep - .05), w.n), (w.pt(u0 + .04, v, 0), w.pt(u0 + .04, v, deep - .05), -w.r), (w.pt(u1 - .04, v, 0), w.pt(u1 - .04, v, deep - .05), w.r)]
    for a, b, n_ in sides:
        L = float(np.linalg.norm(b - a))
        t = unit(b - a)
        two = lambda p, q, y0, y1, s_, uv=None, x=0.: (m.quad(p + UP * y0, q + UP * y0, q + UP * y1, p + UP * y1, s_, uv, None, x),
                                                      m.quad(q + UP * y0, p + UP * y0, p + UP * y1, q + UP * y1, s_, uv, None, x))
        if kind == "verre":
            m.beam(a + UP * 1.0, b + UP * 1.0, .05, .05, "chrome")
            k = max(1, int(L / 1.5))
            for i in range(k + 1):
                p = a + t * (L * i / k)
                m.beam(p, p + UP * 1.0, .05, .04, "metal")
            two(a, b, .08, .95, "ice")
        elif kind == "fer":
            m.beam(a + UP * .98, b + UP * .98, .06, .05, "metal")
            m.beam(a + UP * .10, b + UP * .10, .04, .04, "metal")
            k = max(1, int(L / (.24 if B.FINE else 1.2)))
            for i in range(k + 1):
                p = a + t * (L * i / k)
                two(p - t * .016, p + t * .016, .1, .98, "metal")
            if B.FINE:
                for i in range(k):                              # losange forgé une travée sur deux
                    if i % 2 == 0:
                        c = a + t * (L * (i + .5) / k) + UP * .56
                        for sg in (1, -1):
                            q = [c - UP * .13, c + t * .07 * sg, c + UP * .13, c - t * .07 * sg]
                            m.quad(*q, "metal")
        else:
            m.beam(a + UP * .98, b + UP * .98, .12, .07, "rail")
            if not B.FINE:
                two(a, b, 0, .92, "rail", [(0, 0), (L, 0), (L, .92), (0, .92)], 1.)
            else:
                for y in (.16, .36, .56, .76):
                    m.beam(a + UP * y, b + UP * y, .13, .035, "rail")
                k = max(1, int(L / 1.7))
                for i in range(k + 1):
                    p = a + t * (L * i / k)
                    m.beam(p, p + UP * .95, .08, .08, "beam")
    if bed:
        w2 = Wall(m, w.pt(0, 0, deep - .08), w.n)
        n = max(1, round((u1 - u0) / 2.6))
        for i in range(n):
            a, b = u0 + (u1 - u0) * (i + .12) / n, u0 + (u1 - u0) * (i + .88) / n
            flowers(w2, a, b, v + .72)
    else:
        w.snow_strip(u0, u1, v + 1.02, deep - .14, deep + .04, .08)


def slab(m, a, b, c, d, thick=.28, snow=.42, under="beam", cover="roof", edge="metal"):
    """Pan de toit plan a, b (égout) → c, d (haut), vu du dessus en sens direct ; dalle, rives et plaque de neige bombée."""
    a, b, c, d = (np.asarray(q, float) for q in (a, b, c, d))
    n = unit(np.cross(b - a, d - a))
    if n[1] < 0:
        a, b, c, d = b, a, d, c
        n = -n
    lo = [q - n * thick for q in (a, b, c, d)]
    f = lambda s, t: (a * (1 - s) + b * s) * (1 - t) + (d * (1 - s) + c * s) * t
    g = 5 if B.FINE else 1
    for i in range(g):
        for j in range(g):
            m.quad(f(i / g, j / g), f((i + 1) / g, j / g), f((i + 1) / g, (j + 1) / g), f(i / g, (j + 1) / g), cover)
    m.quad(lo[1], lo[0], lo[3], lo[2], under)
    q = [a, b, c, d]
    for i in range(4):
        j = (i + 1) % 4
        m.quad(lo[i], lo[j], q[j], q[i], edge)
    if snow <= 0:
        return
    Lu, Lv = max(np.linalg.norm(b - a), .1), max(np.linalg.norm(d - a), .1)
    knots = lambda L: np.array([0, min(.12 / L, .1), min(.4 / L, .25), .5, 1 - min(.4 / L, .25), 1 - min(.12 / L, .1), 1]) if not B.FINE else np.unique(
        np.concatenate([[0, min(.05 / L, .05), min(.16 / L, .1), min(.4 / L, .2)], np.linspace(.25, .75, max(3, int(L / 2.2))), [1 - min(.4 / L, .2), 1 - min(.16 / L, .1), 1 - min(.05 / L, .05), 1]]))
    su, sv = knots(Lu), knots(Lv)
    ph = m.rng.random(3) * 6.3

    def h(i, j):
        e = min(su[i] * Lu, (1 - su[i]) * Lu, sv[j] * Lv, (1 - sv[j]) * Lv)
        wob = .88 + .10 * math.sin(su[i] * Lu * .9 + ph[0]) + .07 * math.sin(sv[j] * Lv * 1.3 + ph[1])
        return snow * wob * math.sqrt(max(0., 1 - (1 - min(e / .4, 1)) ** 2))

    m.surface(lambda i, j: f(su[i], sv[j]) + n * (.02 + h(i, j)), len(su) - 1, len(sv) - 1, "snow", uv=lambda i, j: (su[i] * Lu, sv[j] * Lv), x=lambda i, j: h(i, j), flip=False)


def band(ws, y, h, slot, out=.08, over=.1):
    """Bandeau qui fait le tour du bâtiment."""
    for w, L in ws:
        w.box(-over, y, -.08, L + over, y + h, out, slot, skip=((2, -1),))


def sides(ws, y, H, slot, n_of, a=1.1, h=1.3, sill=.85, **k):
    """Façades latérales et arrière percées régulièrement."""
    for w, L in ws:
        n = max(1, round(L / n_of))
        qs = [(L * (i + .5) / n, y + sill, a, h) for i in range(n)]
        w.fill(0, y, L, y + H, slot, [hole(q) for q in qs])
        for q in qs:
            win(w, *q, **k)


def shopfront(m, f, W, H0, slot, entry=1.5, awn=False, metal=False):
    """Rez-de-chaussée commerçant : vitrines régulières et porte au centre."""
    nb = max(2, round((W - 1.6) / 4.2))
    bay = (W - entry - 1.) / nb
    shops, u = [], .35
    for i in range(nb):
        if i == nb // 2:
            eu = u + .15 + entry / 2
            u += entry + .3
        shops.append((u + bay / 2, .45, min(bay - .8, 3.3), 2.3))
        u += bay
    f.fill(0, 0, W, H0, slot, [hole(q) for q in shops] + [(eu - entry / 2, 0, eu + entry / 2, 2.5)], .3)
    fr = "metal" if metal else "beam"
    for u, v, w, h in shops:
        d = -.26 if B.FINE else .05
        f.glass(u - w / 2, v, u + w / 2, v + h, d, "shopglass")
        for k in range(4):
            c = u - w / 2 + w * k / 3
            f.box(c - .045, v, d, c + .045, v + h, d + .12, fr, skip=((2, -1),))
        f.box(u - w / 2, v + h * .76, d, u + w / 2, v + h * .76 + .06, d + .1, fr, skip=((2, -1),))
        f.box(u - w / 2 - .1, v - .12, -.3, u + w / 2 + .1, v, .1, "ground", skip=((2, -1),))
        f.box(u - w / 2 - .12, v + h, -.02, u + w / 2 + .12, v + h + .3, .12, "board", skip=((2, -1),))
        if awn:
            B.awning(f, u, v + h + .02, w + .3, 1.15)
    f.door(eu, 0, entry, 2.5, .3)
    f.box(eu - entry / 2 - .4, -.02, 0, eu + entry / 2 + .4, .14, .9, "ground")
    for s_ in (-1, 1):
        f.lantern(eu + s_ * (entry / 2 + .32), 2.2)
    return eu, shops


# ------------------------------------------------------------------------------------------------ Soléane
def sol_chalet(seed=101, W=10.6, D=11.0):
    m = new(seed)
    x0, x1, z0, z1 = -W / 2, W / 2, -D / 2, D / 2
    f, r, b, l = frames(m, x0, x1, z0, z1)
    H0, H = 2.8, 2.7
    eave = H0 + H + .25
    qs = [(1.7, .9, 1.4, 1.2), (W - 1.7, .9, 1.4, 1.2)]
    f.fill(0, 0, W, H0, "plaster", [hole(q) for q in qs] + [(W / 2 - .65, 0, W / 2 + .65, 2.2)])
    for q in qs:
        win(f, *q, shutters=True, box=True)
    f.door(W / 2, 0, 1.3, 2.2)
    f.lantern(W / 2 + 1., 1.9)
    f.box(W / 2 - 1., -.02, 0, W / 2 + 1., .14, 1.1, "ground")
    sides(((r, D), (l, D), (b, W)), 0, H0, "plaster", 3.6, .95, .95, 1.)
    band(((f, W), (r, D), (b, W), (l, D)), H0 - .04, .24, "beam")
    y = H0 + .2
    qs = [(W * (i + .5) / 4, y + .05, 1.35, 2.05) for i in range(4)]
    f.fill(0, y, W, eave, "siding", [hole(q) for q in qs])
    for q in qs:
        win(f, *q, bars=0, trim=None)
    balcony(f, -.9, W + .9, y, 1.35, "bois", bed=True)
    sides(((r, D), (l, D), (b, W)), y, eave - y, "siding", 3.6, 1.05, 1.15, .8, shutters=True)
    pitch = 19
    gh = W / 2 * math.tan(math.radians(pitch))
    for w in (f, b):
        gable_fill(w, W, eave, gh, "siding")
        w.box(-.05, eave - .1, -.05, W + .05, eave + .1, .09, "beam", skip=((2, -1),))
    f2 = Wall(m, f.pt(0, 0, .22), f.n)                       # bandeau vitré du pignon, au soleil
    f.box(W / 2 - 2., eave + .12, 0, W / 2 + 2., eave + 1.12, .06, "beam", skip=((2, -1),))
    win(f2, W / 2, eave + .2, 3.8, .84, panes=5, bars=0, trim=None)
    for u in (-.7, W + .7):
        f.box(u - .09, y, 1.1, u + .09, eave + .1, 1.28, "beam")
    rg = roof(m, W, D, eave, pitch, side=1.9, front=2.1, back=.9, thick=.46, purlins=5, ornate=False)
    chimney(m, 2.1, -1.8, eave + .4, rg + .8)
    for s_ in (-1, 1):
        planter(f, W / 2 + s_ * 1.35, .5)
    return m


def sol_grand(seed, floors, W, D):
    """Résidence plein sud : un balcon fleuri sur toute la largeur à chaque étage, grand toit à pignon sur rue."""
    m = new(seed)
    x0, x1, z0, z1 = -W / 2, W / 2, -D / 2, D / 2
    f, r, b, l = frames(m, x0, x1, z0, z1)
    H0, H = 3.3, 2.8
    eave = H0 + H * (floors - 1) + (.1 if floors > 1 else .5)
    all4 = ((f, W), (r, D), (b, W), (l, D))
    shopfront(m, f, W, H0, "plaster", awn=True)
    sides(((r, D), (l, D), (b, W)), 0, H0, "plaster", 3.6, 1., 1.2, 1.1)
    band(all4, H0 - .04, .22, "beam")
    n = max(3, round(W / 2.9))
    for k in range(floors - 1):
        y, top = H0 + .16 + H * k, eave if k == floors - 2 else H0 + .16 + H * (k + 1)
        s_ = "plaster" if k == 0 and floors > 3 else "siding"
        qs = [(W * (i + .5) / n, y + .05, 1.5, 2.1) for i in range(n)]
        f.fill(0, y, W, top, s_, [hole(q) for q in qs])
        for q in qs:
            win(f, *q, bars=0, trim=None)
        balcony(f, -.7, W + .7, y, 1.45, "bois", bed=True)
        for i in range(1, n):                              # claustras entre appartements
            if i % 2 == 0:
                f.box(W * i / n - .05, y, .05, W * i / n + .05, y + 1.9, 1.3, "rail")
        sides(((r, D), (l, D), (b, W)), y, top - y, s_, 3.6, 1.1, 1.3, .8, shutters=True)
    pitch = 17 if floors > 1 else 20
    gh = W / 2 * math.tan(math.radians(pitch))
    for w in (f, b):
        gable_fill(w, W, eave, gh, "siding")
        w.box(-.05, eave - .1, -.05, W + .05, eave + .1, .09, "beam", skip=((2, -1),))
        f2 = Wall(m, w.pt(0, 0, .22), w.n)
        hh = min(1.5, gh * .55)
        w.box(W / 2 - 2.6, eave + .2, 0, W / 2 + 2.6, eave + .36 + hh, .06, "beam", skip=((2, -1),))
        win(f2, W / 2, eave + .28, 5., hh, panes=6, bars=0, trim=None)
    rg = roof(m, W, D, eave, pitch, side=1.6, front=2.0, back=.9, thick=.46, purlins=7, ornate=False)
    for x in (-W * .24, W * .24):
        chimney(m, x, -D * .2, eave + .6, rg + .3, .9, .7)
    return m


# ------------------------------------------------------------------------------------------------ Valmire
def mansard(m, W, D, y, low=2.5, inset=1.15, up=1.5, over=.45, dormers=3, sidedorm=2):
    """Toit brisé : brisis d'ardoise presque vertical percé de lucarnes, terrasson enneigé en croupe."""
    x, z = W / 2 + over, D / 2 + over
    xi, zi = W / 2 - inset, D / 2 - inset
    y1 = y + low
    m.box(V(-x, y - .16, -z), V(x, y + .06, z), "ground")
    m.box(V(-x + .14, y - .34, -z + .14), V(x - .14, y - .16, z - .14), "ground")
    lo = [V(-x + .1, y + .06, z - .1), V(x - .1, y + .06, z - .1), V(x - .1, y + .06, -z + .1), V(-x + .1, y + .06, -z + .1)]
    hi = [V(-xi, y1, zi), V(xi, y1, zi), V(xi, y1, -zi), V(-xi, y1, -zi)]
    for i in range(4):
        j = (i + 1) % 4
        m.grid(lo[i], lo[j], hi[j], hi[i], "roof", 2.2 if B.FINE else 6)
        m.beam(lo[i], hi[i], .12, .12, "chrome")
    e = .22
    m.box(V(-xi - e, y1 - .06, -zi - e), V(xi + e, y1 + .10, zi + e), "ground")
    # Croupe douce : quatre pans vers un faîtage court, chacun coiffé de neige.
    rx = max(xi - zi, .3) if xi > zi else .3
    rz = max(zi - xi, .3) if zi > xi else .3
    c = [V(-xi - e, y1 + .1, zi + e), V(xi + e, y1 + .1, zi + e), V(xi + e, y1 + .1, -zi - e), V(-xi - e, y1 + .1, -zi - e)]
    t = [V(-rx, y1 + up, rz), V(rx, y1 + up, rz), V(rx, y1 + up, -rz), V(-rx, y1 + up, -rz)]
    for i in range(4):
        j = (i + 1) % 4
        slab(m, c[i], c[j], t[j], t[i], .06, .34, "roof", "roof", "ground")
    m.quad(t[0] + UP * .2, t[1] + UP * .2, t[2] + UP * .2, t[3] + UP * .2, "snow", None, None, .2)
    f, r, b, l = frames(m, -W / 2, W / 2, -D / 2, D / 2)
    for w, L, n in ((f, W, dormers), (b, W, dormers), (r, D, sidedorm), (l, D, sidedorm)):
        for i in range(n):
            u = L * (i + .5) / n
            m.push(w.pt(u, 0, 0) if False else (0, 0, 0))
            g = Wall(m, w.pt(0, 0, .08), w.n)
            g.box(u - .78, y + .12, -1.1, u + .78, y + 1.95, 0, "ground", skip=((2, -1),))
            g3 = Wall(m, w.pt(0, 0, .30), w.n)
            win(g3, u, y + .38, 1.05, 1.42, bars=1, trim=None)
            g.box(u - .95, y + 1.95, -1.3, u + .95, y + 2.12, .16, "ground")
            g.box(u - .90, y + 2.12, -1.3, u + .90, y + 2.36, .10, "snow")
            m.pop()
    return y1 + up


def val_corps(m, W, D, floors, H0, H, shops):
    x0, x1, z0, z1 = -W / 2, W / 2, -D / 2, D / 2
    f, r, b, l = frames(m, x0, x1, z0, z1)
    all4 = ((f, W), (r, D), (b, W), (l, D))
    if shops:
        eu, _ = shopfront(m, f, W, H0, "stone", 1.7, awn=True)
    else:
        eu = W / 2
        n = 2
        qs = [(W * .18, .8, 1.3, 1.75), (W * .82, .8, 1.3, 1.75)]
        f.fill(0, 0, W, H0, "stone", [hole(q) for q in qs] + [(eu - .8, 0, eu + .8, 2.5)])
        for q in qs:
            win(f, *q, shutters=True, trim="ground")
        f.door(eu, 0, 1.6, 2.5)
        f.box(eu - 1.4, -.02, 0, eu + 1.4, .16, 1.5, "ground")
        f.box(eu - 1.2, .14, 0, eu + 1.2, .30, 1.0, "ground")
        for s_ in (-1, 1):
            f.lantern(eu + s_ * 1.15, 2.1)
    sides(((r, D), (l, D), (b, W)), 0, H0, "stone", 3.4, 1.1, 1.5, 1., trim="ground")
    band(all4, H0 - .06, .26, "ground", .14)
    n = max(3, round(W / 3.0))
    n += 1 - n % 2
    for k in range(floors - 1):
        y = H0 + .2 + H * k
        top = y + H
        mid = [i for i in range(n) if abs(i - n // 2) <= (1 if W > 13 else 0)] if k % 2 == 0 else [n // 2]
        qs = [(W * (i + .5) / n, y + (.06 if i in mid else .75), 1.2, 2.2 if i in mid else 1.5) for i in range(n)]
        f.fill(0, y, W, top, "plaster", [hole(q) for q in qs])
        for i, q in enumerate(qs):
            win(f, *q, bars=1, shutters=i not in mid, trim="ground", box=i not in mid and k == 0)
            if B.FINE:                                    # fronton au-dessus de la fenêtre
                a, c = f.pt(q[0] - .72, q[1] + q[3] + .15, .10), f.pt(q[0] + .72, q[1] + q[3] + .15, .10)
                m.tri(a, c, f.pt(q[0], q[1] + q[3] + .42, .10), "ground")
        balcony(f, qs[mid[0]][0] - 1.1, qs[mid[-1]][0] + 1.1, y, 1.1, "fer", slab="ground")
        sides(((r, D), (l, D), (b, W)), y, H, "plaster", 3.4, 1.1, 1.45, .75, shutters=k == 0, trim="ground")
        band(all4, top - .10, .18, "ground", .10)
    y = H0 + .2 + H * (floors - 1)
    quoins(m, x0, x1, z0, z1, y - .1)
    return y, eu, f, r, l


def val_chalet(seed=111, W=10.4, D=10.4):
    """Villa du lac : perron, bow-window, petite tourelle carrée coiffée d'une flèche."""
    m = new(seed)
    y, eu, f, r, l = val_corps(m, W, D, 2, 3.1, 2.95, False)
    rg = mansard(m, W, D, y + .1, 2.2, 1.0, 1.25, .45, 3, 2)
    # Bow-window de droite.
    c, rr = f.pt(W * .82, 0, 0), 1.25
    p = [c + V(math.sin(a) * rr, 0, math.cos(a) * rr * .8) for a in np.linspace(-math.pi / 2, math.pi / 2, 5)]
    for i in range(4):
        w = Wall(m, p[i], np.cross(p[i + 1] - p[i], UP) * -1 if False else unit(np.cross(p[i + 1] - p[i], UP)))
        if np.dot(w.n, (p[i] + p[i + 1]) / 2 - c) < 0:
            w = Wall(m, p[i], -w.n)
        L = float(np.linalg.norm(p[i + 1] - p[i]))
        w.fill(0, 0, L, .75, "stone")
        w.fill(0, 2.75, L, 3.2, "ground")
        w.glass(.06, .75, L - .06, 2.75, .0)
        for u in (0, L):
            w.box(u - .05, .7, -.05, u + .05, 2.8, .05, "frame")
        m.tri(p[i] + UP * 3.2, p[i + 1] + UP * 3.2, c + UP * 3.75, "roof")
    chimney(m, -2.6, -2.4, y + 1.5, rg + .7, .8, .8)
    chimney(m, 2.6, -2.4, y + 1.5, rg + .7, .8, .8)
    for s_ in (-1, 1):
        planter(f, eu + s_ * 1.55, 1.2)
    return m


def val_grand(seed, floors, W, D, dome=False):
    m = new(seed)
    H0 = 3.6
    y, eu, f, r, l = val_corps(m, W, D, floors, H0, 2.9, True)
    if floors == 1:
        rg = mansard(m, W, D, y + .1, 1.9, 1.0, 1.4, .4, max(3, round(W / 4)), 2)
    else:
        rg = mansard(m, W, D, y + .1, 2.4, 1.1, 1.5, .45, max(3, round(W / 3.4)), 3)
    if dome:                                              # rotonde d'angle, dôme d'ardoise et lanterne
        x, z, R, n = W / 2 - .2, D / 2 - .2, 2.3, 10
        P = lambda k, yy, q=R: V(x + math.sin(k * math.tau / n) * q, yy, z + math.cos(k * math.tau / n) * q)
        yt = y + 1.2
        for k in range(n):
            nn = unit(P(k + .5, 0) - V(x, 0, z))
            w = Wall(m, P(k, 0), nn)
            L = float(np.linalg.norm(P(k + 1, 0) - P(k, 0)))
            m.grid(P(k, 0), P(k + 1, 0), P(k + 1, H0), P(k, H0), "stone", 2.)
            m.grid(P(k, H0), P(k + 1, H0), P(k + 1, yt), P(k, yt), "plaster", 2.)
            for yy in (H0, yt - .1):
                m.beam(P(k, yy, R + .06), P(k + 1, yy, R + .06), .2, .22, "ground")
            if nn[0] > -.3 and nn[2] > -.3:
                for i in range(floors - 1):
                    w3 = Wall(m, w.pt(0, 0, .2), nn)
                    win(w3, L / 2, H0 + .9 + 2.9 * i, .9, 1.7, bars=1, trim=None)
            prof = [(R + .3, 0), (R + .15, .9), (R * .82, 1.9), (R * .5, 2.7), (.45, 3.1)]
            for i in range(4):
                a, c = prof[i], prof[i + 1]
                m.quad(P(k, yt + a[1], a[0]), P(k + 1, yt + a[1], a[0]), P(k + 1, yt + c[1], c[0]), P(k, yt + c[1], c[0]), "roof" if i < 2 else "snow", None, None, .12)
        m.tube([V(x, yt + 3.1, z), V(x, yt + 3.9, z)], [.42, .42], "ground", 8)
        m.tube([V(x, yt + 3.9, z), V(x, yt + 4.6, z), V(x, yt + 5.7, z)], [.55, .10, .02], "chrome", 8)
    for cx in (-.28, .28):
        chimney(m, cx * W, -D * .22, y + 1.6, rg + .7, 1.0, .7)
    return m


# ------------------------------------------------------------------------------------------------ Forgeval
def brick_arch(w, u, v, a, h, panes=4, bars=3):
    """Grande baie d'atelier : petits carreaux d'acier sous un linteau de pierre."""
    if not B.FINE:
        w.window(u, v, a, h, shutters=False, panes=min(panes, 3))
        return
    w.glass(u - a / 2, v, u + a / 2, v + h, -.2)
    k = ((2, -1),)
    for i in range(panes + 1):
        c = u - a / 2 + a * i / panes
        w.box(c - .035, v, -.2, c + .035, v + h, -.12, "metal", skip=k + ((1, 1), (1, -1)))
    for i in range(bars + 1):
        c = v + h * i / bars
        w.box(u - a / 2, c - .03, -.2, u + a / 2, c + .03, -.13, "metal", skip=k + ((0, 1), (0, -1)))
    w.box(u - a / 2 - .18, v + h, -.02, u + a / 2 + .18, v + h + .26, .07, "ground", skip=k)
    w.box(u - a / 2 - .12, v - .14, -.2, u + a / 2 + .12, v, .10, "ground", skip=k)


def forge_murs(m, W, D, floors, H0, H, shops):
    x0, x1, z0, z1 = -W / 2, W / 2, -D / 2, D / 2
    f, r, b, l = frames(m, x0, x1, z0, z1)
    all4 = ((f, W), (r, D), (b, W), (l, D))
    n = max(2, round(W / 3.7))
    if shops:
        shopfront(m, f, W, H0, "stone", 1.6, metal=True)
    else:
        qs = [(W * .24, .8, 2.2, 1.8)]
        f.fill(0, 0, W, H0, "stone", [hole(q) for q in qs] + [(W * .68 - .6, 0, W * .68 + .6, 2.3)])
        for q in qs:
            brick_arch(f, *q)
        f.door(W * .68, 0, 1.2, 2.3)
        f.box(W * .68 - 1.3, 2.55, 0, W * .68 + 1.3, 2.65, 1.2, "metal")
        f.lantern(W * .68 + 1., 2.0)
    for w, L in ((r, D), (l, D), (b, W)):
        k = max(1, round(L / 4))
        qs = [(L * (i + .5) / k, 1.0, 1.7, 1.5) for i in range(k)]
        w.fill(0, 0, L, H0, "stone", [hole(q) for q in qs])
        for q in qs:
            brick_arch(w, *q, panes=3, bars=2)
    band(all4, H0 - .1, .28, "metal", .10)
    for j in range(floors - 1):
        y = H0 + .18 + H * j
        qs = [(W * (i + .5) / n, y + .55, 2.3, 1.85) for i in range(n)]
        f.fill(0, y, W, y + H, "plaster", [hole(q) for q in qs])
        for q in qs:
            brick_arch(f, *q)
        for w, L in ((r, D), (l, D), (b, W)):
            k = max(1, round(L / 4))
            qs = [(L * (i + .5) / k, y + .6, 1.8, 1.7) for i in range(k)]
            w.fill(0, y, L, y + H, "plaster", [hole(q) for q in qs])
            for q in qs:
                brick_arch(w, *q, panes=3, bars=2)
        band(all4, y + H - .14, .2, "ground", .06)
    y = H0 + .18 + H * (floors - 1)
    for i in range(n + 1):                                # pilastres d'acier rivetés
        u = min(max(W * i / n, .14), W - .14)
        f.box(u - .13, 0, 0, u + .13, y, .14, "metal", skip=((2, -1),))
    return y, f, r, b, l


def dents(m, W, D, y, n, rise=2.1):
    """Toits d'atelier en dents de scie : verrière verticale côté gauche, versant enneigé côté droit."""
    s = W / n
    for i in range(n):
        a, c = -W / 2 + s * i, -W / 2 + s * (i + 1)
        w = Wall(m, (a + .06, 0, -D / 2), (-1, 0, 0))
        w.box(0, y, -.1, D, y + .3, .04, "metal")
        k = max(3, int(D / 1.3))
        for j in range(k):
            w.glass(D * j / k + .04, y + .3, D * (j + 1) / k - .04, y + rise - .1, .02)
            w.box(D * j / k - .04, y + .3, -.02, D * j / k + .04, y + rise, .08, "metal", skip=((2, -1),))
        w.box(0, y + rise - .12, -.1, D, y + rise + .06, .10, "metal")
        for z, nn in ((D / 2, 1), (-D / 2, -1)):
            p = [V(a + .06, y, z), V(c, y, z), V(a + .06, y + rise, z)]
            m.tri(*(p if nn > 0 else [p[0], p[2], p[1]]), "plaster")
            m.beam(V(a, y + rise + .05, z + nn * .06), V(c, y + .1, z + nn * .06), .22, .1, "metal", up=V(0, 0, 1))
        slab(m, V(c, y + .08, D / 2 + .25), V(c, y + .08, -D / 2 - .25), V(a - .1, y + rise + .1, -D / 2 - .25), V(a - .1, y + rise + .1, D / 2 + .25), .14, .34)


def cheminee_usine(m, x, z, h, r=.62):
    n = 10 if B.FINE else 6
    m.tube([V(x, 0, z), V(x, h * .3, z), V(x, h, z)], [r * 1.35, r * 1.15, r * .8], "plaster", n, False)
    for y in (.45, .72, .985):
        m.tube([V(x, h * y - .12, z), V(x, h * y + .12, z)], [r * (1.32 - .42 * y)] * 2, "metal", n)
    m.top = getattr(m, "top", []) + [(x, h + .2, z)]


def forge_maison(seed=121, W=9.4, D=10.6):
    """Maison d'ouvrier : brique, toit de zinc à deux pans, atelier vitré accolé."""
    m = new(seed)
    y, f, r, b, l = forge_murs(m, W, D, 2, 2.9, 2.7, False)
    pitch = 30
    gh = W / 2 * math.tan(math.radians(pitch))
    for w in (f, b):
        gable_fill(w, W, y, gh, "plaster")
    brick_arch(Wall(m, f.pt(0, 0, .22), f.n), W / 2, y + .35, 1.6, 1.1, 3, 2)
    h = V(0, y + gh + .12, 0)
    for s_ in (-1, 1):
        e = V(s_ * (W / 2 + .4), y - .12, 0)
        o = V(0, 0, D / 2 + .4)
        slab(m, e - o * s_, e + o * s_, h + o * s_, h - o * s_, .14, .36)
    chimney(m, W * .26, -2., y + .6, y + gh + 1.2, .8, .8)
    chimney(m, -W * .26, -2., y + .6, y + gh + 1.2, .8, .8)
    return m


def forge_grand(seed, floors, W, D, stack=True):
    m = new(seed)
    y, f, r, b, l = forge_murs(m, W, D, floors, 3.6, 2.85, True)
    dents(m, W, D, y, max(3, round(W / 4.6)))
    if floors > 1:                                        # escalier de secours et passerelle
        for j in range(floors - 1):
            yy = 3.6 + .18 + 2.85 * j
            r.box(D * .30, yy - .06, 0, D * .72, yy + .04, 1.15, "metal")
            m.beam(r.pt(D * .30, yy + 1., 1.1), r.pt(D * .72, yy + 1., 1.1), .05, .05, "metal")
            for u in (.30, .44, .58, .72):
                m.beam(r.pt(D * u, yy, 1.1), r.pt(D * u, yy + 1., 1.1), .04, .04, "metal")
            m.beam(r.pt(D * (.34 if j % 2 else .68), yy, .6), r.pt(D * (.68 if j % 2 else .34), yy - 2.8, .6), .7, .08, "metal")
    if stack:
        cheminee_usine(m, -W / 2 + 1.2, -D / 2 - 1.1, y + 6.5)
    return m


# ------------------------------------------------------------------------------------------------ Aulneval
def rondins(w, u0, v0, u1, v1, holes=(), step=.36):
    """Mur de rondins : demi-cylindres couchés, coupés autour des ouvertures."""
    w.fill(u0, v0, u1, v1, "siding", holes)
    if not B.FINE:
        return
    n = max(1, int((v1 - v0) / step))
    for i in range(n):
        c = v0 + (v1 - v0) * (i + .5) / n
        cuts = sorted((h[0] - .16, h[2] + .16) for h in holes if h[1] - .14 < c < h[3] + .18)
        a = u0 - .24
        for p, q in [*cuts, (u1 + .24, 0)]:
            if p - a > .2:
                e = (v1 - v0) / n / 2
                pr = [(-e, .0), (-e * .55, .13), (e * .55, .13), (e, .0)]
                for (y0, d0), (y1, d1) in zip(pr, pr[1:]):
                    w.m.quad(w.pt(a, c + y0, d0), w.pt(p, c + y0, d0), w.pt(p, c + y1, d1), w.pt(a, c + y1, d1), "siding")
            a = q


def bois_toit(m, W, D, y, pitch, side, front=1.5, back=.8):
    """Grand toit pentu de bardeaux, deux pans qui dépassent largement."""
    t = math.tan(math.radians(pitch))
    rg = y + W / 2 * t
    top = V(0, rg + .15, 0)
    for s_ in (-1, 1):
        e = V(s_ * (W / 2 + side), rg + .15 - (W / 2 + side) * t, 0)
        a, b = V(0, 0, D / 2 + front), V(0, 0, -D / 2 - back)
        slab(m, e + (b if s_ > 0 else a), e + (a if s_ > 0 else b), top + (a if s_ > 0 else b), top + (b if s_ > 0 else a), .26, .30, "beam", "roof", "beam")
        for z in (D / 2 + front - .1, D / 2 + .15):
            m.beam(top + V(0, -.3, z), e + V(0, -.3, z), .22, .24, "beam")
    # Rives croisées au faîte.
    z = D / 2 + front + .05
    for s_ in (-1, 1):
        m.beam(V(s_ * 1.4, rg + .1 - 1.4 * t, z), V(-s_ * .55, rg + .1 + .55 * t, z), .24, .10, "beam", up=V(0, 0, 1))
    return rg


def bois_cabane(seed=131, W=9.6, D=11.):
    m = new(seed)
    x0, x1, z0, z1 = -W / 2, W / 2, -D / 2, D / 2
    f, r, b, l = frames(m, x0, x1, z0, z1)
    H0 = 1.0
    for w, L in ((f, W), (r, D), (b, W), (l, D)):
        w.fill(-.1, 0, L + .1, H0, "stone")
        w.box(-.1, H0 - .05, -.1, L + .1, H0 + .1, .16, "beam", skip=((2, -1),))
    e = 3.5
    qs = [(1.9, 1.75, 1.3, 1.25), (W - 1.9, 1.75, 1.3, 1.25)]
    dr = (W / 2 - .6, 1.08, W / 2 + .6, 3.2)
    rondins(f, 0, H0 + .1, W, e, [hole(q) for q in qs] + [dr])
    for q in qs:
        win(f, *q, shutters=True)
    f.door(W / 2, 1.08, 1.2, 2.1)
    for i in range(4):
        f.box(W / 2 - 1.1, -.02 + .27 * i, 0, W / 2 + 1.1, .25 + .27 * i, 2.5 - .32 * i, "beam")
    for w, L in ((r, D), (l, D)):
        qs = [(L * u, 1.85, 1., 1.) for u in (.25, .5, .75)]
        rondins(w, 0, H0 + .1, L, e, [hole(q) for q in qs])
        for q in qs:
            win(w, *q)
    rondins(b, 0, H0 + .1, W, e)
    pitch = 50
    gh = W / 2 * math.tan(math.radians(pitch))
    for w in (f, b):
        gable_fill(w, W, e, gh, "siding")
        w.box(-.3, e - .14, -.05, W + .3, e + .12, .2, "beam", skip=((2, -1),))
    f2 = Wall(m, f.pt(0, 0, .22), f.n)
    f.box(W / 2 - 1.5, e + .25, 0, W / 2 + 1.5, e + 2.5, .07, "beam", skip=((2, -1),))
    win(f2, W / 2, e + .35, 2.7, 2.0, panes=3, trim=None)
    win(f2, W / 2, e + 3.1, 1.1, 1.1, trim=None)
    balcony(f, W / 2 - 2.3, W / 2 + 2.3, e + .2, 1.2, "bois")
    f.lantern(W / 2 + .95, 2.6)
    rg = bois_toit(m, W, D, e, pitch, 1.5, 1.7, .7)
    chimney(m, 2.4, -1.5, e + 1.5, rg - .6, 1.1, .9)
    for i in range(9 if B.FINE else 0):                   # réserve de bois
        for j in range(3):
            c = r.pt(D * .30 + i * .24 + (j % 2) * .12, .14 + j * .22, .05)
            m.tube([c, c + r.n * .5], .115, "bark", 5)
    return m


def bois_grand(seed, floors, W, D):
    """Auberge forestière : socle de pierre, étages en rondins, trois pignons pentus côté rue."""
    m = new(seed)
    x0, x1, z0, z1 = -W / 2, W / 2, -D / 2, D / 2
    f, r, b, l = frames(m, x0, x1, z0, z1)
    H0, H = 3.3, 2.75
    all4 = ((f, W), (r, D), (b, W), (l, D))
    shopfront(m, f, W, H0, "stone")
    sides(((r, D), (l, D), (b, W)), 0, H0, "stone", 3.6, 1., 1.2, 1.1)
    band(all4, H0 - .08, .3, "beam", .16, .2)
    n = max(3, round(W / 3.2))
    e = H0 + .2 + H * max(floors - 2, 0) + (.4 if floors > 1 else .5)
    for k in range(max(floors - 2, 0)):
        y, top = H0 + .2 + H * k, H0 + .2 + H * (k + 1)
        qs = [(W * (i + .5) / n, y + .75, 1.25, 1.4) for i in range(n)]
        rondins(f, 0, y, W, top, [hole(q) for q in qs])
        for q in qs:
            win(f, *q, shutters=True)
        for w, L in ((r, D), (l, D), (b, W)):
            q2 = max(2, round(L / 3.6))
            qs = [(L * (i + .5) / q2, y + .8, 1.05, 1.25) for i in range(q2)]
            rondins(w, 0, y, L, top, [hole(q) for q in qs])
            for q in qs:
                win(w, *q)
    for w, L in all4:
        rondins(w, 0, H0 + .2 + H * max(floors - 2, 0), L, e)
        w.box(-.2, e - .12, -.05, L + .2, e + .12, .2, "beam", skip=((2, -1),))
    # Grand toit parallèle à la rue, très pentu, et pignons qui portent les chambres.
    pitch = 46
    t = math.tan(math.radians(pitch))
    gh = D / 2 * t
    for w in (r, l):
        gable_fill(w, D, e, gh, "siding")
        w2 = Wall(m, w.pt(0, 0, .22), w.n)
        w.box(D / 2 - 1.3, e + .4, 0, D / 2 + 1.3, e + 2.1, .07, "beam", skip=((2, -1),))
        win(w2, D / 2, e + .5, 2.4, 1.5, panes=3, trim=None)
    m.push((0, 0, 0), 90)
    rg = bois_toit(m, D, W, e, pitch, 1.2, .9, .9)
    m.pop()
    ng = 1 if floors == 1 else (3 if W > 16 else 2)
    gw = min(5.0, W / ng - .6) if ng > 1 else 5.4
    for i in range(ng):
        u = W * (i + .5) / ng
        m.push((x0 + u, 0, 0))
        zf = z1 + .5
        g = Wall(m, (-gw / 2, 0, zf), (0, 0, 1))
        hh = 1.5
        tt = math.tan(math.radians(50))
        q = (gw / 2, e + .55, 2.2, 1.7)
        g.fill(0, e - .1, gw, e + hh, "siding")
        gable_fill(g, gw, e + hh, gw / 2 * tt, "siding")
        g2 = Wall(m, g.pt(0, 0, .22), g.n)
        g.box(q[0] - 1.25, q[1] - .1, 0, q[0] + 1.25, q[1] + q[3] + .1, .07, "beam", skip=((2, -1),))
        win(g2, *q, panes=3, trim=None)
        balcony(g, gw / 2 - 1.7, gw / 2 + 1.7, e + .4, 1.0, "bois")
        g.box(-.15, e - .22, -.6, gw + .15, e - .02, .1, "beam")
        yr = e + hh + gw / 2 * tt
        for s_ in (-1, 1):
            zb = zf - min(3.8, (yr - e) / t + .4)
            wl = [V(s_ * gw / 2, e - .1, zf), V(s_ * gw / 2, e + hh, zf), V(s_ * gw / 2, e + hh, zf - hh / t - .5), V(s_ * gw / 2, e - .1, zf - .5)]
            m.quad(*(wl[::-1] if s_ < 0 else [wl[0], wl[3], wl[2], wl[1]]) if s_ > 0 else wl, "siding")
            ex = gw / 2 + .55
            a, c = V(s_ * ex, yr + .12 - ex * tt, zf + .7), V(s_ * ex, yr + .12 - ex * tt, zb)
            h0, h1 = V(0, yr + .12, zf + .7), V(0, yr + .12, zb - .6)
            slab(m, *((c, a, h0, h1) if s_ > 0 else (a, c, h1, h0)), .22, .28, "beam", "roof", "beam")
        m.pop()
    for cx in (-.27, .27):
        chimney(m, cx * W, -1.2, e + 2., rg + .5, 1.1, .9)
    return m


# ------------------------------------------------------------------------------------------------ Hautecime
def baie(w, u, v, a, h, panes=3):
    """Grande baie : montants fins, sans croisillon."""
    if not B.FINE:
        w.window(u, v, a, h, shutters=False, panes=panes)
        return
    for i in range(panes):
        w.glass(u - a / 2 + a * i / panes, v, u - a / 2 + a * (i + 1) / panes, v + h, -.24)
    for i in range(panes + 1):
        c = u - a / 2 + a * i / panes
        w.box(c - .035, v, -.24, c + .035, v + h, -.14, "metal", skip=((2, -1), (1, 1), (1, -1)))
    for y in (v, v + h):
        w.box(u - a / 2, y - .04, -.24, u + a / 2, y + .04, -.12, "metal", skip=((2, -1),))


def lames(w, u0, u1, v0, v1, step=.42):
    """Claire-voie verticale de bois brûlé, devant le mur."""
    if not B.FINE:
        return
    n = max(1, int((u1 - u0) / step))
    for i in range(n + 1):
        u = u0 + (u1 - u0) * i / n
        w.box(u - .05, v0, .04, u + .05, v1, .2, "beam", skip=((2, -1), (1, -1)))


def cime(seed, floors, W, D, shops=True, wing=True):
    """Volumes décalés : socle de pierre sombre, étages de verre et de bois brûlé, toits plans à longs débords."""
    m = new(seed)
    x0, x1, z0, z1 = -W / 2, W / 2, -D / 2, D / 2
    f, r, b, l = frames(m, x0, x1, z0, z1)
    H0, H = (3.5, 2.95) if shops else (2.9, 2.85)
    all4 = ((f, W), (r, D), (b, W), (l, D))
    if shops:
        shopfront(m, f, W, H0, "stone", 1.8, metal=True)
    else:
        qs = [(W * .27, .35, 3.4, 2.1)]
        f.fill(0, 0, W, H0, "stone", [hole(q) for q in qs] + [(W * .72 - .7, 0, W * .72 + .7, 2.3)])
        for q in qs:
            baie(f, *q)
        f.door(W * .72, 0, 1.4, 2.3)
        f.lantern(W * .72 + 1.1, 2.)
        f.box(W * .72 - 1.4, -.02, 0, W * .72 + 1.4, .14, 1.4, "ground")
    sides(((r, D), (l, D), (b, W)), 0, H0, "stone", 4.2, 1.7, 1.2, 1.2, bars=0, panes=1, trim=None)
    n = max(2, round(W / 4.3))
    core = .30 * W                                        # noyau de pierre qui monte jusqu'au toit
    for k in range(floors - 1):
        y, top = H0 + H * k, H0 + H * (k + 1)
        qs = [(core + (W - core) * (i + .5) / n, y + .12, (W - core) / n - .7, 2.35) for i in range(n)]
        f.fill(core, y, W, top, "siding", [hole(q) for q in qs])
        for q in qs:
            baie(f, *q, panes=max(2, round(q[2] / 1.2)))
        q0 = (core / 2, y + .5, core * .42, 1.7)
        f.fill(0, y, core, top, "stone", [hole(q0)])
        baie(f, *q0, panes=1)
        deep = 1.7 if k % 2 == 0 else 1.25
        balcony(f, core + .1, W + (.8 if k % 2 == 0 else 0), y + .06, deep, "verre", slab="metal")
        f.box(core + .3, y - .13, .3, W - .2, y - .09, .4, "lamp")
        sides(((r, D), (l, D), (b, W)), y, H, "siding", 4.2, 1.9, 1.5, .75, bars=0, panes=2, trim=None)
        for w, L in ((r, D), (l, D)):
            lames(w, L * .02, L * .16, y + .1, top)
            lames(w, L * .84, L * .98, y + .1, top)
    y = H0 + H * (floors - 1)
    # Deux pans décalés : le grand monte vers l'avant, le petit vers l'arrière, avec un bandeau vitré entre les deux.
    u = W * .36 - W / 2 if wing else 0.
    hf = 2.3 if W > 12 else 1.8
    o = 1.7
    for xa, xb, front in ((u, x1, True), (x0, u, False)):
        yf, yb = (y + hf, y + .35) if front else (y + .5, y + hf + .5)
        for z, yy, w in ((z1, yf, f), (z0, yb, b)):
            ua, ub = (xa - x0, xb - x0) if w is f else (x1 - xb, x1 - xa)
            if yy - y > 1.2:
                q = ((ua + ub) / 2, y + .15, (ub - ua) - .8, yy - y - .45)
                w.fill(ua, y, ub, yy, "siding", [hole(q)])
                baie(w, *q, panes=max(2, round(q[2] / 1.3)))
            else:
                w.fill(ua, y, ub, yy, "siding")
        for x, nx in ((xa, -1), (xb, 1)):
            p = [V(x, y, z1), V(x, y, z0), V(x, yb, z0), V(x, yf, z1)]
            m.quad(*(p if nx > 0 else p[::-1]), "siding")
        ox0, ox1 = (o * .2 if xa > x0 else o), (o * .2 if xb < x1 else o)
        k = (yf - yb) / D
        a, c = z1 + o + .5, z0 - o * .7
        ya, yc = yf + k * (a - z1) + .3, yb - k * (z0 - c) + .3
        slab(m, V(xa - ox0, ya, a), V(xb + ox1, ya, a), V(xb + ox1, yc, c), V(xa - ox0, yc, c), .34, .46, "beam", "roof", "metal")
    chimney(m, u + 1.1, -D * .12, y + .5, y + hf + 1.7, 1.5, .8)
    if shops and W > 19:                                  # mât lumineux et vasques de l'hôtel
        for s_ in (-1, 1):
            planter(f, W / 2 + s_ * 1.7, .6)
    return m


FAMILIES = {
    "sol": (sol_chalet, sol_grand), "val": (val_chalet, val_grand), "forge": (forge_maison, forge_grand),
    "bois": (bois_cabane, bois_grand), "cime": (lambda: cime(141, 2, 10.8, 10.8, False), cime)}
SIZES = {"boutique": (1, 14.6, 10.6), "immeuble3": (3, 17.6, 11.8), "immeuble": (4, 15.5, 11.5), "hotel": (4, 20.6, 14.0)}
VILLAGES = {}
for i, (fam, (small, big)) in enumerate(FAMILIES.items()):
    VILLAGES[f"{fam}_chalet"] = small
    for j, (k, (fl, w, d)) in enumerate(SIZES.items()):
        extra = {"dome": True} if fam == "val" and k == "hotel" else ({"stack": k != "boutique"} if fam == "forge" else {})
        VILLAGES[f"{fam}_{k}"] = (lambda big=big, s=200 + i * 10 + j, fl=fl, w=w, d=d, extra=extra: big(s, fl, w, d, **extra))
