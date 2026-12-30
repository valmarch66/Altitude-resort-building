"""Le casino du village (sim/casino.gd) : Belle Époque alpine. Façade claire à arcades, comble brisé d'ardoise, dôme central à lanternon,
deux clochetons, marquise de verre et jardin d'hiver éclairé. Façade principale vers +z, origine au sol, parvis compris."""
import math

import numpy as np

import batiments as B
from batiments import Wall, frames, lettres, quoins, snow_cap
from kit import UP, V, unit
from publics import disque, marches, mobilier, mur, neuf, parvis, tour


def arc(w, u, v, r, slot="shopglass"):
    """Imposte cintrée : archivolte claire, trois vitrages rayonnants, clé."""
    disque(w, u, v, .03, r + .20, "ground", r - .01, 0, math.pi, 12)
    disque(w, u, v, .025, r, "frame", 0, 0, math.pi, 12)
    for i in range(3):
        disque(w, u, v, .04, r - .07, slot, .10, math.pi * i / 3 + .06, math.pi * (i + 1) / 3 - .06, 4)
    w.box(u - .12, v + r + .02, 0, u + .12, v + r + .34, .09, "ground")


def vitre(m, a, b, c, d, slot="shopglass", x=-1.):
    """Panneau de verre quelconque (coordonnées en mètres, tirage de la pièce)."""
    w, h = float(np.linalg.norm(b - a)), float(np.linalg.norm(d - a))
    m.quad(a, b, c, d, slot, [(0, 0), (w, 0), (w, h), (0, h)], None, float(m.rng.random()) if x < 0 else x)


def bande(w, u0, v0, u1, v1, d, slot="ground"):
    """Bandeau ou pilastre en relief, découpé pour que l'ombre cuite aux sommets reste locale."""
    st = 1.3 if B.FINE else 6
    p = lambda u, v, k: w.pt(u, v, k)
    g = w.m.grid
    g(p(u0, v0, d), p(u1, v0, d), p(u1, v1, d), p(u0, v1, d), slot, st)
    g(p(u0, v1, d), p(u1, v1, d), p(u1, v1, 0), p(u0, v1, 0), slot, st)
    g(p(u0, v0, 0), p(u1, v0, 0), p(u1, v0, d), p(u0, v0, d), slot, st)
    g(p(u0, v0, 0), p(u0, v0, d), p(u0, v1, d), p(u0, v1, 0), slot, st)
    g(p(u1, v0, d), p(u1, v0, 0), p(u1, v1, 0), p(u1, v1, d), slot, st)


def ampoules(m, pts, r=.075):
    """Petites lampes en ligne (huit facettes chacune)."""
    for c in pts if B.FINE else ():
        e = [V(r, 0, 0), V(0, 0, -r), V(-r, 0, 0), V(0, 0, r)]
        for i in range(4):
            a, b = c + e[i], c + e[(i + 1) % 4]
            m.tri(a, b, c + UP * r, "lamp")
            m.tri(b, a, c - UP * r, "lamp")


def corniche(m, x0, x1, z0, z1, y, d=.42, h=.42, neige=True):
    """Corniche à deux ressauts sur les quatre faces, liseré de neige au bord."""
    m.box(V(x0 - d * .45, y - h, z0 - d * .45), V(x1 + d * .45, y - h * .45, z1 + d * .45), "ground", 0, ((1, 1),))
    m.box(V(x0 - d, y - h * .45, z0 - d), V(x1 + d, y + .04, z1 + d), "ground", .03 if B.FINE else 0)
    if B.FINE:                                                # modillons sous la corniche, en façade
        n = int((x1 - x0) / .85)
        for i in range(n + 1):
            x = x0 + (x1 - x0) * i / n
            m.box(V(x - .07, y - h - .16, z1), V(x + .07, y - h * .45, z1 + d * .8), "ground", 0, ((1, 1), (2, -1)))
    if neige:
        e = .30
        for a, b in ((V(x0 - d, 0, z1 + d), V(x1 + d, 0, z1 + d)), (V(x1 + d, 0, z1 + d), V(x1 + d, 0, z0 - d)), (V(x1 + d, 0, z0 - d), V(x0 - d, 0, z0 - d)), (V(x0 - d, 0, z0 - d), V(x0 - d, 0, z1 + d))):
            t = unit(b - a)
            inn = np.cross(UP, t)
            n = max(2, int(np.linalg.norm(b - a) / 1.3)) if B.FINE else 2
            r = m.rng.random(n + 1)
            m.surface(lambda i, j: a + (b - a) * i / n + inn * (e + .2) * j / 3 + UP * (y + .02 + (.16 + .07 * r[i]) * [.05, .85, 1, .9][j]), n, 3, "snow", x=lambda i, j: .2)


def brisis(m, x0, x1, z0, z1, y, h, d, neige=.40):
    """Comble brisé : quatre pans d'ardoise raides, terrasson sous une neige épaisse."""
    P = [(V(x0, y, z1), V(x1, y, z1), V(x1 - d, y + h, z1 - d), V(x0 + d, y + h, z1 - d)), (V(x1, y, z1), V(x1, y, z0), V(x1 - d, y + h, z0 + d), V(x1 - d, y + h, z1 - d)),
         (V(x1, y, z0), V(x0, y, z0), V(x0 + d, y + h, z0 + d), V(x1 - d, y + h, z0 + d)), (V(x0, y, z0), V(x0, y, z1), V(x0 + d, y + h, z1 - d), V(x0 + d, y + h, z0 + d))]
    for a, b, c, e in P:
        m.grid(a, b, c, e, "roof", 1.6 if B.FINE else 4)
        m.beam(b, c, .13, .13, "metal", up=unit(c - b + V(1, 0, 0)))
    m.box(V(x0 + d - .12, y + h - .06, z0 + d - .12), V(x1 - d + .12, y + h + .14, z1 - d + .12), "ground", .03 if B.FINE else 0)
    # Neige du terrasson : bords ronds, dessus doucement bombé, débord irrégulier.
    a0, a1, b0, b1 = x0 + d - .22, x1 - d + .22, z0 + d - .22, z1 - d + .22
    nx, nz = (int((a1 - a0) / 1.1), int((b1 - b0) / 1.1)) if B.FINE else (4, 4)
    g = lambda k, n: .5 - .5 * math.cos(math.pi * k / n)
    q = lambda t, l: math.sqrt(max(0., 1 - (1 - min(min(t, 1 - t) * l / .5, 1)) ** 2))
    f = lambda i, j: neige * min(q(g(i, nx), a1 - a0), q(g(j, nz), b1 - b0)) * (.9 + .12 * math.sin(i * 1.7 + j * .8))
    m.surface(lambda i, j: V(a0 + (a1 - a0) * g(i, nx), y + h + .13 + f(i, j), b0 + (b1 - b0) * g(j, nz)), nx, nz, "snow", x=lambda i, j: .3, flip=True)


def oeil(m, x, y, z):
    """Lucarne ronde du comble, coiffée de neige."""
    w = Wall(m, (x, y, z), (0, 0, 1))
    m.box(V(x - .52, y - .62, z - 1.1), V(x + .52, y + .42, z - .02), "ground", 0, ((1, -1), (2, -1)))
    disque(w, 0, 0, .02, .50, "ground", .34, n=12)
    disque(w, 0, 0, .0, .36, "glass", n=10)
    w.box(-.36, -.02, .0, .36, .02, .05, "frame")
    w.box(-.02, -.36, .0, .02, .36, .05, "frame")
    snow_cap(m, V(x, y + .42, z - .5), .62, .62, .26, 3)


def epi(m, x, z, y, h=1.1):
    tour(m, x, z, [(y, .07), (y + h * .25, .05), (y + h * .30, .13), (y + h * .42, .16), (y + h * .54, .10), (y + h, .01)], "chrome", 8)


def lanternon(m, x, z, y, r, h, n=6, k_=10):
    """Lanternon ajouré : lumière chaude entre les colonnettes, petite coupole d'ardoise enneigée, épi doré."""
    tour(m, x, z, [(y - .25, r * 1.18), (y, r * 1.18), (y + .02, r * .7)], "ground", k_)
    tour(m, x, z, [(y, r * .62), (y + h, r * .62)], "lamp", 8)
    for k in range(n):
        t = math.tau * (k + .5) / n
        c = V(x + math.cos(t) * r * .92, y, z + math.sin(t) * r * .92)
        m.box(c - V(.07, 0, .07), c + V(.07, h, .07), "frame")
    tour(m, x, z, [(y + h - .05, r * .9), (y + h, r * 1.25), (y + h + .14, r * 1.25), (y + h + .15, r * 1.05)], "ground", k_)
    tour(m, x, z, [(y + h + .12, r * 1.12), (y + h + r * .55, r * .98), (y + h + r * .95, r * .62), (y + h + r * 1.15, r * .12)], "roof", k_)
    tour(m, x, z, [(y + h + r * .42, r * 1.08), (y + h + r * .60, r * 1.07), (y + h + r * 1.0, r * .72), (y + h + r * 1.26, r * .10), (y + h + r * 1.27, 0)], "snow", k_)
    epi(m, x, z, y + h + r * 1.2, r * 1.5)


def dome(m, x, z, y, r):
    """Tambour à œils-de-bœuf, coupole nervurée, calotte de neige qui laisse voir l'ardoise au bas."""
    n = 20
    tour(m, x, z, [(y - .3, r * 1.04), (y + .12, r * 1.04), (y + .13, r * .97)], "ground", n)
    tour(m, x, z, [(y + .1, r * .96), (y + 1.55, r * .96)], "plaster", n)
    for k in range(8):
        t = math.tau * (k + .5) / 8
        d = V(math.sin(t), 0, math.cos(t))
        w = Wall(m, V(x, y + .86, z) + d * r * .965, d)
        disque(w, 0, 0, .05, .52, "ground", .34, n=10)
        disque(w, 0, 0, .04, .36, "glass", n=8)
        if B.FINE:
            t2 = math.tau * k / 8
            d2 = V(math.sin(t2), 0, math.cos(t2))
            w2 = Wall(m, V(x, y + .1, z) + d2 * r * .95, d2)
            w2.box(-.16, 0, 0, .16, 1.46, .16, "ground")
    y1 = y + 1.55
    tour(m, x, z, [(y1 - .02, r * .96), (y1 + .10, r * 1.12), (y1 + .26, r * 1.12), (y1 + .28, r)], "ground", n)
    H = r * 1.10
    prof = lambda t, k=1.: (y1 + .24 + H * math.sin(t), r * 1.03 * math.cos(t) * k)
    ts = np.linspace(0, math.radians(76), 6 if B.FINE else 4)
    tour(m, x, z, [prof(t) for t in ts], "roof", n)
    for k in range(8 if B.FINE else 0):                        # nervures dorées
        t2 = math.tau * k / 8
        pts = [V(x + math.cos(t2) * prof(t)[1] * 1.012, prof(t)[0], z + math.sin(t2) * prof(t)[1] * 1.012) for t in ts]
        for a, b in zip(pts, pts[1:]):
            m.beam(a, b, .10, .07, "chrome", up=V(math.cos(t2), .4, math.sin(t2)))
    nn = 26 if B.FINE else 12                                  # calotte : le bord ondule, l'épaisseur s'amincit
    lo = [math.radians(40 + 7 * math.sin(3 * math.tau * i / nn + 1) + 5 * math.sin(5 * math.tau * i / nn)) for i in range(nn)]
    lo.append(lo[0])
    m2 = 5 if B.FINE else 3

    def cal(i, j):
        t = lo[i] + (math.radians(80) - lo[i]) * j / m2
        th = .20 * math.sqrt(max(0., 1 - (1 - min(j / 1.5, 1)) ** 2)) + .02
        yy, rr = prof(t)
        a = -math.tau * i / nn
        return V(x + math.cos(a) * (rr + th * math.cos(t)), yy + th * math.sin(t), z + math.sin(a) * (rr + th * math.cos(t)))
    m.surface(cal, nn, m2, "snow", x=lambda i, j: .25)
    lanternon(m, x, z, y1 + .24 + H * .97, r * .30, 1.15)


def balustrade(m, a, b, y, h=.78):
    """Balustres de pierre et main courante enneigée."""
    d = b - a
    L = np.linalg.norm(d)
    for v, t in ((.07, .12), (h, .11)):
        m.beam(a + UP * (y + v), b + UP * (y + v), .24, t, "ground")
    if B.FINE:
        n = int(L / .46)
        for i in range(n):
            c = a + d * (i + .5) / n
            m.box(c + V(-.075, y + .1, -.075), c + V(.075, y + h, .075), "ground", 0, ((1, 1), (1, -1)))
        m.beam(a + UP * (y + h + .10), b + UP * (y + h + .10), .24, .10, "snow")
    for c in (a, b):
        m.box(c + V(-.17, y, -.17), c + V(.17, y + h + .14, .17), "ground")
        snow_cap(m, c + UP * (y + h + .13), .19, .19, .15, 4)


def marquise(m, x, z, y, w, deep):
    """Marquise de fer et de verre en éventail, bordée de petites lampes, tenue par deux tirants."""
    n = 8 if B.FINE else 4
    R = lambda i, k: V(x - w / 2 * math.cos(math.pi * i / n) * (k + (1 - k) * .55), 0, z + deep * k * math.sin(math.pi * i / n) ** .72)
    for i in range(n):
        a, b = R(i, 1.) + UP * y, R(i + 1, 1.) + UP * y
        c, d = R(i + 1, 0.) + UP * (y + .55), R(i, 0.) + UP * (y + .55)
        vitre(m, a, b, c, d, "glass")
        vitre(m, d, c, b, a, "shopglass")
        m.beam(d, a, .05, .07, "metal")
        m.beam(a, b, .06, .20, "metal")
        if B.FINE:                                             # frise dorée, lampes, neige au bord du verre
            m.beam(a - UP * .13, b - UP * .13, .03, .07, "chrome")
            for k in (.25, .75):
                q = a + (b - a) * k - UP * .20
                m.tube([q + UP * .06, q, q - UP * .06], [.01, .055, .01], "lamp", 4, False)
    m.beam(R(n, 1.) + UP * y, R(n, 0.) + UP * (y + .55), .05, .07, "metal")
    m.surface(lambda i, j: (R(i, .12) * (1 - j / 3) + R(i, .80) * j / 3) + UP * (y + .55 - .55 * (.12 + .68 * j / 3) + [.02, .15, .14, .01][j]), n, 3, "snow", x=lambda i, j: .2, flip=True)
    for s in (-1, 1):
        m.beam(V(x + s * w * .30, y + 1.9, z), V(x + s * w * .30, y + .06, z + deep * .78), .045, .045, "metal")


def jardin(m, x0, x1, z0, z1):
    """Jardin d'hiver : soubassement de pierre, parois et voûte de verre sur nervures blanches, neige au faîte."""
    W, L, h, f = x1 - x0, z1 - z0, 3.1, 1.75
    xc = (x0 + x1) / 2
    m.box(V(x0, 0, z0), V(x1, .62, z1), "ground", .03 if B.FINE else 0)
    ws = frames(m, x0 + .08, x1 - .08, z0 + .08, z1 - .08)
    for w, l, nb in ((ws[0], W - .16, 5), (ws[1], L - .16, 6), (ws[2], W - .16, 5)):
        for i in range(2 if l > 5 else 1):
            k = 2 if l > 5 else 1
            w.glass(l * i / k, .62, l * (i + 1) / k, h, 0, "shopglass")
        for i in range(nb + 1):
            u = l * i / nb
            w.box(u - .05, .62, -.04, u + .05, h, .08, "frame")
        w.box(0, 2.25, 0, l, 2.33, .06, "frame")
        w.box(-.12, h - .06, -.1, l + .12, h + .16, .16, "ground")
    n = 8 if B.FINE else 4
    A = lambda i, z: V(xc - math.cos(math.pi * i / n) * W / 2, h + .12 + f * math.sin(math.pi * i / n), z)
    nz = 5 if B.FINE else 1
    for i in range(n):
        for j in range(nz):
            za, zb = z1 - L * j / nz, z1 - L * (j + 1) / nz
            vitre(m, A(i, zb), A(i, za), A(i + 1, za), A(i + 1, zb))
    for j in range(nz + 1):
        z = z1 - L * j / nz
        for i in range(n):
            m.beam(A(i, z), A(i + 1, z), .10, .10, "frame", up=V(0, 0, 1))
    for i in (2, 4, 6) if B.FINE else ():
        m.beam(A(i, z0), A(i, z1), .05, .07, "frame")
    for z, s in ((z1, 1), (z0, -1)):                           # tympans vitrés en éventail
        c = V(xc, h + .12, z)
        for i in range(n):
            p = (A(i, z), A(i + 1, z)) if s < 0 else (A(i + 1, z), A(i, z))
            m.tri(c, *p, "shopglass", [(1.2, .6), (.4, 1.9), (2.0, 1.9)], None, float(m.rng.random()))
            if B.FINE and i % 2 == 0:
                m.beam(c + V(0, 0, s * .03), A(i, z) + V(0, 0, s * .03), .05, .05, "frame", up=V(0, 0, 1))
    m.surface(lambda i, j: V(xc + (-1 + 2 * i / 6) * W * .30, h + .12 + f * math.sqrt(1 - ((-1 + 2 * i / 6) * .60) ** 2) + .02 + .17 * math.sqrt(max(0., 1 - abs(-1 + 2 * i / 6) ** 3)) * (0 if j in (0, 8) else 1),
                               z1 + .06 - (L + .12) * j / 8), 6, 8, "snow", x=lambda i, j: .2)
    for k, (x, z) in enumerate(((x0 + 1.2, z1 - 1.4), (x1 - 1.3, z1 - 2.8), (x0 + 1.4, z0 + 2.0))) if B.FINE else ():      # palmiers en pot
        m.box(V(x - .25, .62, z - .25), V(x + .25, 1.05, z + .25), "door", .02)
        for a in range(7):
            t = a * .9 + k
            p, q = V(x, 1.75, z), V(x + math.cos(t) * .75, 2.15, z + math.sin(t) * .75)
            for o in (((p, q, p + UP * .28)), ((p + UP * .28, q, p))):
                m.tri(*o, "foliage", [(0, 0)] * 3)
        m.box(V(x - .05, 1.05, z - .05), V(x + .05, 1.85, z + .05), "bark")


def casino():
    m = neuf(81)
    X = -2.0                                                   # axe de la grande façade
    parvis(m, 11.0, 9.4, [(X - 2.6, X + 2.6, 2.9, 9.4)])
    x0, x1, z0, z1 = X - 7.7, X + 7.7, -7.2, 1.2
    W, L = x1 - x0, z1 - z0
    H1, H2 = 4.5, 3.1
    ws = frames(m, x0, x1, z0, z1)
    ax = (1.45, 3.75, W - 3.75, W - 1.45)
    big = [("s", u, .75, 1.45, 2.35, 2) for u in ax]
    haut = [("w", u, .75, 1.2, 1.75, {"bars": 1, "deco": False}) for u in ax]
    side = (1.8, 4.2, 6.6)
    mur(ws[0], W, 0, H1, "plaster", big)
    mur(ws[0], W, H1, H1 + H2, "plaster", haut)
    simple = {"bars": 1, "snow": False, "deco": False}
    fin = B.FINE
    for w, l, us in ((ws[1], L, (6.6,)), (ws[3], L, side), (ws[2], W, (2, 5.8, 9.6, 13.4))):
        B.fine(fin and w is not ws[2])                          # l'arrière reste simple
        mur(w, l, 0, H1, "plaster", [("w", u, 1.1, 1.25, 2.2, simple) for u in us])
        mur(w, l, H1, H1 + H2, "plaster", [("w", u, .75, 1.15, 1.7, simple) for u in (side if l == L else us)])
    B.fine(fin)
    f = ws[0]
    for u in ax:                                               # arcades et clés
        arc(f, u, 3.12, .72, "shopglass")
    for w, l in ((ws[0], W), (ws[1], L), (ws[2], W), (ws[3], L)):
        bande(w, -.06, 0, l + .06, .55, .10, "stone")
        bande(w, -.08, H1 - .13, l + .08, H1 + .13, .14, "ground")
    for i, u in enumerate((.32, 2.6, 4.88, W - 4.88, W - 2.6, W - .32)):      # pilastres de la grande façade
        bande(f, u - .20, .55, u + .20, H1 - .13, .12, "ground")
        bande(f, u - .17, H1 + .13, u + .17, H1 + H2 - .4, .10, "ground")
        bande(f, u - .26, H1 - .42, u + .26, H1 - .13, .19, "ground")
    for u in (2.6, W - 2.6):
        f.lantern(u, 2.45, .10)
    y = H1 + H2
    corniche(m, x0, x1, z0, z1, y)
    brisis(m, x0 + .1, x1 - .1, z0 + .1, z1 - .1, y + .02, 2.3, 1.05)
    for u in (1.6, 3.8, W - 3.8, W - 1.6):
        oeil(m, x0 + u, y + 1.1, z1 - .28)
    for s in (-1, 1):                                          # clochetons des deux ailes
        lanternon(m, X + s * 5.3, (z0 + z1) / 2, y + 2.75, .72, 1.05, 6, 8)
    ampoules(m, [f.pt(u, y - .52, .30) for u in np.arange(.4, W, .95) if not W / 2 - 3.3 < u < W / 2 + 3.3])
    # Avant-corps : porche à trois baies, étage d'honneur, enseigne, terrasse à balustres sous le dôme.
    A, zc = 6.4, z1 + 1.7
    vs = frames(m, X - A / 2, X + A / 2, z1 - 3.4, zc)
    g = vs[0]
    mur(g, A, 0, H1, "plaster", [("s", 1.15, .55, 1.1, 2.55, 1), ("d", A / 2, 1.9, 2.95), ("s", A - 1.15, .55, 1.1, 2.55, 1)])
    mur(g, A, H1, H1 + H2 + .7, "plaster", [("w", u, .45, 1.25, 2.2, {"bars": 1, "snow": False, "deco": False}) for u in (1.25, A / 2, A - 1.25)])
    for w in (vs[1], vs[3]):
        for h0, h1 in ((0, H1), (H1, H1 + H2 + .7)):
            mur(w, 3.4, h0, h1, "plaster", [("w", .85 if w is vs[1] else 2.55, 1.0, .75, 2.0, {"panes": 1, **simple})])
    for u in (1.15, A - 1.15):
        arc(g, u, 3.12, .55, "shopglass")
    arc(g, A / 2, 2.98, .95, "shopglass")
    for w, l in ((g, A), (vs[1], 3.4), (vs[3], 3.4)):
        bande(w, -.06, 0, l + .06, .45, .11, "stone")
        bande(w, -.08, H1 - .13, l + .08, H1 + .13, .15, "ground")
    for u in (.24, 2.02, A - 2.02, A - .24):
        bande(g, u - .18, .45, u + .18, H1 - .13, .15, "ground")
        bande(g, u - .16, H1 + .13, u + .16, H1 + H2 - .05, .13, "ground")
        bande(g, u - .24, H1 + H2 - .30, u + .24, H1 + H2 - .02, .20, "ground")
    m.box(V(X - A / 2 + .4, H1 - .02, zc), V(X + A / 2 - .4, H1 + .14, zc + .95), "ground")          # balcon d'honneur
    balustrade(m, V(X - A / 2 + .55, 0, zc + .82), V(X + A / 2 - .55, 0, zc + .82), H1 + .12, .72)
    y2 = H1 + H2 + .7
    g.box(.55, y2 - .62, 0, A - .55, y2 - .02, .16, "door", .02)          # bandeau de l'enseigne
    lettres(g, "CASINO", A / 2, y2 - .50, .40, .17)
    bx0, bx1, bz0, bz1 = X - A / 2, X + A / 2, z1 - 3.4, zc
    y3 = y2 + .42
    corniche(m, bx0, bx1, bz0, bz1, y3, .38, .40, False)
    m.box(V(bx0, y3, bz0), V(bx1, y3 + .10, bz1), "snow")
    q = [V(bx0 - .1, 0, bz1 + .1), V(bx1 + .1, 0, bz1 + .1), V(bx1 + .1, 0, bz0), V(bx0 - .1, 0, bz0)]
    balustrade(m, q[0], q[1], y3)
    balustrade(m, q[1], q[2], y3)
    balustrade(m, q[3], q[0], y3)
    dome(m, X, zc - 2.75, y3 + .35, 2.45)
    ampoules(m, [V(X + math.cos(t) * 2.5, y3 + .62, zc - 2.75 + math.sin(t) * 2.5) for t in np.linspace(0, math.tau, 17)[:-1]])
    # Entrée : marches, tapis rouge, marquise, lanternes et sapins.
    marches(m, X - 1.7, X + 1.7, zc, 2, .22, .42)
    m.box(V(X - .8, .02, zc), V(X + .8, .47, zc + .06), "fabric_a")
    m.box(V(X - .8, .43, zc), V(X + .8, .47, zc + .44), "fabric_a")
    m.box(V(X - .8, .20, zc + .40), V(X + .8, .25, zc + .87), "fabric_a")
    m.box(V(X - .8, .03, zc + .82), V(X + .8, .09, zc + 5.4), "fabric_a")
    marquise(m, X, zc, 3.62, 5.0, 2.5)
    for s in (-1, 1):
        g.lantern(A / 2 + s * 2.02, 2.35, .15)
        for k in (1.4, 3.2):                                   # potelets dorés et cordon
            c = V(X + s * 1.15, .05, zc + 1.0 + k)
            tour(m, c[0], c[2], [(.05, .16), (.10, .16), (.12, .035), (.92, .035), (.95, .07), (1.02, .06), (1.05, 0)], "chrome", 8)
        a, b = V(X + s * 1.15, .88, zc + 2.4), V(X + s * 1.15, .88, zc + 4.2)
        m.tube([a + (b - a) * t - UP * .22 * 4 * t * (1 - t) for t in (0, .2, .4, .6, .8, 1)], .035, "fabric_a", 6, False)
    jardin(m, x1 + .02, 10.5, -6.0, .6)
    mobilier(m, [], [(X - 3.4, 7.6), (X + 3.4, 7.6)])
    return m


CASINO = {"casino": casino}
