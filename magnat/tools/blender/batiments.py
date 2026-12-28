"""Bâtiments de la rue témoin : chalet, immeuble, commerce. Façade principale vers +z, origine au sol."""
import math

import numpy as np

from kit import UP, V, Mesh, unit

# Niveau de détail : False = version lointaine (mêmes volumes et mêmes emplacements, dix fois moins de triangles).
FINE = True


def fine(on):
    global FINE
    FINE = on


class Wall:
    """Repère d'un mur vu de l'extérieur : u vers la droite, v vers le haut, d vers l'extérieur."""

    def __init__(self, m, o, n):
        self.m, self.o, self.n = m, np.asarray(o, float), unit(np.asarray(n, float))
        self.r = np.cross(UP, self.n)

    def pt(self, u, v, d=0.):
        return self.o + self.r * u + UP * v + self.n * d

    def box(self, u0, v0, d0, u1, v1, d1, slot, bevel=0., skip=()):
        if not FINE:
            bevel, skip = 0., tuple(skip) + ((2, -1),)
        self.m.obox(self.pt((u0 + u1) / 2, (v0 + v1) / 2, (d0 + d1) / 2), (self.r, UP, self.n),
                    (abs(u1 - u0) / 2, abs(v1 - v0) / 2, abs(d1 - d0) / 2), slot, bevel, skip)

    def rect(self, u0, v0, u1, v1, d, slot, uv=None, x=0.):
        self.m.quad(self.pt(u0, v0, d), self.pt(u1, v0, d), self.pt(u1, v1, d), self.pt(u0, v1, d), slot, uv, None, x)

    def fill(self, u0, v0, u1, v1, slot, holes=(), depth=.22):
        """Pan de mur percé ; les tableaux des ouvertures sont en retrait."""
        if not FINE:
            self.m.grid(self.pt(u0, v0), self.pt(u1, v0), self.pt(u1, v1), self.pt(u0, v1), slot, 2.4)
            return
        us = sorted({u0, u1, *[h[0] for h in holes], *[h[2] for h in holes]})
        vs = sorted({v0, v1, *[h[1] for h in holes], *[h[3] for h in holes]})
        us = [u for u in us if u0 <= u <= u1]
        vs = [v for v in vs if v0 <= v <= v1]
        for a, b in zip(us, us[1:]):
            for c, d in zip(vs, vs[1:]):
                mu, mv = (a + b) / 2, (c + d) / 2
                if any(h[0] < mu < h[2] and h[1] < mv < h[3] for h in holes):
                    continue
                self.m.grid(self.pt(a, c), self.pt(b, c), self.pt(b, d), self.pt(a, d), slot, 1.2)
        for a, c, b, d in holes:
            p = lambda u, v, k: self.pt(u, v, -depth * k)
            self.m.quad(p(a, c, 0), p(a, d, 0), p(a, d, 1), p(a, c, 1), slot)
            self.m.quad(p(b, c, 1), p(b, d, 1), p(b, d, 0), p(b, c, 0), slot)
            self.m.quad(p(a, d, 0), p(b, d, 0), p(b, d, 1), p(a, d, 1), slot)
            self.m.quad(p(a, c, 1), p(b, c, 1), p(b, c, 0), p(a, c, 0), slot)

    # --- menuiseries ---
    def glass(self, u0, v0, u1, v1, d, slot="glass"):
        w, h = u1 - u0, v1 - v0
        # uv = position dans la vitre (m) ; donnée libre = tirage de la pièce (allumée, rideaux, teinte).
        self.rect(u0, v0, u1, v1, d, slot, [(0, 0), (w, 0), (w, h), (0, h)], float(self.m.rng.random()))

    def window(self, u, v, w, h, shutters=True, panes=2, bars=1, depth=.22, surround="frame", box=False, snow=True, deco=False):
        """Fenêtre en retrait dans une ouverture (u = axe, v = appui)."""
        a, b, t = u - w / 2, u + w / 2, .07
        if not FINE:
            self.rect(a - .12, v - .10, b + .12, v + h + .17, .03, "beam")
            self.rect(a, v, b, v + h, .05, "frame")
            for i in range(panes):
                p, q = a + t + (w - t) * i / panes, a + (w - t) * (i + 1) / panes
                self.glass(p, v + t, q, v + h - t, .07)
            if shutters:
                sw = w / 2 * .98
                self.rect(a - .05 - sw, v - .02, a - .05, v + h + .02, .06, "shutter")
                self.rect(b + .05, v - .02, b + .05 + sw, v + h + .02, .06, "shutter")
            if box:
                self.box(a, v - .06, .08, b, v + .16, .30, "rail", skip=((1, -1),))
                self.rect(a + .05, v + .1, b - .05, v + .34, .2, "foliage", [(0, 0)] * 4)
            return
        self.glass(a, v, b, v + h, -depth + .02)
        fd0, fd1 = -depth + .02, -depth + .10
        for q in ((a, v, a + t, v + h), (b - t, v, b, v + h), (a + t, v, b - t, v + t), (a + t, v + h - t, b - t, v + h)):
            self.box(q[0], q[1], fd0, q[2], q[3], fd1, "frame", skip=((2, -1),))
        for i in range(1, panes):
            c = a + w * i / panes
            self.box(c - .035, v + t, fd0, c + .035, v + h - t, fd1, "frame", skip=((2, -1), (1, 1), (1, -1)))
        for i in range(1, bars + 1):
            c = v + h * i / (bars + 1)
            self.box(a + t, c - .02, fd0, b - t, c + .02, fd1 - .03, "frame", skip=((2, -1), (0, 1), (0, -1)))
        # Appui débordant, linteau, neige sur l'appui.
        self.box(a - .10, v - .09, -depth, b + .10, v, .12, "beam", .012)
        self.box(a - .12, v + h, -.02, b + .12, v + h + .17, .055, "beam", .012)
        if snow and not box:
            self.snow_strip(a - .08, b + .08, v, .0, .11)
        if box:
            self.box(a, v - .06, .10, b, v + .16, .32, "rail", .01)
            for k in range(int(w / .16)):
                c = self.pt(a + .1 + k * .16, v + .2 + self.m.rng.random() * .05, .21)
                self.m.tube([c, c + V(0, .17, 0)], [.10, .01], "foliage", 5, False)
            self.snow_strip(a + .02, b - .02, v + .25, .13, .29, .07)
        if deco:                              # encadrement peint à la chaux, avec clé et oreilles
            o = .30 if not shutters else .13
            for q in ((a - o, v + h + .17, b + o, v + h + .33), (a - o, v - .27, b + o, v - .09)) + (() if shutters else ((a - o, v - .09, a - .10, v + h + .17), (b + .10, v - .09, b + o, v + h + .17))):
                self.rect(*q, .012, "ground")
            self.box(u - .10, v + h + .15, 0, u + .10, v + h + .40, .05, "ground", .012)
        if shutters:
            sw = w / 2 * .98
            for sg in (-1, 1):
                x0 = a - .05 - sw if sg < 0 else b + .05
                self.box(x0, v - .02, .015, x0 + sw, v + h + .02, .06, "shutter")
                for y in (.2, .8):
                    self.box(x0 + .03, v + h * y - .05, .06, x0 + sw - .03, v + h * y + .05, .085, "shutter", skip=((2, -1),))
                c0, c1 = x0 + sw / 2, v + h * .66      # cœur découpé, ferrures
                self.m.quad(self.pt(c0, c1 - .09, .064), self.pt(c0 + .075, c1 + .02, .064), self.pt(c0, c1 + .035, .064), self.pt(c0 - .075, c1 + .02, .064), "tyre")
                for sx in (-1, 1):
                    self.m.tri(self.pt(c0 + sx * .037 - .037, c1 + .02, .065), self.pt(c0 + sx * .037 + .037, c1 + .02, .065), self.pt(c0 + sx * .037, c1 + .065, .065), "tyre")
                for y in (.2, .8):
                    k0, k1 = (x0 + sw - .24, x0 + sw + .03) if sg < 0 else (x0 - .03, x0 + .24)
                    self.box(k0, v + h * y - .018, .085, k1, v + h * y + .018, .10, "metal", skip=((2, -1),))
                self.m.beam(self.pt(x0 + .06, v + h * .24, .07), self.pt(x0 + sw - .06, v + h * .76, .07), .08, .03, "shutter", up=self.n)

    def snow_strip(self, u0, u1, v, d0, d1, t=.06):
        if not FINE:
            self.m.quad(self.pt(u0, v + t, d1), self.pt(u1, v + t, d1), self.pt(u1, v + t, d0), self.pt(u0, v + t, d0), "snow", None, None, .1)
            return
        r = self.m.rng.random(8)
        n = 6
        self.m.surface(lambda i, j: self.pt(u0 + (u1 - u0) * i / n,
                                            v + t * (.8 + .4 * r[i]) * (0 if i in (0, n) else 1) * [0, .8, 1, .8, 0][j],
                                            d1 + (d0 - d1) * j / 4), n, 4, "snow", x=lambda i, j: .1)

    def door(self, u, v, w, h, depth=.25):
        a, b = u - w / 2, u + w / 2
        if not FINE:
            self.rect(a, v, b, v + h, .03, "door")
            self.glass(a + w * .28, v + h * .55, b - w * .28, v + h * .82, .05)
            return
        self.rect(a, v, b, v + h, -depth, "door")
        self.box(a, v, -depth, a + .10, v + h, .04, "beam", .01)
        self.box(b - .10, v, -depth, b, v + h, .04, "beam", .01)
        self.box(a, v + h - .10, -depth, b, v + h, .04, "beam", .01)
        self.glass(a + w * .28, v + h * .55, b - w * .28, v + h * .82, -depth + .015)
        self.box(a + w * .28 - .04, v + h * .55 - .04, -depth, b - w * .28 + .04, v + h * .55, -depth + .05, "beam")
        self.box(a + w * .28 - .04, v + h * .82, -depth, b - w * .28 + .04, v + h * .82 + .04, -depth + .05, "beam")
        for y in (.1, .3):
            self.box(a + .2, v + h * y, -depth, b - .2, v + h * (y + .16), -depth + .04, "door", .01)
        self.box(b - .24, v + h * .46, -depth + .02, b - .19, v + h * .52, -depth + .09, "chrome")

    def lantern(self, u, v, d=0.):
        if not FINE:
            self.box(u - .1, v - .16, d + .1, u + .1, v + .16, d + .3, "lamp")
            return
        self.m.beam(self.pt(u, v + .32, d), self.pt(u, v + .32, d + .30), .04, .04, "metal")
        c = self.pt(u, v, d + .28)
        self.m.box(c + V(-.08, -.14, -.08), c + V(.08, .13, .08), "lamp")
        for sx in (-1, 1):
            for sz in (-1, 1):
                self.m.box(c + V(sx * .09 - .012, -.16, sz * .09 - .012), c + V(sx * .09 + .012, .14, sz * .09 + .012), "metal")
        self.m.tube([c + V(0, .13, 0), c + V(0, .30, 0)], [.17, .02], "metal", 4)
        self.m.box(c + V(-.11, -.18, -.11), c + V(.11, -.14, .11), "metal")

    def balcony(self, u0, u1, v, deep=1.25, posts=(), top=None, carved=True, sides=True):
        m = self.m
        self.box(u0, v - .16, 0, u1, v - .02, deep, "beam", .015)
        if not FINE:
            # Garde-corps : panneau plein, les vides entre balustres sont dessinés par la matière (donnée libre = 1).
            for q0, q1 in ((self.pt(u0, v, deep), self.pt(u1, v, deep)), (self.pt(u0, v, 0), self.pt(u0, v, deep)), (self.pt(u1, v, deep), self.pt(u1, v, 0))):
                L = float(np.linalg.norm(q1 - q0))
                uv = [(0, 0), (L, 0), (L, .92), (0, .92)]
                m.quad(q0, q1, q1 + UP * .92, q0 + UP * .92, "rail", uv, None, 1.)
                m.quad(q1, q0, q0 + UP * .92, q1 + UP * .92, "rail", uv, None, 1.)
            self.box(u0 - .04, v + .92, deep - .12, u1 + .04, v + 1.06, deep + .05, "snow", skip=((1, -1),))
            for u in posts:
                self.box(u - .08, v, deep - .20, u + .08, top or v + 2.6, deep - .04, "beam", skip=((1, 1), (1, -1)))
            return
        n = max(2, int((u1 - u0) / 1.6))
        for i in range(n + 1):                                # consoles
            u = u0 + .2 + (u1 - u0 - .4) * i / n
            self.box(u - .08, v - .36, -.05, u + .08, v - .16, deep + .06, "beam", .015)
            m.beam(self.pt(u, v - .95, .03), self.pt(u, v - .30, deep * .62), .11, .12, "beam")
        edges = [(self.pt(u0, v, deep - .06), self.pt(u1, v, deep - .06), self.n)]
        if sides:
            edges += [(self.pt(u0 + .05, v, .02), self.pt(u0 + .05, v, deep - .06), -self.r),
                      (self.pt(u1 - .05, v, .02), self.pt(u1 - .05, v, deep - .06), self.r)]
        for a, b, n_ in edges:
            m.beam(a + UP * .98, b + UP * .98, .13, .07, "rail", bevel=.012)
            m.beam(a + UP * .88, b + UP * .88, .05, .07, "rail")
            m.beam(a + UP * .10, b + UP * .10, .05, .07, "rail")
            L = np.linalg.norm(b - a)
            t = unit(b - a)
            k = max(1, int(L / .19))
            prof = [(.02, .085), (.26, .085), (.34, .045), (.46, .072), (.58, .045), (.66, .085), (.90, .085)] if carved else \
                [(.10, .03), (.90, .03)]
            for i in range(k):
                c = a + t * (L * (i + .5) / k)
                for sg in (1, -1):
                    for (y0, w0), (y1, w1) in zip(prof, prof[1:]):
                        e = n_ * .014 * sg
                        q = [c - t * w0 + UP * y0 + e, c + t * w0 + UP * y0 + e, c + t * w1 + UP * y1 + e, c - t * w1 + UP * y1 + e]
                        if np.dot(np.cross(q[1] - q[0], q[2] - q[0]), n_ * sg) < 0:
                            q.reverse()
                        m.quad(*q, "rail")
            m.push()
            ln = 8
            sr = m.rng.random(ln + 1)
            side = unit(np.cross(UP, t))
            m.surface(lambda i, j: a + t * (L * i / ln) + UP * (1.015 + .075 * (.7 + .5 * sr[i]) * [0, .85, 1, .85, 0][j])
                      + side * (.075 - .15 * j / 4), ln, 4, "snow", x=lambda i, j: .1, flip=np.dot(np.cross(t, -side), UP) < 0)
            m.pop()
        for u in posts:
            self.box(u - .08, v - .1, deep - .20, u + .08, top or v + 2.6, deep - .04, "beam", .018)


def frames(m, x0, x1, z0, z1):
    """Les 4 murs d'un volume : avant (+z), droite (+x), arrière, gauche."""
    return (Wall(m, (x0, 0, z1), (0, 0, 1)), Wall(m, (x1, 0, z1), (1, 0, 0)),
            Wall(m, (x1, 0, z0), (0, 0, -1)), Wall(m, (x0, 0, z0), (-1, 0, 0)))


def gable_fill(w, W, v0, h, slot):
    """Triangle de pignon, découpé en bandes."""
    n = 5 if FINE else 2
    for i in range(n):
        y0, y1 = h * i / n, h * (i + 1) / n
        a0, a1 = W / 2 * i / n, W / 2 * (i + 1) / n
        if i < n - 1:
            for s0, s1 in ((0., .5), (.5, 1.)):
                L = lambda a, s: a + (W - 2 * a) * s
                w.m.quad(w.pt(L(a0, s0), v0 + y0), w.pt(L(a0, s1), v0 + y0), w.pt(L(a1, s1), v0 + y1), w.pt(L(a1, s0), v0 + y1), slot)
        else:
            w.m.tri(w.pt(a0, v0 + y0), w.pt(W - a0, v0 + y0), w.pt(W / 2, v0 + y1), slot)


def roof(m, W, D, y, pitch, side=1.1, front=1.3, back=.7, thick=.42, purlins=5, stops=True, ornate=True):
    """Toit à deux pans, faîtage le long de z, centré. y : hauteur du haut des murs. Renvoie la hauteur du faîte."""
    t = math.tan(math.radians(pitch))
    ridge = y + W / 2 * t
    z0, z1 = -D / 2 - back, D / 2 + front
    for s in (-1, 1):
        down = unit(V(s, -t, 0))
        nrm = unit(V(s * t, 1, 0))
        L = (W / 2 + side) / math.cos(math.radians(pitch))
        top = V(0, ridge + .10, 0)
        P = lambda a, z, h=0.: top + down * a + V(0, 0, z) + nrm * h
        # Volige (dessous) et couverture (dessus), découpées pour l'occlusion.
        nz, na = (int((z1 - z0) / 1.3), 6) if FINE else (3, 2)
        for i in range(nz):
            for j in range(na):
                a0, a1 = L * j / na, L * (j + 1) / na
                q0, q1 = z0 + (z1 - z0) * i / nz, z0 + (z1 - z0) * (i + 1) / nz
                over = [P(a0, q0, .16), P(a0, q1, .16), P(a1, q1, .16), P(a1, q0, .16)]
                under = [P(a0, q0), P(a1, q0), P(a1, q1), P(a0, q1)]
                if s < 0:
                    over.reverse()
                    under.reverse()
                m.quad(*over, "roof")
                m.quad(*under, "beam")
        m.beam(P(L, z0, .06), P(L, z1, .06), .05, .26, "beam", up=nrm)
        # Rives décoratives avant et arrière.
        for z, sg in ((z1, 1), (z0, -1)):
            m.beam(P(-.02, z, .05), P(L + .04, z, .05), .34, .07, "beam", up=V(0, 0, sg), bevel=.012)
            if ornate and sg > 0:
                m.beam(P(.2, z + .05, .15), P(L + .02, z + .05, .15), .12, .05, "rail", up=V(0, 0, 1))
            if FINE and ornate and sg > 0:            # lambrequin découpé sous la rive
                nt = int(L / .27)
                for i in range(nt):
                    p, q = P(L * i / nt, z + .02, -.10), P(L * (i + 1) / nt, z + .02, -.10)
                    lo = (p + q) / 2 - UP * .17
                    for t3 in ((p, lo, q), (q, lo, p)):
                        m.tri(*t3, "rail")
        if FINE:
            m.tube([P(L + .07, z0 + .05, -.02), P(L + .07, z1 - .05, -.02)], .065, "metal", 6)
        # Chevrons apparents sous l'égout.
        k = int((z1 - z0) / .85)
        for i in range(k + 1 if FINE else 0):
            z = z0 + .15 + (z1 - z0 - .3) * i / k
            m.beam(P(L - side * 1.25, z, -.08), P(L - .06, z, -.08), .10, .16, "beam", up=nrm)
        # Neige : plaque épaisse aux bords arrondis, légèrement ondulée, qui déborde à l'égout.
        ge = lambda n0, l, e: np.unique(np.round(np.concatenate([[0, .05, .14, .3, .5], np.linspace(.9, l - .9, n0), [l - .5, l - .3, l - .14, l - .05, l]]), 3))
        az = ge(max(4, int((z1 - z0) / 1.2)), z1 - z0 - .06, 0)
        aa = np.concatenate([np.linspace(0, L - .85, 6), [L - .5, L - .28, L - .12, L - .02, L + .07, L + .10]])
        if not FINE:
            l = z1 - z0 - .06
            az = np.array([0, .12, .5, l / 3, l * 2 / 3, l - .5, l - .12, l])
            aa = np.array([0, L * .5, L - .5, L - .15, L + .07, L + .10])
        ph = m.rng.random(6) * 6.3
        zl = az[-1]

        def h(a, z):
            e = min(z, zl - z)
            f = math.sqrt(max(0., 1 - (1 - min(e / .32, 1)) ** 2))
            g = math.sqrt(max(0., 1 - (1 - min((L + .10 - a) / .34, 1)) ** 2))
            wob = .86 + .10 * math.sin(z * .9 + ph[0]) + .07 * math.sin(a * 1.3 + z * .5 + ph[1]) + .05 * math.sin(z * 2.3 + ph[2])
            return thick * min(f, g) * wob

        def sf(i, j):
            a, z = aa[i], az[j]
            hh = h(a, z)
            sag = .10 * max(0, (a - L + .3) / .4) ** 2
            return P(a, z0 + .03 + z, .165 + hh) - UP * sag

        m.surface(sf, len(aa) - 1, len(az) - 1, "snow", uv=lambda i, j: (az[j], aa[i]), x=lambda i, j: h(aa[i], az[j]) / 1., flip=s > 0)
        # Stalactites et arrêts de neige.
        for _ in range(int((z1 - z0) * 1.5) if FINE else 0):
            z = z0 + .3 + m.rng.random() * (z1 - z0 - .6)
            c = P(L + .01, z, .06)
            m.tube([c, c - UP * (.12 + .42 * m.rng.random() ** 2)], [.03, .002], "ice", 5, False)
    # Pannes apparentes en façade.
    for i in range(purlins if FINE else 0):
        f = -1 + 2 * i / (purlins - 1)
        x = f * (W / 2 - .15)
        yy = ridge - abs(x) * t - .16
        for za, zb in ((D / 2 - .1, z1 - .22), (z0 + .15, -D / 2 + .1)):
            m.beam(V(x, yy, za), V(x, yy, zb), .20, .26, "beam", bevel=.03)
    return ridge


def chimney(m, x, z, y0, y1, w=.75, d=.6):
    m.top = getattr(m, "top", []) + [(x, y1 + .6, z)]
    if not FINE:
        m.box(V(x - w / 2, y0, z - d / 2), V(x + w / 2, y1 + .3, z + d / 2), "stone", skip=((1, -1),))
        m.box(V(x - w / 2 - .1, y1 + .3, z - d / 2 - .1), V(x + w / 2 + .1, y1 + .6, z + d / 2 + .1), "snow", skip=((1, -1),))
        return
    m.box(V(x - w / 2, y0, z - d / 2), V(x + w / 2, y1, z + d / 2), "stone")
    m.box(V(x - w / 2 - .08, y1, z - d / 2 - .08), V(x + w / 2 + .08, y1 + .12, z + d / 2 + .08), "ground", .02)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box(V(x + sx * (w / 2 - .1) - .06, y1 + .12, z + sz * (d / 2 - .1) - .06), V(x + sx * (w / 2 - .1) + .06, y1 + .42, z + sz * (d / 2 - .1) + .06), "stone")
    m.box(V(x - w / 2 - .12, y1 + .42, z - d / 2 - .12), V(x + w / 2 + .12, y1 + .50, z + d / 2 + .12), "ground", .02)
    snow_cap(m, V(x, y1 + .50, z), w / 2 + .10, d / 2 + .10, .24)


def snow_cap(m, c, hx, hz, t, n=6):
    if not FINE:
        n = 2
    e = lambda q: math.sqrt(max(0., 1 - abs(q) ** 3))
    g = lambda i: -math.cos(math.pi * i / n)
    m.surface(lambda i, j: c + V(g(i) * hx, t * e(g(i)) * e(g(j)), g(j) * hz), n, n, "snow", x=lambda i, j: t * e(g(i)) * e(g(j)), flip=True)


def quoins(m, x0, x1, z0, z1, y1, slot="ground"):
    """Chaînes d'angle en pierre de taille."""
    k = int(y1 / .42)
    if not FINE:
        return
    for sx, x in ((-1, x0), (1, x1)):
        for sz, z in ((-1, z0), (1, z1)):
            for i in range(k):
                a, b = (.55, .32) if i % 2 else (.32, .55)
                m.box(V(x + sx * .045, i * y1 / k + .012, z + sz * .045), V(x - sx * a, (i + 1) * y1 / k - .012, z - sz * b), slot, .02)


# ------------------------------------------------------------------------------------------------ ornements
def garland(m, a, b, sag=.0, bulbs=.42, red=True):
    """Guirlande de sapin et petites lampes le long d'une ligne."""
    if not FINE:
        return
    a, b = np.asarray(a, float), np.asarray(b, float)
    L = float(np.linalg.norm(b - a))
    n = max(2, int(L / .16))
    side = unit(np.cross(unit(b - a), UP))
    q = lambda t: a + (b - a) * t - UP * sag * 4 * t * (1 - t)
    for i in range(n):
        c, r = q((i + .5) / n), .075 + .03 * m.rng.random()
        for d in (UP, side):
            w = unit(np.cross(d, b - a))
            m.quad(c - (b - a) / n * .7 - w * r, c + (b - a) / n * .7 - w * r, c + (b - a) / n * .7 + w * r, c - (b - a) / n * .7 + w * r, "foliage", [(0, 0)] * 4)
            m.quad(c - (b - a) / n * .7 + w * r, c + (b - a) / n * .7 + w * r, c + (b - a) / n * .7 - w * r, c - (b - a) / n * .7 - w * r, "foliage", [(0, 0)] * 4)
    for i in range(int(L / bulbs)):
        c = q((i + .5) * bulbs / L) - UP * .07
        s_ = "lamp" if not red or i % 3 else "fabric_a"
        m.tube([c + UP * .045, c, c - UP * .045], [.006, .038, .006], s_, 5, False)


def wreath(w, u, v, r=.24, d=.06):
    if not FINE:
        return
    for i in range(12):
        t = math.tau * i / 12
        c = w.pt(u + math.cos(t) * r, v + math.sin(t) * r, d)
        o = w.r * math.cos(t) + UP * math.sin(t)
        w.m.tube([c - o * .02 - w.n * .04, c + o * .09 + w.n * .05], [.10, .02], "foliage", 5, False)
    c = w.pt(u, v - r, d + .08)
    for s_ in (-1, 1):
        w.m.quad(*[c, c + w.r * s_ * .13 + UP * .07, c + w.r * s_ * .13 - UP * .07, c][:: 1 if s_ < 0 else -1], "fabric_a")
    w.m.tube([c - w.n * .02, c + w.n * .03], [.03, .03], "fabric_a", 6)


def planter(w, u, d=.45, h=1.05):
    """Bac de bois et petit sapin garni, de part et d'autre des portes."""
    m = w.m
    w.box(u - .22, 0, d - .22, u + .22, .42, d + .22, "rail", .02)
    c = w.pt(u, .42, d)
    if not FINE:
        return
    for i, (y, r) in enumerate(((0, .30), (.26, .24), (.50, .17), (.72, .10))):
        m.tube([c + UP * (y * h), c + UP * (y * h + .36)], [r, .01], "foliage", 7, False)
    for i in range(9):
        t, y = i * 2.4, .08 + .085 * i
        r = .29 * (1 - y / 1.1)
        q = c + V(math.cos(t) * r, y * h, math.sin(t) * r)
        m.tube([q + UP * .035, q, q - UP * .035], [.005, .03, .005], "lamp", 5, False)
    snow_cap(m, c + UP * (.98 * h), .06, .06, .10, 3)


def skis(w, u, d=.10, n=3):
    if not FINE:
        return
    col = ("fabric_a", "coat", "frame", "shutter")
    for i in range(n):
        for k in (0, .11):
            a, b = w.pt(u + i * .34 + k, 0, d + .30), w.pt(u + i * .34 + k + .05, 1.72 + .06 * (i % 2), d - .02)
            w.m.beam(a, b, .085, .022, col[i % 4], up=w.n)
    w.box(u - .15, 1.22, 0, u + n * .34 + .1, 1.30, d - .02, "beam")


def sign(w, u, v, slot="board"):
    """Enseigne en potence : ferronnerie, panneau de bois et liseré doré."""
    m = w.m
    w.box(u - .03, v + .55, 0, u + .03, v + .61, 1.05, "metal")
    m.beam(w.pt(u, v + .15, .02), w.pt(u, v + .56, .62), .025, .025, "metal")
    w.box(u - .035, v - .14, .30, u + .035, v + .44, 1.0, slot, .01)
    if FINE:
        for s_ in (-1, 1):
            c, e = w.pt(u + s_ * .04, v + .15, .65), w.r * s_
            for i in range(12):
                t0, t1 = math.tau * i / 12, math.tau * (i + 1) / 12
                p = lambda t, r: c + w.n * math.cos(t) * r + UP * math.sin(t) * r
                q = [p(t0, .15), p(t0, .19), p(t1, .19), p(t1, .15)]
                if np.dot(np.cross(q[1] - q[0], q[2] - q[0]), e) < 0:
                    q.reverse()
                m.quad(*q, "letters")
        snow_cap(m, w.pt(u, v + .44, .65), .05 if abs(w.n[0]) < .5 else .36, .36 if abs(w.n[0]) < .5 else .05, .07, 4)


def downpipe(m, x, z, y1, sz=1):
    m.tube([V(x, y1, z + sz * .55), V(x, y1 - .45, z + sz * .10), V(x, .35, z + sz * .10), V(x, .12, z + sz * .28)], .048, "metal", 6)
    for y in (y1 * .3, y1 * .65):
        m.tube([V(x, y, z + sz * .10), V(x, y + .05, z + sz * .10)], .062, "metal", 6)


def chalet(seed=3, W=9.6, D=11.0, luxe=False, farm=False):
    m = Mesh(seed)
    m.coarse = not FINE
    H0, H1 = 2.9, 2.75
    kx, kz = W / 9.6, D / 11.0
    x0, x1, z0, z1 = -W / 2, W / 2, -D / 2, D / 2
    f, r, b, l = frames(m, x0, x1, z0, z1)
    eave = H0 + H1 + (1.1 if not farm else .3)
    # Rez-de-chaussée en pierre.
    dw, dh = 1.25, 2.2
    gw = [(1.6 * kx, .95, 1.15 * (1.5 if luxe else 1), 1.15), (7.9 * kx, .95, 1.3 * (1.5 if luxe else 1), 1.15)]
    hole = lambda c: (c[0] - c[2] / 2, c[1], c[0] + c[2] / 2, c[1] + c[3])
    ud = 4.6 * kx
    f.fill(0, 0, W, H0, "stone", [hole(q) for q in gw] + [(ud - dw / 2, 0, ud + dw / 2, dh)])
    for q in gw:
        f.window(*q, shutters=True)
    f.door(ud, 0, dw, dh)
    wreath(f, ud, 1.42, .2, -.16)
    f.box(ud - .9, -.02, 0, ud + .9, .16, 1.2, "ground", .03)
    f.box(ud - .65, .14, 0, ud + .65, .20, .7, "pave")
    f.lantern(ud + 1.05, 1.95)
    f.lantern(ud - 1.05, 1.95)
    planter(f, ud + 1.25, .5)
    skis(f, .32 * kx, .12, 2 if not luxe else 4)
    for w, L in ((r, D), (l, D)):
        qs = [(2.4 * kz, 1.05, .9, .9), (5.6 * kz, 1.05, .9, .9), (8.7 * kz, 1.05, .9, .9)]
        w.fill(0, 0, L, H0, "stone", [hole(q) for q in qs])
        for q in qs:
            w.window(*q, shutters=False)
    b.fill(0, 0, W, H0, "stone")
    for w, L in ((f, W), (r, D), (b, W), (l, D)):
        w.box(-.12, H0 - .02, -.1, L + .12, H0 + .26, .12, "beam", .03)
    y1 = H0 + .26
    fw = [(1.75 * kx, y1 + .75, 1.2 * kx, 1.35), (7.85 * kx, y1 + .75, 1.2 * kx, 1.35)]
    fd = (4.8 * kx, y1 + .05, 1.9 * kx, 2.1)
    f.fill(0, y1, W, eave, "siding", [hole(q) for q in fw + [fd]])
    for q in fw:
        f.window(*q, box=True)
    f.window(*fd, shutters=True, panes=2 if not luxe else 4, bars=2, snow=False)
    for w, L in ((r, D), (l, D)):
        qs = [(2.2 * kz, y1 + .8, 1.1, 1.2), (5.5 * kz, y1 + .8, 1.1, 1.2), (8.8 * kz, y1 + .8, 1.1, 1.2)]
        if farm:
            qs = qs[:2]
        w.fill(0, y1, L, eave, "plaster" if not farm else "siding", [hole(q) for q in qs])
        for q in qs:
            w.window(*q, deco=not farm)
    b.fill(0, y1, W, eave, "siding")
    for w in (b,):
        for q in ((2.6 * kx, y1 + .8, 1.1, 1.2), (6.9 * kx, y1 + .8, 1.1, 1.2)):
            w2 = Wall(m, w.pt(0, 0, .24), w.n)
            w.box(q[0] - .75, q[1] - .15, 0, q[0] + .75, q[1] + 1.4, .06, "beam")
            w2.window(*q, shutters=False)
    pitch = 27 if not farm else 22
    gh = W / 2 * math.tan(math.radians(pitch))
    for w in (f, b):
        gable_fill(w, W, eave, gh, "siding")
        w.box(0, eave - .14, -.05, W, eave + .10, .09, "beam", .02)
        for u in (.24, .76):                              # potelets du pignon
            w.box(W * u - .07, eave + .1, 0, W * u + .07, eave + gh * min(u, 1 - u) * 1.8, .06, "beam")
    if not farm:
        # Porte-fenêtre du pignon, posée en applique, avec son balcon.
        y2 = eave - .02
        a, c = 4.8 * kx - 1.25 * kx, 4.8 * kx + 1.25 * kx
        f.box(a, y2 + .02, 0, c, y2 + 1.98, .05, "beam")
        f2 = Wall(m, f.pt(0, 0, .27), f.n)
        f2.window(4.8 * kx, y2 + .1, 2.0 * kx, 1.72, shutters=False, panes=3 if not luxe else 5, bars=1, snow=False)
        for u in (a, c):
            f.box(u - .07, y2 + .02, 0, u + .07, y2 + 1.98, .30, "beam")
        f.box(a - .1, y2 + 1.86, 0, c + .1, y2 + 2.02, .34, "beam", .02)
        f.balcony(2.9 * kx, 6.7 * kx, y2 + .06, 1.0)
        garland(m, f.pt(2.95 * kx, y2 + .82, 1.02), f.pt(6.65 * kx, y2 + .82, 1.02), .10)
    f.balcony(.15, W - .15, y1 + .06, 1.35, posts=(.3, W - .3), top=eave + .25)
    n = 3
    for i in range(n):
        f.m and garland(m, f.pt(.3 + (W - .6) * i / n, y1 + .92, 1.38), f.pt(.3 + (W - .6) * (i + 1) / n, y1 + .92, 1.38), .20)
    # Poteaux d'angle, tas de bois, banc, toit, cheminée.
    for x in (x0, x1):
        for z in (z0, z1):
            m.box(V(x - .13, y1, z - .13), V(x + .13, eave + .1, z + .13), "beam", .025 if FINE else 0)
    o = D - 4.35
    if FINE:
        for i in range(13):
            for j in range(5):
                c = r.pt(o + i * .21 + (j % 2) * .1, .14 + j * .19, .02)
                m.tube([c, c + r.n * (.42 + .06 * m.rng.random())], .10, "bark", 6)
    else:
        r.box(o - .1, 0, 0, o + 2.7, 1.08, .42, "bark")
    r.box(o - .25, 1.08, 0, o + 3.05, 1.14, .65, "beam", .01)
    m.push(r.pt(o + 1.4, 1.14, .33), 90)
    snow_cap(m, V(0, 0, 0), 1.62, .32, .16)
    m.pop()
    bx = W - 2.7
    f.box(bx, .38, .25, bx + 2.1, .46, .70, "rail", .015)
    f.box(bx, .60, .16, bx + 2.1, .92, .22, "rail", .015)
    for u in (bx + .2, bx + 1.9):
        f.box(u - .05, 0, .2, u + .05, .4, .65, "beam")
    rg = roof(m, W, D, eave, pitch)
    for x in (x0 - .06, x1 + .06):
        downpipe(m, x, z1 - .3, eave - .2, 0)
    chimney(m, 1.9 * kx, -1.5 * kz, eave + .8, rg + .75)
    if luxe:
        chimney(m, -2.4 * kx, -2.2 * kz, eave + .8, rg + .55, 1.0, .7)
    return m


def tower(m, x, z, r, y0, y1, h):
    """Tourelle d'angle à pans : pierre, crépi, bois, flèche enneigée."""
    n = 8
    P = lambda k, y, q=r: V(x + math.cos((k + .5) * math.tau / n) * q, y, z - math.sin((k + .5) * math.tau / n) * q)
    lv = [(0, 3.5, "stone"), (3.5, y1 - 2.7, "plaster"), (y1 - 2.7, y1, "siding")]
    for k in range(n):
        for a, b, s_ in lv:
            m.grid(P(k, a), P(k + 1, a), P(k + 1, b), P(k, b), s_, 1.6 if FINE else 4)
        for y in (3.5, y1 - 2.7, y1 - .05):
            m.beam(P(k, y, r + .05), P(k + 1, y, r + .05), .14, .22, "beam")
        c = (P(k, 0) + P(k + 1, 0)) / 2
        nn = unit(c - V(x, 0, z))
        if nn[2] > -.2:
            w = Wall(m, P(k, 0), nn)
            wd = float(np.linalg.norm(P(k + 1, 0) - P(k, 0)))
            for y in np.arange(4.2, y1 - 1.2, 2.85):
                w3 = Wall(m, w.pt(0, 0, .24), nn)
                w.box(wd / 2 - .52, y - .1, 0, wd / 2 + .52, y + 1.5, .05, "beam")
                w3.window(wd / 2, y, .85, 1.35, shutters=False, snow=False)
        a, b, t = P(k, y1 - .1, r + .55), P(k + 1, y1 - .1, r + .55), V(x, y1 + h, z)
        m.tri(b, a, V(x, y1 + .1, z), "beam")
        steps = 5
        e = lambda q, j: q * (1 - j / steps) + t * (j / steps)
        for j in range(steps):
            up = unit(np.cross(b - a, t - a))
            g = lambda j_: up * .16 * math.sin(math.pi * min(j_ / steps + .25, 1))
            q = [e(a, j) + g(j), e(b, j) + g(j), e(b, j + 1) + g(j + 1), e(a, j + 1) + g(j + 1)]
            m.quad(*q, "snow" if j < 4 else "roof", None, None, .2)
        m.quad(a - UP * .05, b - UP * .05, b + unit(np.cross(b - a, t - a)) * .12, a + unit(np.cross(b - a, t - a)) * .12, "snow", None, None, .1)
    m.tube([V(x, y1 + h - .1, z), V(x, y1 + h + .9, z)], [.05, .01], "chrome", 6, False)


def immeuble(seed=5, floors=4, W=15.5, D=11.5, hotel=False, text=None):
    """Immeuble de village : socle de pierre commerçant, étages crépis, attique bois, toit à lucarnes parallèle à la rue."""
    m = Mesh(seed)
    m.coarse = not FINE
    H0, H = 3.5, 2.85
    x0, x1, z0, z1 = -W / 2, W / 2, -D / 2, D / 2
    f, r, b, l = frames(m, x0, x1, z0, z1)
    eave = H0 + H * (floors - 1) + (.15 if floors > 1 else .35)
    hole = lambda c: (c[0] - c[2] / 2, c[1], c[0] + c[2] / 2, c[1] + c[3])
    # Socle : vitrines et entrée. L'entrée d'un hôtel est au centre, sous une marquise.
    nb = max(2, round((W - 1.6) / 3.75))
    ew = 2.4 if hotel else 1.5
    ei = nb / 2 if hotel or nb % 2 == 0 else (nb + 1) // 2
    ei = int(ei)
    bay = (W - ew - .9) / nb
    shops, u = [], .3
    for i in range(nb):
        if i == ei:
            eu = u + .15 + ew / 2
            u += ew + .3
        shops.append((u + bay / 2, .45, min(bay - .75, 3.2), 2.35))
        u += bay
    f.fill(0, 0, W, H0, "stone", [hole(q) for q in shops] + [(eu - ew / 2, 0, eu + ew / 2, 2.5)], .35)
    for i, (u, v, w, h) in enumerate(shops):
        if FINE:
            f.glass(u - w / 2, v, u + w / 2, v + h, -.3, "shopglass")
        else:
            f.rect(u - w / 2 - .12, v - .12, u + w / 2 + .12, v + h + .1, .03, "beam")
            for k in range(3):
                f.glass(u - w / 2 + w * k / 3 + .04, v, u - w / 2 + w * (k + 1) / 3 - .04, v + h, .06, "shopglass")
        for k in range(4 if FINE else 0):
            c = u - w / 2 + w * k / 3
            f.box(c - .05, v, -.32, c + .05, v + h, -.2, "beam", .01)
        f.box(u - w / 2, v + h * .76, -.32, u + w / 2, v + h * .76 + .07, -.2, "beam")
        f.box(u - w / 2 - .1, v - .1, -.35, u + w / 2 + .1, v, .1, "ground", .02)
        f.box(u - w / 2 - .15, v + h, -.02, u + w / 2 + .15, v + h + .34, .12, "board", .02)
        awning(f, u, v + h + .02, w + .3, 1.15)
        garland(m, f.pt(u - w / 2 + .05, v + h - .10, -.12), f.pt(u + w / 2 - .05, v + h - .10, -.12), .16)
        if i in (0, nb - 1) and FINE:
            planter(f, u + (w / 2 + .32) * (1 if i else -1), .38, .9)
    f.door(eu, 0, ew, 2.5, .35)
    wreath(f, eu, 1.62, .24, -.24)
    f.box(eu - ew / 2 - .4, -.02, 0, eu + ew / 2 + .4, .14, .9, "ground", .03)
    f.lantern(eu - ew / 2 - .32, 2.25)
    f.lantern(eu + ew / 2 + .32, 2.25)
    sign(f, shops[0][0] - shops[0][2] / 2 - .28 if not hotel else eu + ew / 2 + .9, 2.55)
    if hotel:
        f.box(eu - 2.1, 2.95, 0, eu + 2.1, 3.15, 2.5, "beam", .03)
        f.box(eu - 2.15, 3.15, -.02, eu + 2.15, 3.32, 2.55, "snow", .05)
        for s_ in (-1, 1):
            f.box(eu + s_ * 1.9 - .09, 0, 2.25, eu + s_ * 1.9 + .09, 2.95, 2.43, "beam", .02)
            planter(f, eu + s_ * 1.45, 2.3, 1.2)
        garland(m, f.pt(eu - 2.1, 2.93, 2.53), f.pt(eu + 2.1, 2.93, 2.53), .14)
        f.box(eu - .95, .13, .2, eu + .95, .16, 2.9, "fabric_a")
    for w, L in ((r, D), (l, D)):
        nw = round(L / 3.3)
        qs = [(L * (i + .5) / nw, 1.1, 1.1, 1.3) for i in range(nw)]
        w.fill(0, 0, L, H0, "stone", [hole(q) for q in qs])
        for q in qs:
            w.window(*q, shutters=False)
    b.fill(0, 0, W, H0, "stone")
    quoins(m, x0, x1, z0, z1, H0)
    for w, L in ((f, W), (r, D), (b, W), (l, D)):
        w.box(-.1, H0 - .04, -.1, L + .1, H0 + .22, .14, "ground", .03)
    # Étages.
    na = round(W / 3.05)
    na += 1 - na % 2
    ax = [W * (i + .5) / na for i in range(na)]
    mid = na // 2
    for k in range(floors - 1):
        y = H0 + .22 + H * k
        top = eave if k == floors - 2 else y + H
        slot = "siding" if k == floors - 2 else "plaster"
        balc = k in (0, 2) or (floors == 3 and k == 1)
        span = range(mid - 1, mid + 2) if na < 7 or k else range(1, na - 1)
        tall = [balc and i in span for i in range(na)]
        qs = [(u, y + (.06 if tall[i] else .8), 1.15 if i != mid else 1.5, 2.05 if tall[i] else 1.4) for i, u in enumerate(ax)]
        f.fill(0, y, W, top, slot, [hole(q) for q in qs])
        for i, q in enumerate(qs):
            f.window(*q, shutters=not tall[i], bars=2 if tall[i] else 1, snow=not tall[i], box=not tall[i] and (k == 1 or i in (0, na - 1)), deco=slot == "plaster")
        if balc:
            a, c = ax[span[0]] - 1.15, ax[span[-1]] + 1.15
            f.balcony(a, c, y + .06, 1.2)
            g = max(2, round((c - a) / 2.6))
            for i in range(g):
                garland(m, f.pt(a + (c - a) * i / g, y + .92, 1.22), f.pt(a + (c - a) * (i + 1) / g, y + .92, 1.22), .18)
        for w, L in ((r, D), (l, D)):
            nw = round(L / 3.3)
            qs = [(L * (i + .5) / nw, y + .8, 1.1, 1.35) for i in range(nw)]
            w.fill(0, y, L, top, slot, [hole(q) for q in qs])
            for q in qs:
                w.window(*q, deco=slot == "plaster")
        b.fill(0, y, W, top, slot)
        for i in range(na):
            w2 = Wall(m, b.pt(0, 0, .24), b.n)
            b.box(ax[i] - .68, y + .68, 0, ax[i] + .68, y + 2.25, .05, "beam")
            w2.window(ax[i], y + .8, 1.1, 1.3, shutters=False)
        if k == floors - 2:
            for w, L in ((f, W), (r, D), (b, W), (l, D)):
                w.box(-.08, y - .12, -.1, L + .08, y + .10, .10, "beam", .025)
    for x in (x0, x1):
        for z in (z0, z1):
            m.box(V(x - .12, max(eave - H, H0), z - .12), V(x + .12, eave + .1, z + .12), "beam", .025 if FINE else 0)
    if text:
        lw = len(text) * (.62 if hotel else .40) + .8
        yy = H0 + (.30 if not hotel else H * 1 + .02)
        if hotel:
            f.box(W / 2 - lw / 2, H0 + H - .35, .02, W / 2 + lw / 2, H0 + H + .40, .16, "board", .03)
            lettres(f, text, W / 2, H0 + H - .18, .46, .17)
        else:
            f.box(W / 2 - lw / 2, H0 - .42, .02, W / 2 + lw / 2, H0 + .16, .24, "board", .03)
            lettres(f, text, W / 2, H0 - .27, .28, .25)
    # Pignons et toit : le faîtage suit la rue (repère tourné d'un quart de tour).
    pitch = 33 if D < 12.5 else 29
    gh = D / 2 * math.tan(math.radians(pitch))
    for w in (r, l):
        gable_fill(w, D, eave, gh, "siding")
        w2 = Wall(m, w.pt(0, 0, .24), w.n)
        w.box(D / 2 - .75, eave + .55, 0, D / 2 + .75, eave + 2.05, .08, "beam")
        w2.window(D / 2, eave + .7, 1.2, 1.2, shutters=False)
    m.push((0, 0, 0), 90)
    rg = roof(m, D, W, eave, pitch, side=1.15, front=1.0, back=1.0, thick=.46)
    m.pop()
    for x in (x0 + .25, x1 - .25):
        downpipe(m, x, z1, eave - .15, 1)
    t = math.tan(math.radians(pitch))
    nl = 4 if W < 17 else 5
    for i in range(nl):                                   # lucarnes à deux pans
        u = W * (i + .5) / nl
        zf = z1 - .9
        base = eave + (z1 - zf) * t - .1
        m.push((x0 + u, 0, 0))
        dw = Wall(m, (-.85, 0, zf), (0, 0, 1))
        dw.fill(0, base, 1.7, base + 1.75, "siding", [(.3, base + .5, 1.4, base + 1.55)], .15)
        dw.window(.85, base + .5, 1.1, 1.05, shutters=False, depth=.15)
        for sx, nn in ((.85, 1), (-.85, -1)):
            a, c = V(sx, base, zf), V(sx, base + 1.75, zf)
            d = V(sx, base + 1.75, zf - 1.75 / t)
            m.tri(*((a, d, c) if nn > 0 else (a, c, d)), "siding")
        tt = math.tan(math.radians(36))
        for s in (-1, 1):
            P = lambda q, zz, h=0.: V(s * q, base + 1.75 + .85 * tt - q * tt + .08 + h, zz)
            zb = zf - 3.4
            o = [P(0, zb), P(0, zf + .45), P(1.2, zf + .45), P(1.2, zb)]
            un = [P(0, zb, -.1), P(1.2, zb, -.1), P(1.2, zf + .45, -.1), P(0, zf + .45, -.1)]
            if s < 0:
                o.reverse()
                un.reverse()
            m.quad(*o, "roof")
            m.quad(*un, "beam")
            m.beam(P(-.02, zf + .45, -.05), P(1.24, zf + .45, -.05), .2, .06, "beam", up=V(0, 0, 1))
            g = [0, .1, .25, .5, .85, 1.0, 1.12, 1.2, 1.27] if FINE else [0, .85, 1.2, 1.27]
            gz = [0, .06, .16, .35, .8, 1.6, 2.6, 3.8] if FINE else [0, .12, .5, 3.8]
            hh = lambda q, k: .34 * min(math.sqrt(max(0, 1 - (1 - min((1.27 - q) / .3, 1)) ** 2)), math.sqrt(max(0, 1 - (1 - min(k / .3, 1)) ** 2)))
            m.surface(lambda i, j: P(g[i], zf + .47 - gz[j], .0 + hh(g[i], gz[j])), len(g) - 1, len(gz) - 1, "snow",
                      x=lambda i, j: hh(g[i], gz[j]), flip=s < 0)
        m.pop()
    for cx in (-.30, .28):
        chimney(m, cx * W, -1.3, eave + 1.2, rg + .8, .9, .7)
    if hotel:
        tower(m, x0 + .4, z1 - .2, 2.0, 0, eave + 1.9, 4.6)
        for s_ in (-1, 1):
            x = eu + x0 + s_ * 6.4
            m.tube([V(x, H0 + H - .3, z1 + .1), V(x, H0 + H + 1.7, z1 + 1.5)], .035, "chrome", 6)
            q = [V(x, H0 + H + .55, z1 + .70), V(x, H0 + H + 1.6, z1 + 1.43), V(x, H0 + H + .30, z1 + 2.0), V(x, H0 + H - .55, z1 + 1.2)]
            nn = [unit(V(1, .5, 0))] * 4
            m.quad(*q, "fabric_a", None, nn)
            m.quad(*q[::-1], "fabric_a", None, [-c for c in nn])
    return m


def awning(f, u, v, w, deep):
    """Store de toile rayé, avec lambrequin."""
    n = max(6, round(w / .3))
    for i in range(n):
        if not FINE:
            a, b = u - w / 2 + w * i / n, u - w / 2 + w * (i + 1) / n
            f.m.quad(f.pt(a, v - .55, deep), f.pt(b, v - .55, deep), f.pt(b, v + .30, .12), f.pt(a, v + .30, .12), "fabric_a" if i % 2 else "fabric_b")
            continue
        a, b = u - w / 2 + w * i / n, u - w / 2 + w * (i + 1) / n
        s = "fabric_a" if i % 2 else "fabric_b"
        p = [f.pt(a, v - .42, deep), f.pt(b, v - .42, deep), f.pt(b, v + .30, .12), f.pt(a, v + .30, .12)]
        f.m.quad(*p, s)
        f.m.quad(*[q - UP * .012 for q in reversed(p)], s)
        c = (a + b) / 2
        for d, rev in ((deep + .004, False), (deep - .004, True)):
            q = [f.pt(a, v - .42, d), f.pt(a, v - .58, d), f.pt(c, v - .66, d), f.pt(b, v - .58, d), f.pt(b, v - .42, d)]
            for k in ((0, 1, 2), (0, 2, 4), (2, 3, 4)):
                t = [q[j] for j in k]
                f.m.tri(*(t[::-1] if rev else t), s)
    f.snow_strip(u - w / 2 + .05, u + w / 2 - .05, v + .28, .1, .34, .10)


def commerce(seed=9, text="BOULANGERIE"):
    m = Mesh(seed)
    m.coarse = not FINE
    W, D, H0 = 8.6, 9.5, 3.4
    x0, x1, z0, z1 = -W / 2, W / 2, -D / 2, D / 2
    f, r, b, l = frames(m, x0, x1, z0, z1)
    eave = H0 + 2.75
    hole = lambda c: (c[0] - c[2] / 2, c[1], c[0] + c[2] / 2, c[1] + c[3])
    v1, v2 = (2.2, .55, 3.1, 2.15), (6.55, .55, 3.0, 2.15)
    f.fill(0, 0, W, H0, "stone", [hole(v1), hole(v2), (3.95, 0, 4.95, 2.55)], .35)
    for u, v, w, h in (v1, v2):
        f.glass(u - w / 2, v, u + w / 2, v + h, -.3 if FINE else .05, "shopglass")
        garland(m, f.pt(u - w / 2 + .05, v + h - .08, -.12), f.pt(u + w / 2 - .05, v + h - .08, -.12), .16)
        for k in range(4):
            c = u - w / 2 + w * k / 3
            f.box(c - .045, v, -.32, c + .045, v + h, -.18, "door", .01)
        f.box(u - w / 2, v + h * .74, -.32, u + w / 2, v + h * .74 + .07, -.18, "door")
        f.box(u - w / 2 - .1, v - .55, -.02, u + w / 2 + .1, v, .06, "door", .015)
        for k in range(3):
            c = u - w / 2 + w * (k + .5) / 3
            f.box(c - w / 6 + .1, v - .45, .06, c + w / 6 - .1, v - .1, .085, "door", .01)
        f.box(u - w / 2 - .12, v - .02, -.34, u + w / 2 + .12, v + .06, .16, "ground", .015)
    f.door(4.45, 0, 1.0, 2.55, .35)
    f.box(3.6, -.02, 0, 5.3, .14, .8, "ground", .03)
    f.box(.25, H0 - .62, 0, W - .25, H0 - .02, .16, "board", .025)       # enseigne
    lettres(f, text, W / 2, H0 - .47, .30, .165)
    awning(f, v1[0], 2.72, 3.4, 1.2)
    awning(f, v2[0], 2.72, 3.3, 1.2)
    for u in (.6, 4.45, W - .6):
        f.m.beam(f.pt(u, H0 + .02, .1), f.pt(u, H0 + .18, .62), .035, .035, "metal")
        c = f.pt(u, H0 + .14, .62)
        f.m.tube([c + V(0, .1, 0), c - V(0, .06, 0)], [.03, .13], "metal", 8, False)
        f.m.tube([c - V(0, .03, 0), c - V(0, .09, 0)], [.07, .05], "lamp", 6)
    for w, L in ((r, D), (l, D)):
        qs = [(2.6, 1.1, 1.0, 1.2), (6.9, 1.1, 1.0, 1.2)]
        w.fill(0, 0, L, H0, "stone", [hole(q) for q in qs])
        for q in qs:
            w.window(*q, shutters=False)
    b.fill(0, 0, W, H0, "stone")
    for w, L in ((f, W), (r, D), (b, W), (l, D)):
        w.box(-.1, H0 - .02, -.1, L + .1, H0 + .22, .10, "beam", .03)
    y = H0 + .22
    qs = [(1.7, y + .75, 1.15, 1.3), (6.9, y + .75, 1.15, 1.3), (4.3, y + .06, 1.6, 2.05)]
    f.fill(0, y, W, eave, "plaster", [hole(q) for q in qs])
    f.window(*qs[0], box=True, deco=True)
    f.window(*qs[1], box=True, deco=True)
    garland(m, f.pt(2.75, y + .92, 1.02), f.pt(5.85, y + .92, 1.02), .16)
    sign(f, 8.35, 2.45)
    wreath(f, 4.45, 1.62, .2, -.24)
    f.window(*qs[2], bars=2, snow=False)
    f.balcony(2.7, 5.9, y + .06, 1.0)
    for w, L in ((r, D), (l, D)):
        qs = [(2.6, y + .75, 1.1, 1.25), (6.9, y + .75, 1.1, 1.25)]
        w.fill(0, y, L, eave, "plaster", [hole(q) for q in qs])
        for q in qs:
            w.window(*q)
    b.fill(0, y, W, eave, "plaster")
    pitch = 34
    gh = W / 2 * math.tan(math.radians(pitch))
    for w in (f, b):
        gable_fill(w, W, eave, gh, "siding")
        w.box(-.05, eave - .1, -.05, W + .05, eave + .12, .09, "beam", .02)
    # Colombage et œil du pignon.
    f.box(W / 2 - .75, eave + .5, 0, W / 2 + .75, eave + 1.95, .08, "beam")
    Wall(m, f.pt(0, 0, .24), f.n).window(W / 2, eave + .62, 1.2, 1.15, shutters=False)
    for u in (.2, W - .2):
        f.box(u - .11, y, 0, u + .11, eave, .07, "beam", .015)
    # Étal : caisses, ardoise, tonneau à sapin.
    m.push(f.pt(7.5, 0, .75), 8)
    for i in range(3):
        m.box(V(-.75 + i * .52, .32, -.2), V(-.29 + i * .52, .56, .2), "rail", .01)
        for k in range(8):
            m.tube([V(-.68 + i * .52 + (k % 4) * .11, .5, -.1 + (k // 4) * .2), V(-.62 + i * .52 + (k % 4) * .11, .66, -.05 + (k // 4) * .16)], [.05, .035], "pastry" if False else "door", 5)
    m.box(V(-.8, 0, -.22), V(.8, .32, .22), "beam", .02)
    m.pop()
    m.push(f.pt(3.2, 0, 1.1), -18)
    m.beam(V(0, 0, .16), V(0, .95, 0), .55, .04, "tyre", up=V(0, 0, 1))
    m.beam(V(0, 0, -.16), V(0, .95, 0), .55, .04, "rail", up=V(0, 0, 1))
    m.pop()
    rg = roof(m, W, D, eave, pitch, side=.95, front=1.15, back=.6)
    chimney(m, -1.8, -1.0, eave + 1.2, rg + .7)
    return m


def lettres(f, text, u, v, size, d):
    """Lettres en relief tirées de la police du jeu (Caladea)."""
    import os
    import bpy
    if not FINE:
        return
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cu = bpy.data.curves.new("t", "FONT")
    cu.body = text
    cu.font = bpy.data.fonts.load(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../ui/theme/fonts/Caladea-Bold.ttf"))
    cu.size, cu.extrude, cu.align_x, cu.resolution_u, cu.space_character = size * 1.45, .02, "CENTER", 2, 1.12
    ob = bpy.data.objects.new("t", cu)
    bpy.context.scene.collection.objects.link(ob)
    me = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    me.calc_loop_triangles()
    for t in me.loop_triangles:
        if t.normal.z < -.5:
            continue
        f.m.tri(*[f.pt(u + me.vertices[i].co.x, v + me.vertices[i].co.y, d + .02 + me.vertices[i].co.z) for i in t.vertices], "letters")
