"""Remontées mécaniques et engins de piste, seconde génération : gares à coque vitrée et bois, pylônes complets, sièges capitonnés,
passagers à l'échelle, dameuse, enneigeurs, motoneige. Formes inventées pour le jeu : aucun constructeur ni marque reproduits.
Câble à H au-dessus du quai, demi-écart G ; +z vers la ligne ; côté montée = +x."""
import math

import numpy as np

import skieurs as S
from batiments import snow_cap
from kit import UP, V, Mesh, unit

LITE = False
G, H = 2.6, 4.45
X, Z = V(1, 0, 0), V(0, 0, 1)
smooth = lambda a, b, t: (lambda q: q * q * (3 - 2 * q))(min(1., max(0., (t - a) / (b - a))))
lerp = lambda a, b, t: a + (b - a) * t
k_ = lambda full, lite: lite if LITE else full


# ------------------------------------------------------------------------------------------------ sièges
def assis(m, at, slots, seed):
    """Passager : cuisses à plat, jambes pendantes, skis légèrement ouverts, bâtons tenus sur les genoux."""
    a, b, c = slots
    r = np.random.default_rng(seed)
    hip = at + V(0, .13, -.10)
    twist = float(r.uniform(-.35, .35))
    for s in (-1, 1):
        h = hip + V(s * .10, 0, .02)
        knee = hip + V(s * .125, .03, .45)
        ank = knee + V(s * .015, -.40, .07 + float(r.uniform(-.05, .05)))
        yaw = s * .05 + float(r.uniform(-.05, .05))
        ft = ank - V(0, .125, 0) + V(0, 0, .04)
        fw, side, nrm, lift = S.lame(m, ft, yaw, 0, 1.62, .040, .060, "fabric_a")
        S.chaussure(m, ank, fw, side, nrm, "tyre")
        S.membre(m, h, knee, ank + V(0, .17, .02), [.115, .110, .092, .086, .086, .092], b)
    sh = hip + V(0, .47, -.02)
    up, f, s_, T = S.buste(m, hip, sh, unit(V(math.sin(twist), 0, math.cos(twist))), (a, b, c))
    for s in (-1, 1):
        q = T(.90) + s_ * .180 * s
        el = q + V(s * .05, -.25, .06)
        ha = el + V(-s * .07, -.03, .25)
        S.bras(m, q - s_ * s * .03, el, ha, a)
        if s > 0:
            m.beam(ha + V(-.30, .02, .05), ha + V(.55, -.10, .12), .020, .020, "chrome")
            m.beam(ha + V(-.28, .0, .09), ha + V(.56, -.06, .06), .020, .020, "chrome")


def siege(places, full, bulle=False, seed=7):
    """Siège à suspente en crosse, coussins capitonnés un par un, appuie-tête, garde-corps relevé à vide, bulle fumée au débrayable."""
    m = Mesh(seed)
    S.LITE = LITE
    pas = .56
    w = pas * places / 2 + .07
    ys = -3.40
    # Pince et suspente : la crosse passe derrière le dossier, le câble reste à l'aplomb des passagers.
    m.box(V(-.09, -.12, -.26), V(.09, .10, .26), "metal", .03)
    m.box(V(-.12, -.05, -.10), V(.12, .14, .10), "chrome", .03)
    cr = [V(0, -.02, 0), V(.24, .02, 0), V(.37, -.16, -.01), V(.37, -.80, -.08), V(.31, -1.22, -.26), V(.14, -1.66, -.54), V(0, -2.05, -.71), V(0, -2.72, -.70)]
    m.tube(cr, [.055, .055, .058, .060, .064, .064, .060, .058], "chrome", k_(10, 6))
    # Cadre : traverse haute, montants courbes, patins.
    top = -2.42
    m.tube([V(-w, top, -.62), V(-w * .5, top + .05, -.70), V(0, top + .06, -.73), V(w * .5, top + .05, -.70), V(w, top, -.62)], .042, "chrome", k_(8, 5))
    m.beam(V(-w, ys - .02, -.44), V(w, ys - .02, -.44), .07, .07, "metal")
    m.beam(V(-w, ys - .06, .10), V(w, ys - .06, .10), .05, .05, "metal")
    for s in (-1, 1):
        m.tube([V(s * w, top, -.62), V(s * (w + .02), top - .45, -.60), V(s * (w + .02), ys - .02, -.44), V(s * (w + .01), ys - .07, .02), V(s * w, ys - .06, .30)], .036, "chrome", k_(8, 5))
        m.tube([V(s * w, -2.98, -.52), V(s * (w + .03), -2.98, -.10), V(s * (w + .02), -3.02, .16)], .030, "chrome", k_(7, 4))
    # Coussins : cuir sombre, surpiqûre claire, appuie-tête et dossier teintés.
    for k in range(places):
        x = (k - (places - 1) / 2) * pas
        hw = pas / 2 - .018
        m.box(V(x - hw, ys - .05, -.40), V(x + hw, ys + .085, .17), "tyre", k_(.045, .0))
        m.box(V(x - hw, ys + .02, .10), V(x + hw, ys + .10, .22), "tyre", k_(.035, .0))
        d = unit(V(0, 1, -.16))
        c = V(x, ys + .42, -.50)
        m.obox(c, (X, d, np.cross(X, d)), (hw, .34, .055), "tyre", k_(.045, .0))
        m.obox(c + d * .415, (X, d, np.cross(X, d)), (hw * .72, .095, .050), "paint", k_(.035, .0))
        if not LITE:
            m.obox(c - d * .02 + V(0, 0, .058), (X, d, np.cross(X, d)), (hw * .62, .010, .004), "chrome")
            m.obox(c + d * .16 + V(0, .0, .040), (X, d, np.cross(X, d)), (hw * .62, .008, .006), "chrome")
    m.box(V(-w + .03, ys + .06, -.60), V(w - .03, ys + .74, -.555), "paint", k_(.02, 0.))       # coque arrière laquée
    # Garde-corps et repose-skis : baissés avec des passagers, relevés à vide.
    if full:
        A, B = V(0, -2.95, -.40), V(0, -2.99, .46)
        foot = V(0, ys - .56, .50)
    else:
        A, B = V(0, -2.55, -.62), V(0, -1.92, -.16)
        foot = V(0, -1.62, .30)
    for s in (-1, 1):
        o = V(s * (w - .03), 0, 0)
        m.tube([A + o, (A + B) / 2 + o + V(0, .06, 0), B + o], .024, "chrome", k_(7, 4))
    m.tube([B - V(w - .03, 0, 0), B + V(w - .03, 0, 0)], .030, "chrome", k_(8, 4))
    for k in range((places + 1) // 2):
        x = (k - ((places + 1) // 2 - 1) / 2) * pas * 2
        m.beam(B + V(x, 0, 0), foot + V(x, 0, 0), .030, .030, "chrome")
        m.beam(foot + V(x - .30, 0, 0), foot + V(x + .30, 0, 0), .05, .035, "tyre")
    if bulle:                                        # bulle fumée, ouverte au-dessus des têtes
        n, q = k_(12, 5), k_(8, 4)
        piv = V(0, -2.62, -.55)

        def f(i, j):
            u = -1 + 2 * i / n
            a = lerp(1.02, 2.35, j / q)
            r = 1.02 - .10 * u * u
            return piv + V(u * (w + .07), math.sin(a) * r * (1 - .10 * u ** 4), math.cos(a) * r * 1.05 * (1 - .06 * u ** 4) - .10)
        slot = lambda i, j: "metal" if i in (0, n - 1) and not LITE or j in (0, q - 1) and not LITE else "carglass"
        m.surface(f, n, q, slot, flip=False)
        m.surface(lambda i, j: f(i, j) - unit(f(i, j) - piv) * .015, n, q, slot, flip=True)
        for s in (-1, 1):
            m.beam(piv + V(s * (w + .05), 0, 0), f(0 if s < 0 else n, q // 2), .035, .035, "metal")
    if full:
        looks = [("coat", "trousers", "fabric_a"), ("shutter", "tyre", "fabric_b"), ("fabric_b", "door", "shutter"), ("door", "trousers", "coat")]
        for k in range(places):
            if places > 2 and k == 3 and full == 1:
                continue
            assis(m, V((k - (places - 1) / 2) * pas, ys + .02, -.16), looks[k % 4], seed + k)
    S.LITE = False
    return m


# ------------------------------------------------------------------------------------------------ pylônes
def pylone_mat(seed=9):
    """Fût tubulaire galvanisé de hauteur 1 (étiré par le jeu)."""
    m = Mesh(seed)
    n = k_(18, 9)
    m.tube([V(0, -.04, 0), V(0, .33, 0), V(0, .34, 0), V(0, .67, 0), V(0, .68, 0), V(0, 1, 0)], [.50, .44, .42, .37, .355, .30], "chrome", n)
    for s in (-1, 1):                                # échelle à crinoline, réduite à ses montants et barreaux
        m.beam(V(s * .17, .10, -.62), V(s * .17, 1, -.50), .035, .0010 if False else .035, "metal")
    for i in range(k_(14, 6)):
        y = .12 + .86 * i / k_(13, 5)
        m.beam(V(-.17, y, -.61 + .11 * (y - .1)), V(.17, y, -.61 + .11 * (y - .1)), .03, .004, "metal")
    return m


def pylone_pied(seed=9):
    """Massif en béton, bride boulonnée, matelas de protection et numéro : à l'échelle, quelle que soit la hauteur."""
    m = Mesh(seed)
    n = k_(18, 8)
    m.tube([V(0, -.9, 0), V(0, .26, 0), V(0, .32, 0)], [1.05, 1.0, .92], "ground", n)
    m.tube([V(0, .30, 0), V(0, .40, 0)], .72, "metal", n)
    if not LITE:
        for i in range(12):
            a = math.tau * i / 12
            m.tube([V(math.cos(a) * .63, .38, math.sin(a) * .63), V(math.cos(a) * .63, .47, math.sin(a) * .63)], .035, "chrome", 6)
    m.tube([V(0, .42, 0), V(0, .50, 0), V(0, 2.28, 0), V(0, 2.36, 0)], [.66, .74, .70, .60], "paint", n)
    for y in (.95, 1.75):
        m.tube([V(0, y, 0), V(0, y + .16, 0)], .735, "fabric_b", n, False)
    m.box(V(-.26, 2.62, .36), V(.26, 3.14, .46), "fabric_b", .02)
    m.box(V(-.20, 2.68, .455), V(.20, 3.08, .47), "metal")
    m.tube([V(0, .28, 0), V(0, .40, 0), V(0, .47, 0)], [1.0, .93, .74], "snow", n)
    return m


def pylone_tete(seed=10):
    """Tête de pylône : bras en aile de mouette, balanciers à huit galets articulés, passerelles, potence de levage."""
    m = Mesh(seed)
    n = k_(18, 8)
    m.tube([V(0, -1.3, 0), V(0, .10, 0), V(0, .34, 0)], [.31, .30, .22], "chrome", n)
    for s in (-1, 1):
        P = [V(s * .10, -.06, 0), V(s * 1.1, .16, 0), V(s * 2.1, .26, 0), V(s * (G + .18), .22, 0)]
        W = [(.25, .30), (.21, .25), (.17, .20), (.13, .15)]
        for (a, wa), (b, wb) in zip(zip(P, W), zip(P[1:], W[1:])):       # caisson effilé
            q = lambda c, h, sy, sz: c + V(0, sy * h[1], sz * h[0])
            for (y0, z0, y1, z1) in ((1, -1, 1, 1), (1, 1, -1, 1), (-1, 1, -1, -1), (-1, -1, 1, -1)):
                r = [q(a, wa, y0, z0), q(a, wa, y1, z1), q(b, wb, y1, z1), q(b, wb, y0, z0)]
                m.quad(*(r if s > 0 else r[::-1]), "chrome")
        x = s * G
        m.beam(V(x, .20, 0), V(x, -.24, 0), .14, .22, "metal")
        L = 2.15
        m.box(V(x - .045, -.30, -1.15), V(x + .045, -.14, 1.15), "chrome", .02)
        for t in (-1, 1):
            m.box(V(x - .04, -.44, t * 1.12 - .92), V(x + .04, -.32, t * 1.12 + .92), "paint", .02)
            m.beam(V(x, -.22, t * 1.12), V(x, -.40, t * 1.12), .10, .12, "metal")
            for q2 in ((-1, 1) if LITE else (-3, -1, 1, 3)):
                z = t * 1.12 + q2 * (.27 if not LITE else .5)
                m.tube([V(x - .07, -.44, z), V(x + .07, -.44, z)], k_(.215, .24), "tyre", k_(16, 8))
                if not LITE:
                    m.tube([V(x - .085, -.44, z), V(x + .085, -.44, z)], .11, "chrome", 10)
        px = x + s * .72
        m.box(V(px - .27, -.72, -L), V(px + .27, -.68, L), "metal")
        m.beam(V(px, -.70, .0), V(s * 2.0, .16, 0), .07, .07, "metal")
        if not LITE:
            for z in (-L + .04, -.72, .72, L - .04):
                m.beam(V(px + s * .25, -.70, z), V(px + s * .25, .32, z), .035, .035, "metal")
            for y in (.32, -.18):
                m.beam(V(px + s * .25, y, -L), V(px + s * .25, y, L), .035, .035, "metal")
            m.tube([V(x, .34, 0), V(x, .78, 0)], .035, "chrome", 6)      # potence de levage
        else:
            m.beam(V(px + s * .25, .32, -L), V(px + s * .25, .32, L), .04, .04, "metal")
    if not LITE:
        m.tube([V(-G, .78, 0), V(G, .78, 0)], .045, "chrome", 8)
        m.tube([V(0, .30, 0), V(0, .95, 0)], .05, "chrome", 8)
        m.tube([V(0, .95, 0), V(0, 1.02, 0)], [.10, .05], "taillight", 8)
    for s in (-1, 1):
        snow_cap(m, V(s * 1.45, .42, 0), .95, .17, .10, k_(5, 2))
    return m


# ------------------------------------------------------------------------------------------------ gares
def quai(m, line=8.6, back=-4.6, w=5.2):
    """Quai damé, tapis d'embarquement et lignes d'attente, portillons lumineux, piquets et cordes de la file."""
    m.box(V(-w, -.9, back), V(w, .14, line), "snow", .30, ((1, -1),))
    m.box(V(1.55, .13, back + .4), V(3.65, .18, line - 2.2), "tyre")
    m.box(V(-3.65, .13, back + .4), V(-1.55, .18, line - 2.2), "tyre")
    for z in (-3.0, .8):
        m.box(V(1.60, .178, z), V(3.60, .186, z + .14), "paint")


def file_attente(seed=17):
    """Accès au quai, en gare aval seulement : portillons lumineux, piquets et cordes des deux couloirs."""
    m = Mesh(seed)
    for i in range(4):                                # portillons
        x = 1.62 + i * .66
        m.box(V(x - .07, .12, -5.7), V(x + .07, 1.12, -5.1), "metal", .04)
        m.box(V(x - .05, 1.10, -5.62), V(x + .05, 1.15, -5.2), "lamp")
        if i < 3:
            m.box(V(x + .10, .55, -5.42), V(x + .56, .95, -5.39), "carglass")
    for x, z0, z1 in ((3.95, -12.6, -5.9), (1.35, -10.6, -5.9), (-1.15, -12.6, -5.9)):
        P = [V(x, 0, z) for z in np.linspace(z0, z1, k_(5, 3))]
        for p in P:
            m.tube([p - V(0, .4, 0), p + V(0, 1.02, 0)], .045, "beam", k_(8, 5))
            m.tube([p + V(0, 1.0, 0), p + V(0, 1.07, 0)], [.06, .03], "paint", k_(8, 5))
        for a, b in zip(P, P[1:]):
            c = [lerp(a, b, t) + V(0, .92 - .16 * math.sin(math.pi * t), 0) for t in np.linspace(0, 1, k_(6, 3))]
            m.tube(c, .022, "paint", k_(5, 3), False)
    return m


def poulie(m, y, r, slot="paint"):
    n = k_(40, 16)
    m.tube([V(0, y - .15, 0), V(0, y - .05, 0), V(0, y + .05, 0), V(0, y + .15, 0)], [r + .02, r - .10, r - .10, r + .02], slot, n, False)
    m.tube([V(0, y - .12, 0), V(0, y + .12, 0)], r - .16, "metal", n, False)
    for i in range(k_(8, 5)):
        a = math.tau * i / k_(8, 5)
        d = V(math.cos(a), 0, math.sin(a))
        m.beam(V(0, y, 0) + d * .3, V(0, y, 0) + d * (r - .12), .20, .14, slot)
    m.tube([V(0, y - .55, 0), V(0, y + .45, 0)], .42, "metal", k_(16, 8))


def gare_ts(seed=11):
    """Gare de télésiège : longue coque claire suspendue à deux mâts, bandeau vitré, liseré laqué, sous-face en mélèze et lumière."""
    m = Mesh(seed)
    N, z0, z1 = k_(34, 12), -3.75, 8.4
    y0 = H + .30
    HW = 3.55
    # Demi-section : rayon laqué, vitrage incliné, coque crème, faîte.
    sec = [(.93, 0., "paint"), (1.0, .16, "paint"), (1.0, .34, "letters"), (.995, .40, "carglass"), (.93, 1.10, "frame"), (.80, 1.44, "snow"), (.52, 1.70, "snow"), (.0, 1.84, "snow")]
    K = len(sec)

    def f(i, j):
        t = i / N
        z = lerp(z0, z1, 1 - (1 - t) ** 1.0)
        q = max(0., min(1., (z - z0) / 3.7))
        e = (1 - (1 - q) ** 2.5) ** (1 / 2.5) if i else 0.            # arrondi autour de la poulie
        back = smooth(5.5, 8.4, z)
        s, jj = (1, j) if j < K else (-1, 2 * K - 2 - j)
        wx, y, _ = sec[jj]
        hh = lerp(1., .80, back) * lerp(.55, 1., min(1, q * 1.6))
        return V(s * HW * wx * e * lerp(1, .94, back), y0 + y * hh, z - y * .75 * back)
    slot0 = lambda j: sec[j if j < K - 1 else 2 * K - 3 - j][2]

    def slot(i, j):
        sl = slot0(j)
        if sl == "carglass" and (i % k_(5, 4) == 0 or i < 2 or i > N - 2):
            return "metal"
        return sl
    m.surface(f, N, 2 * K - 2, slot, flip=True)
    tip = [f(N, j) for j in range(2 * K - 1)]                            # nez vitré, face à la ligne
    c = sum(tip) / len(tip)
    for j in range(2 * K - 2):
        a, b = tip[j], tip[j + 1]
        m.tri(*((a, b, c) if np.dot(np.cross(b - a, c - a), Z) > 0 else (b, a, c)), "carglass")
    for a, b in zip(tip, tip[1:]):
        m.beam(a + Z * .02, b + Z * .02, .09, .12, "frame")
    for q in tip[3:-3:2]:
        m.beam(q * V(1, 0, 1) + V(0, y0, 0) + Z * .03 * 0, q, .06, .06, "metal")
    # Sous-face en bois, ruban de lumière, rail.
    for i in range(N):
        a, b = f(i, 0), f(i + 1, 0)
        m.quad(V(-a[0], y0, a[2]), V(a[0], y0, a[2]), V(b[0], y0, b[2]), V(-b[0], y0, b[2]), "siding", [(a[2], -a[0]), (a[2], a[0]), (b[2], b[0]), (b[2], -b[0])])
    for s in (-1, 1):
        m.box(V(s * 1.30 - .06, y0 - .05, -1.6), V(s * 1.30 + .06, y0 - .01, 7.6), "lamp")
        m.beam(V(s * (G - .28), y0 - .10, .2), V(s * (G - .28), y0 - .02, 8.1), .10, .22, "metal")
        if not LITE:
            for z in np.arange(.8, 8.0, .8):          # pneus d'entraînement des pinces
                m.tube([V(s * (G - .36), y0 - .12, z), V(s * (G - .22), y0 - .12, z)], .24, "tyre", 10)
    poulie(m, H, G)
    # Mâts sculptés.
    for z, wz in ((.0, .62), (5.6, .52)):
        for s in (-1, 1):
            a, b = V(s * .55, -.6, z), V(s * 1.05, y0 + .05, z)
            m.beam(a, b, .34, wz * 1.5, "chrome", Z, .05)
        m.box(V(-1.25, -.6, z - wz * 1.5), V(1.25, .34, z + wz * 1.5), "stone", k_(.05, 0.))
        m.box(V(-.55, 1.0, z - .08), V(.55, 3.4, z + .08), "siding")
    m.box(V(-.42, 1.55, 6.42), V(.42, 2.75, 6.50), "metal", .02) if not LITE else None
    quai(m)
    return m


def gare_tk(seed=12):
    """Téléski (à l'échelle 1, demi-écart 1,61 m, câble à 4,0 m) : portique d'acier, poulie, motorisation carénée, départ balisé."""
    m = Mesh(seed)
    g, h = 1.61, 4.0
    n = k_(28, 12)
    m.tube([V(0, h - .09, 0), V(0, h - .03, 0), V(0, h + .03, 0), V(0, h + .09, 0)], [g, g - .07, g - .07, g], "paint", n, False)
    m.tube([V(0, h - .06, 0), V(0, h + .06, 0)], g - .10, "metal", n, False)
    for i in range(6):
        a = math.tau * i / 6
        m.beam(V(0, h, 0), V(math.cos(a) * (g - .1), h, math.sin(a) * (g - .1)), .10, .08, "paint")
    m.tube([V(0, -.5, 0), V(0, h + .35, 0)], [.30, .24], "chrome", k_(16, 8))
    m.box(V(-.75, h + .16, -1.05), V(.75, h + .80, 1.05), "frame", k_(.16, .0))
    m.box(V(-.77, h + .30, -1.07), V(.77, h + .42, 1.07), "paint", .0)
    snow_cap(m, V(0, h + .79, 0), .74, 1.02, .20, k_(7, 3))
    m.beam(V(0, 1.2, 0), V(0, .1, 2.6), .16, .16, "chrome")
    m.tube([V(0, -.6, 0), V(0, .32, 0)], [.95, .85], "ground", k_(14, 7))
    m.box(V(-2.6, -.7, -3.6), V(2.6, .10, 6.0), "snow", .22, ((1, -1),))
    for s in (-1, 1):                                # couloir de départ
        P = [V(1.61 + s * .85, 0, z) for z in (-7.4, -5.0, -2.6, -.4)]
        for p in P:
            m.tube([p - V(0, .4, 0), p + V(0, .95, 0)], .04, "beam", k_(7, 4))
            m.tube([p + V(0, .93, 0), p + V(0, .99, 0)], [.055, .03], "paint", k_(7, 4))
        for a, b in zip(P, P[1:]):
            m.tube([lerp(a, b, t) + V(0, .85 - .13 * math.sin(math.pi * t), 0) for t in np.linspace(0, 1, k_(5, 3))], .02, "paint", 4, False)
    return m


def gare_tc(seed=13):
    """Gare de télécabine : halle en arcs de lamellé-collé, verrières, soubassement de pierre, grand toit enneigé ouvert vers la ligne."""
    m = Mesh(seed)
    W, zb, zf = 6.3, -6.2, 8.6
    arc = lambda t: (W * math.cos(math.pi * t) * (1 - .06 * math.sin(math.pi * t)), 2.5 + 4.55 * math.sin(math.pi * t) ** .82)
    n = k_(22, 10)
    zs = np.linspace(zb, zf, k_(7, 4))
    # Toit : nappe de bois dessous, zinc et neige dessus.
    lip = lambda z: .55 * smooth(3., zf, z)
    P = lambda i, j, o=0.: (lambda q: V(q[0] * (1 + o / 7), q[1] + o + lip(zz[i]) * math.sin(math.pi * j / n), zz[i]))(arc(j / n))
    zz = np.linspace(zb - .8, zf + 1.3, k_(13, 5))
    M = len(zz) - 1
    m.surface(lambda i, j: P(i, j, .10), M, n, "siding", flip=False)
    m.surface(lambda i, j: P(i, j, .34), M, n, "roof", flip=True)
    a0, a1 = int(n * .20), n - int(n * .20)
    m.surface(lambda i, j: P(i, a0 + j, .34 + .34 * math.sqrt(max(0, 1 - abs(2 * j / (a1 - a0) - 1) ** 4)) * (1 if 0 < i < M else .55)), M, a1 - a0, "snow",
              x=lambda i, j: .3, flip=True)
    for i, sg in ((0, -1), (M, 1)):                   # rives laquées
        for j in range(n):
            q = [P(i, j, .08), P(i, j + 1, .08), P(i, j + 1, .40), P(i, j, .40)]
            m.quad(*(q if np.dot(np.cross(q[1] - q[0], q[2] - q[0]), Z) * sg > 0 else q[::-1]), "paint")
    for z in zs:                                      # arcs
        for j in range(n):
            a, b = arc(j / n), arc((j + 1) / n)
            m.beam(V(a[0], a[1] - .10, z), V(b[0], b[1] - .10, z), .24, .42, "beam", Z)
        for s in (-1, 1):
            m.beam(V(s * W, -.4, z), V(s * W, 2.6, z), .30, .42, "beam", Z)
    for s in (-1, 1):                                 # flancs : pierre puis verrière
        m.box(V(s * W - .20, -.8, zb), V(s * W + .20, .85, zf), "stone")
        for a, b in zip(zs, zs[1:]):
            q = [V(s * W, .85, a + .2), V(s * W, .85, b - .2), V(s * W, 2.55, b - .2), V(s * W, 2.55, a + .2)]
            w = b - a - .4
            uv = [(0, 0), (w, 0), (w, 1.7), (0, 1.7)]
            if s > 0:
                q, uv = [q[1], q[0], q[3], q[2]], uv
            m.quad(*q, "shopglass" if not LITE else "carglass", uv, x=.3)
            m.quad(*[p - V(s * .05, 0, 0) for p in q[::-1]], "carglass")
    # Pignon arrière vitré au-dessus de l'entrée.
    for j in range(int(n * .12), n - int(n * .12)):
        a, b = arc(j / n), arc((j + 1) / n)
        q = [V(a[0], 3.1, zb), V(b[0], 3.1, zb), V(b[0], max(b[1] - .3, 3.1), zb), V(a[0], max(a[1] - .3, 3.1), zb)]
        m.quad(*q, "metal" if j % 3 == 0 and not LITE else "carglass")
        m.quad(*[p + V(0, 0, .05) for p in q[::-1]], "carglass")
    m.box(V(-W, 2.75, zb - .12), V(W, 3.12, zb + .12), "beam")
    m.box(V(-3.3, 3.35, zb - .30), V(3.3, 4.15, zb - .16), "paint", .03)
    m.box(V(-2.7, 3.62, zb - .32), V(2.7, 3.86, zb - .29), "letters")
    m.box(V(-W, -.9, zb - 1.6), V(W, .12, zf + 1.2), "pave", .0, ((1, -1),))
    for s in (-1, 1):
        m.box(V(s * 1.5 - .05, 6.1, zb + 1), V(s * 1.5 + .05, 6.18, zf - 1), "lamp")
        m.beam(V(s * (G - .25), H + .32, .2), V(s * (G - .25), H + .32, zf - .4), .14, .30, "metal")
    for z in (.0, 5.2):
        m.beam(V(0, -.4, z), V(0, H + .6, z), .5, .7, "chrome", Z, .05)
        m.beam(V(-G, H + .55, z), V(G, H + .55, z), .22, .30, "chrome")
    poulie(m, H, G)
    return m


def cabane(seed=14):
    """Poste du conducteur : socle de pierre, bardage, vitrage d'angle, grand toit débordant."""
    m = Mesh(seed)
    hx, hz = 1.65, 1.9
    m.box(V(-hx - .08, -1.2, -hz - .08), V(hx + .08, .55, hz + .08), "stone")
    m.box(V(-hx, .55, -hz), V(hx, 2.75, hz), "siding")
    for a, b, nx, nz in ((-1.5, 1.3, -1, 0), (-1.1, 1.35, 0, 1)):
        if nx:
            q = [V(-hx - .02, 1.05, a), V(-hx - .02, 1.05, b), V(-hx - .02, 2.45, b), V(-hx - .02, 2.45, a)]
        else:
            q = [V(a - .1, 1.05, hz + .02), V(b, 1.05, hz + .02), V(b, 2.45, hz + .02), V(a - .1, 2.45, hz + .02)]
        w = b - a
        m.quad(*q, "glass", [(0, 0), (w, 0), (w, 1.3), (0, 1.3)], x=.2)
        for p, r in zip(q, q[1:] + q[:1]):
            m.beam(p, r, .09, .09, "beam")
        m.beam((q[0] + q[1]) / 2, (q[2] + q[3]) / 2, .06, .06, "beam")
    m.box(V(hx - .02, .55, -.45), V(hx + .06, 2.45, .45), "door")
    for s in (-1, 1):                                 # toit à deux pans
        e, r, d = V(s * 2.35, 2.52, 0), V(0, 3.62, 0), V(0, 0, 2.6)
        q = [e + d, e - d, r - d, r + d]
        if s < 0:
            q = [q[1], q[0], q[3], q[2]]
        m.quad(*q, "roof")
        m.quad(*[p - V(0, .16, 0) for p in q[::-1]], "beam")
        up = V(s * .06, .32, 0)
        m.quad(*[p + up for p in q], "snow", x=.25)
        for t in (1, -1):
            w = [e + d * t, r + d * t, r + d * t + up, e + d * t + up]
            m.quad(*(w if s * t < 0 else w[::-1]), "snow")
            m.beam(e + d * t, r + d * t, .12, .28, "beam")
        w = [e + d, e - d, e - d + up, e + d + up]
        m.quad(*(w if s > 0 else w[::-1]), "snow")
        m.beam(e + d, e - d, .10, .20, "beam")
    for t in (-1, 1):
        tri = [V(-hx, 2.75, t * hz), V(hx, 2.75, t * hz), V(0, 3.5, t * hz)]
        m.tri(*(tri if t > 0 else tri[::-1]), "siding")
    m.tube([V(.7, 2.9, -.9), V(.7, 4.35, -.9)], .11, "metal", 8)
    m.tube([V(.7, 4.35, -.9), V(.7, 4.45, -.9)], .20, "metal", 8)
    m.box(V(-.3, 2.62, hz + .30), V(.3, 2.70, hz + .42), "lamp")
    return m


# ------------------------------------------------------------------------------------------------ engins de piste
def canon(seed=12):
    """Enneigeur ventilé sur tour : fût caréné, couronne de buses, turbine, armoire, tuyau et regard d'eau."""
    m = Mesh(seed)
    n = k_(26, 10)
    m.tube([V(0, -.5, 0), V(0, .10, 0), V(0, 2.35, 0)], [.17, .15, .12], "chrome", k_(12, 6))
    m.tube([V(0, -.4, 0), V(0, .16, 0)], [.62, .55], "ground", k_(14, 7))
    m.box(V(-.26, .75, -.42), V(.26, 1.75, -.14), "frame", .04)
    m.box(V(-.18, 1.45, -.435), V(.18, 1.62, -.42), "lamp") if not LITE else None
    for s in (-1, 1):                                 # fourche
        m.beam(V(s * .10, 2.30, 0), V(s * .70, 2.62, 0), .10, .14, "metal")
        m.beam(V(s * .70, 2.58, 0), V(s * .70, 3.12, 0), .08, .20, "metal")
    d = unit(V(0, .42, 1))
    o = V(0, 3.10, 0)
    m.tube([o - d * .92, o - d * .80, o - d * .35, o + d * .50, o + d * .74], [.60, .64, .58, .52, .56], "paint", n, False)
    m.tube([o + d * .74, o + d * .50, o - d * .60], [.53, .49, .52], "tyre", n, False)
    m.tube([o - d * .20, o - d * .12], [.575, .57], "fabric_b", n, False)
    m.tube([o + d * .70, o + d * .74, o + d * .84, o + d * .88], [.58, .635, .635, .57], "chrome", n, False)
    m.tube([o - d * .5, o + d * .30, o + d * .42], [.16, .16, .04], "chrome", k_(12, 6))
    ax = unit(np.cross(d, X))
    if not LITE:
        for i in range(24):
            a = math.tau * i / 24
            q = o + d * .88 + (X * math.cos(a) + ax * math.sin(a)) * .60
            m.tube([q, q + d * .05], .022, "metal", 5)
        for i in range(9):                            # pales et grille d'aspiration
            a = math.tau * i / 9
            e = X * math.cos(a) + ax * math.sin(a)
            m.beam(o - d * .55, o - d * .50 + e * .50, .16, .02, "chrome", unit(d + np.cross(d, e) * .8))
        for r in (.20, .34, .48, .60):
            ring = [o - d * .93 + (X * math.cos(t) + ax * math.sin(t)) * r for t in np.linspace(0, math.tau, 21)]
            m.tube(ring, .010, "metal", 4, False)
        m.tube([V(.15, .55, -.1), V(.55, .25, .1), V(.95, .06, .35), V(1.35, .10, .5)], .055, "taillight" if False else "tyre", 7)
        m.box(V(1.20, -.3, .28), V(1.72, .42, .80), "paint", .05)
    snow_cap(m, o + V(0, .50, -.05), .34, .62, .14, k_(6, 3))
    return m


def jalon(seed=18):
    """Jalon de piste de hauteur 2,2 m : bambou verni, manchon de couleur, tête et porte-disque."""
    m = Mesh(seed)
    m.tube([V(0, -.4, 0), V(0, 1.55, 0)], [.036, .034], "fabric_b", k_(8, 5), False)
    m.tube([V(0, 1.55, 0), V(0, 2.22, 0)], [.046, .044], "paint", k_(8, 5))
    m.tube([V(0, .95, 0), V(0, 1.12, 0)], .040, "paint", k_(8, 5), False)
    return m


def lance(seed=15):
    """Perche à neige : long mât incliné, tête à buses, pied articulé."""
    m = Mesh(seed)
    m.tube([V(0, -.5, 0), V(0, 1.15, 0)], .10, "chrome", k_(10, 6))
    m.tube([V(0, -.35, 0), V(0, .12, 0)], [.45, .40], "ground", k_(12, 6))
    m.tube([V(0, .85, -.55), V(0, 1.15, 0), V(0, 5.2, 2.1), V(0, 7.6, 3.1)], [.07, .075, .055, .045], "frame", k_(10, 5))
    m.tube([V(0, 7.5, 3.06), V(0, 7.95, 3.25)], [.11, .09], "paint", k_(10, 6))
    m.beam(V(0, .45, .08), V(0, 2.1, .52), .05, .05, "metal")
    m.box(V(-.18, .35, -.36), V(.18, .95, -.12), "paint", .03)
    return m


def chenille(m, x0, x1, P, barb=True):
    """Chenille fermée : ruban suivant le contour P (z, y) avec barrettes."""
    pts = []
    n = k_(9, 3)
    c = V(0, sum(p[1] for p in P) / len(P), sum(p[0] for p in P) / len(P))
    for i in range(len(P)):                           # contour arrondi (Catmull)
        a, b, d, e = (np.array(P[(i + q) % len(P)], float) for q in (-1, 0, 1, 2))
        for t in np.arange(n) / n:
            pts.append(.5 * (2 * b + (d - a) * t + (2 * a - 5 * b + 4 * d - e) * t * t + (3 * b - a - 3 * d + e) * t ** 3))
    N = len(pts)
    p = lambda i, x, o=0.: (lambda q: V(x, q[1], q[0]) + unit(V(0, q[1] - c[1], (q[0] - c[2]) * .5)) * o)(pts[i % N])
    for i in range(N):
        a, b = i, i + 1
        q = [p(a, x0), p(a, x1), p(b, x1), p(b, x0)]
        nn = np.cross(q[1] - q[0], q[2] - q[0])
        mid = (q[0] + q[2]) / 2 - c
        out = np.dot(nn, V(0, mid[1], mid[2])) > 0
        m.quad(*(q if out else q[::-1]), "tyre")
        w = [p(a, x0, -.09), p(a, x1, -.09), p(b, x1, -.09), p(b, x0, -.09)]
        m.quad(*(w[::-1] if out else w), "tyre")
        for x, sg in ((x0, -1), (x1, 1)):
            r = [p(a, x, -.09), p(a, x), p(b, x), p(b, x, -.09)]
            m.quad(*(r if np.dot(np.cross(r[1] - r[0], r[2] - r[0]), X) * sg > 0 else r[::-1]), "tyre")
        if barb and (not LITE) and i % 2 == 0:
            m.beam(p(i, x0 - .03, .03), p(i, x1 + .03, .03), .07, .09, "chrome", unit(p(i, 0, 1.) - p(i, 0)))


def dameuse(seed=13):
    """Dameuse : larges chenilles à barrettes, cabine panoramique avancée, lame articulée à ailerons, fraise et peignes, rampe de phares."""
    m = Mesh(seed)
    n = k_(12, 5)
    for s in (-1, 1):
        x0, x1 = (1.02, 2.12) if s > 0 else (-2.12, -1.02)
        chenille(m, x0, x1, [(-2.35, .62), (-1.95, .10), (-.6, .06), (.9, .06), (2.05, .12), (2.55, .70), (2.10, 1.12), (0., 1.05), (-1.95, 1.10)])
        for z in np.linspace(-1.55, 1.65, 5):
            m.tube([V(s * 1.10, .48, z), V(s * 1.98, .48, z)], .36, "metal", k_(18, 8))
            m.tube([V(s * 1.98, .48, z), V(s * 2.02, .48, z)], [.17, .13], "paint", k_(12, 6))
        for z in (-2.0, 2.15):
            m.tube([V(s * 1.10, .64, z), V(s * 1.98, .64, z)], .30, "chrome", k_(18, 8))
        # Ailes au-dessus des chenilles
        m.box(V(s * .92, 1.18, -2.15), V(s * 2.02, 1.27, .55), "paint", k_(.035, 0.))
    m.box(V(-1.0, .50, -2.35), V(1.0, 1.25, 2.30), "metal", .06)
    # Capot arrière et caisse
    m.box(V(-1.06, 1.18, -2.30), V(1.06, 1.98, -.42), "paint", k_(.14, 0.))
    m.box(V(-.98, 1.42, -2.34), V(.98, 1.78, -2.28), "tyre")
    m.box(V(-.80, 1.96, -1.95), V(.80, 2.04, -.75), "tyre", .02)
    for s in (-1, 1):
        m.box(V(s * 1.055, 1.38, -2.0), V(s * 1.075, 1.72, -.75), "tyre")
        m.tube([V(s * .78, 1.95, -.62), V(s * .78, 2.75, -.66)], .06, "chrome", 8)
    # Cabine : sections tendues, vitrage tout autour.
    secs = [(1.22, 1.06, -.42, 1.62, "paint"), (1.52, 1.10, -.42, 1.86, "paint"), (1.60, 1.10, -.42, 1.88, "carglass"), (2.52, .98, -.34, 1.38, "paint"), (2.62, 1.00, -.42, 1.42, "paint"), (2.74, .86, -.30, 1.20, "paint"), (2.78, .02, .40, .44, "paint")]

    def ring(k, j):
        y, w, zb, zf, _ = secs[k]
        a = math.tau * (j + .5) / (4 * (n // 4 * 1 or 1) or n)
        ca, sa = math.cos(math.tau * j / n + .001), math.sin(math.tau * j / n + .001)
        p = 5.
        return V(w * abs(ca) ** (2 / p) * np.sign(ca), y, (zb + zf) / 2 + (zf - zb) / 2 * abs(sa) ** (2 / p) * np.sign(sa))
    n = k_(40, 12)
    m.surface(ring, len(secs) - 1, n, lambda i, j: ("paint" if secs[i][4] == "carglass" and not LITE and j % 10 in (4, 5) and (j // 10) % 2 in (0, 1) and j not in (9, 10, 14, 15) and (j % 20 in (4, 5, 14, 15) and False or j in (4, 5, 34, 35, 24, 25)) else secs[i][4]), flip=False)
    m.box(V(-.95, 2.74, 1.02), V(.95, 2.80, 1.20), "metal", .01)
    for x in np.linspace(-.80, .80, k_(6, 4)):
        m.box(V(x - .11, 2.78, 1.05), V(x + .11, 2.98, 1.22), "headlight", .03)
        m.box(V(x - .13, 2.76, .98), V(x + .13, 3.0, 1.06), "tyre", .03) if not LITE else None
    for s in (-1, 1):
        m.box(V(s * .70 - .10, 1.30, 1.86), V(s * .70 + .10, 1.46, 1.94), "headlight", .02)
        m.beam(V(s * 1.02, 2.30, 1.35), V(s * 1.38, 2.34, 1.55), .04, .04, "tyre")
        m.box(V(s * 1.38 - .11, 1.92, 1.52), V(s * 1.38 + .11, 2.38, 1.60), "tyre", .03)
    m.tube([V(.55, 2.76, -.05), V(.55, 2.84, -.05), V(.55, 3.0, -.05)], [.11, .10, .07], "headlight" if False else "lamp", 10)
    m.tube([V(-.6, 2.76, -.1), V(-.62, 3.75, -.35)], [.012, .006], "tyre", 4)
    # Lame avant : tôle cintrée et deux ailerons articulés.
    for s in (-1, 1):
        m.beam(V(s * .72, .62, 2.1), V(s * .95, .60, 3.25), .16, .20, "metal")
        m.tube([V(s * .45, 1.0, 2.2), V(s * .75, .95, 3.22)], .055, "chrome", 8)
    prof = [(.06, .10), (.22, -.02), (.55, -.09), (.90, -.04), (1.18, .12), (1.26, .22)]
    pans = [(-2.75, 3.95, -1.65, 3.42), (-1.65, 3.42, 1.65, 3.42), (1.65, 3.42, 2.75, 3.95)]
    for x0, za, x1, zb in pans:
        d = unit(V(x1 - x0, 0, zb - za))
        nrm = V(-d[2], 0, d[0]) if d[0] > 0 else V(d[2], 0, -d[0])
        e = lambda i, j, o=0.: V(x0, 0, za) + (V(x1, 0, zb) - V(x0, 0, za)) * j + V(0, prof[i][0], 0) + nrm * (prof[i][1] + o)
        m.surface(lambda i, j: e(i, j, .03), 5, 1, "paint", flip=np.dot(np.cross(e(1, 0) - e(0, 0), e(0, 1) - e(0, 0)), nrm) < 0)
        m.surface(lambda i, j: e(i, j, -.03), 5, 1, "paint", flip=np.dot(np.cross(e(1, 0) - e(0, 0), e(0, 1) - e(0, 0)), nrm) > 0)
        m.beam(e(0, 0), e(0, 1), .10, .16, "chrome")
        for j in (.0, 1.) if LITE else (.0, .33, .66, 1.):
            m.beam(e(0, j, -.10), e(4, j, -.12), .07, .08, "metal")
    # Fraise, bavette et peignes.
    for s in (-1, 1):
        m.beam(V(s * .6, .72, -2.25), V(s * .85, .55, -3.1), .14, .18, "metal")
    m.tube([V(-2.65, .42, -3.25), V(2.65, .42, -3.25)], .27, "metal", k_(18, 8))
    m.box(V(-2.70, .58, -3.70), V(2.70, .72, -2.95), "paint", k_(.04, 0.))
    for x0, x1 in ((-2.70, -.05), (.05, 2.70)):
        q = [V(x0, .60, -3.66), V(x1, .60, -3.66), V(x1, .03, -4.10), V(x0, .03, -4.10)]
        m.quad(*q[::-1], "tyre")
        m.quad(*q, "tyre")
    snow_cap(m, V(0, 1.97, -1.4), .85, .75, .10, k_(5, 2))
    return m


def motoneige(seed=16):
    """Motoneige des pisteurs : capot effilé, pare-brise, selle, chenille, traîneau de secours."""
    m = Mesh(seed)
    k = k_(12, 6)
    R = [(-.55, .42, .30, .62), (-.2, .46, .34, .74), (.35, .50, .36, .92), (.75, .44, .36, .84), (1.10, .30, .38, .66), (1.30, .08, .42, .52)]
    f = lambda i, j: V(R[i][1] * math.cos(math.tau * j / k), lerp(R[i][2], R[i][3], .5 + .5 * math.sin(math.tau * j / k)), R[i][0])
    m.surface(f, 5, k, "paint", flip=True)
    m.box(V(-.19, .50, -1.35), V(.19, .84, -.15), "tyre", k_(.07, 0.))
    m.box(V(-.24, .34, -1.45), V(.24, .55, -.3), "paint", .05)
    chenille(m, -.22, .22, [(-1.5, .30), (-1.25, .04), (.0, .03), (.30, .22), (.0, .38), (-1.2, .42)], False)
    m.box(V(-.28, .92, .28), V(.28, 1.26, .32), "carglass", .02)
    m.beam(V(-.36, 1.02, .10), V(.36, 1.02, .10), .05, .05, "tyre")
    m.box(V(-.14, .70, 1.12), V(.14, .80, 1.20), "headlight", .02)
    for s in (-1, 1):
        m.beam(V(s * .30, .45, .85), V(s * .46, .12, .85), .05, .05, "metal")
        m.beam(V(s * .46, .05, .35), V(s * .46, .05, 1.25), .13, .035, "tyre")
        m.beam(V(s * .46, .05, 1.25), V(s * .46, .22, 1.50), .13, .035, "tyre")
    m.beam(V(0, .32, -1.45), V(0, .30, -2.1), .05, .05, "metal")         # barquette
    B = [(-3.9, .02), (-3.7, .30), (-2.6, .32), (-2.15, .22), (-2.0, .03)]
    m.surface(lambda i, j: V(B[i][1] * (1, .95, 0, -.95, -1)[j], (.34, .08, .04, .08, .34)[j], B[i][0]), 4, 4, "fabric_a", flip=True)
    m.surface(lambda i, j: V(B[i][1] * (1, .95, 0, -.95, -1)[j], (.33, .09, .06, .09, .33)[j], B[i][0]), 4, 4, "metal", flip=False)
    m.box(V(-.22, .10, -3.55), V(.22, .28, -2.45), "fabric_b", .05)
    return m


def lite(g):
    def h():
        global LITE
        LITE = True
        try:
            return g()
        finally:
            LITE = False
            S.LITE = False
    return h


MODELS = {"siege2": lambda: siege(2, 0), "siege2_plein": lambda: siege(2, 1), "siege4": lambda: siege(4, 0), "siege4_plein": lambda: siege(4, 1),
          "siege6": lambda: siege(6, 0, True), "siege6_plein": lambda: siege(6, 1, True), "pylone_mat": pylone_mat, "pylone_pied": pylone_pied, "pylone_tete": pylone_tete, "gare_ts": gare_ts, "gare_tk": gare_tk, "gare_tc": gare_tc,
          "cabane": cabane, "file_ts": file_attente, "jalon": jalon, "canon": canon, "lance": lance, "dameuse": dameuse, "motoneige": motoneige}
MODELS.update({k + "_l": lite(g) for k, g in list(MODELS.items())})
