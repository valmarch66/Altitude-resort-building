"""Décor de la rue témoin : arbres, véhicules, passants, mobilier, sol de la rue, montagnes et forêts."""
import math

import numpy as np

from batiments import snow_cap
from kit import UP, V, Mesh, unit


# ------------------------------------------------------------------------------------------------ arbres
LITE = False          # version lointaine des voitures et des passants


def epicea(seed, h=9., tiers=13, per=11, segs=3, base=.9, spread=.30, trunk=6, fat=1.):
    """Épicéa : rameaux inégaux et retombants en étages décalés, plus courts vers la cime. Feuillage à deux faces
    (matière sans élimination) ; uv = (longueur, 0 à l'axe et 1 au bord), le shader y découpe les aiguilles."""
    m = Mesh(seed)
    g = m.rng
    m.tube([V(0, -.3, 0), V(0, h * .5, 0), V(0, h * .97, 0)], [h * .020, h * .012, .01], "bark", trunk, False)
    lean = V(.012 * (g.random() - .5), 0, .012 * (g.random() - .5)) * h
    side = 1 + .16 * np.sin(np.arange(12) / 12 * math.tau + g.random() * 6)       # un flanc plus fourni que l'autre
    for t in range(tiers):
        f = t / (tiers - 1)
        y = base + (h - base) * f ** .90 * .97
        R = h * spread * (1 - f) ** .80 * (.84 + .30 * g.random()) + .10
        n = max(4, round(per * (1 - .55 * f)))
        a0 = g.random() * 6.28
        for k in range(n):
            a = a0 + math.tau * (k + .7 * (g.random() - .5)) / n
            d = V(math.cos(a), 0, math.sin(a))
            s = V(-d[2], 0, d[0])
            L = R * (.62 + .56 * g.random()) * side[int(a / math.tau * 12) % 12]
            droop = .22 + .34 * (1 - f) + .14 * g.random()
            y1 = y + (g.random() - .5) * .30 * (h - base) / tiers
            c = lean * f
            pt = lambda q: c + d * (L * q) + UP * (y1 + L * (.14 * q - droop * q ** 1.6 + .16 * max(0, q - .70)))
            wd = lambda q: fat * L * .36 * (math.sin(math.pi * min(1, .14 + q * .86)) ** .7) * (1 - .30 * q) + .02
            for i in range(segs):
                q0, q1 = i / segs, (i + 1) / segs
                c0, c1 = pt(q0), pt(q1)
                w0, w1 = wd(q0), wd(q1) if i < segs - 1 else 0.
                dz0, dz1 = UP * w0 * .50, UP * w1 * .50
                nn = unit(UP * .8 + d * .6)
                for sg in (1, -1):
                    q = [c0, c0 + s * w0 * sg - dz0, c1 + s * w1 * sg - dz1, c1]
                    sn = unit(nn + s * sg * .55)
                    uv = [(L * q0, 0), (L * q0, 1), (L * q1, 1), (L * q1, 0)]
                    if sg > 0:
                        q.reverse()
                        uv.reverse()
                    m.quad(*q, "foliage", uv, [nn if j in ((0, 3)) else sn for j in range(4)])
    return m


def sapin_loin(seed):
    """Silhouette lointaine : sept jupes en étoile irrégulière, la neige et l'ombre viennent de la matière."""
    m = Mesh(seed)
    g = m.rng
    for i in range(7):
        f = i / 7
        y, r, n = .07 + .83 * f ** .95, .150 * (1 - f) ** .75 + .022, 9 if i < 4 else 7
        a0 = g.random() * 6
        rr = [r * (1.12 if k % 2 else .62) * (.82 + .36 * g.random()) for k in range(2 * n)]
        p = [V(math.cos(a0 + math.pi * k / n) * rr[k], y - rr[k] * .55, math.sin(a0 + math.pi * k / n) * rr[k]) for k in range(2 * n)]
        top = V(0, min(1., y + .20 - .05 * f), 0)
        for k in range(2 * n):
            m.tri(p[(k + 1) % (2 * n)], p[k], top, "foliage", [(0, 0)] * 3)
    return m


def chalet_loin():
    """Chalet de versant, vu de loin : quelques faces, un toit enneigé et des fenêtres qui s'allument le soir."""
    m = Mesh(12)
    m.box((-4.5, -2.5, -4), (4.5, 2.4, 4), "stone")
    m.box((-4.7, 2.4, -4.2), (4.7, 5.0, 4.2), "siding")
    for s in (-1, 1):
        z = 4.2 * s
        a, b = V(-4.7 * s, 5., z), V(4.7 * s, 5., z)
        m.tri(a, b, V(0, 7.4, z), "siding", [(0, 0), (9.4, 0), (4.7, 2.4)])
        e, r = V(6.1 * s, 4.45, 0), V(0, 7.75, 0)
        d = V(0, 0, 5.4)
        q = [e + d, e - d, r - d, r + d]
        if s < 0:
            q = [q[1], q[0], q[3], q[2]]
        m.quad(*q, "snow", x=.3)
        q2 = [p - V(0, .35, 0) for p in q]
        m.quad(q2[3], q2[2], q2[1], q2[0], "beam")
        for t in (-1, 1):
            m.quad(*([V(6.1 * s, 4.1, 5.4 * t), V(0, 7.4, 5.4 * t), V(0, 7.75, 5.4 * t), V(6.1 * s, 4.45, 5.4 * t)][::-s * t]), "snow", x=0)
    for v, us in ((3.0, (-2.7, 0, 2.7)), (.5, (-2.4, 2.4)), (5.4, (0,))):
        for k, u in enumerate(us):
            m.quad(V(u - .6, v, 4.26), V(u + .6, v, 4.26), V(u + .6, v + 1.25, 4.26), V(u - .6, v + 1.25, 4.26), "glass",
                   [(0, 0), (1.2, 0), (1.2, 1.25), (0, 1.25)], x=(.13 + .31 * (k + v)) % .8)
    m.box((-4.6, 2.5, 4.2), (4.6, 3.2, 5.0), "rail")
    return m


def hameau():
    """Chalets semés sur les premiers versants : (x, y, z, lacet)."""
    out = []
    for x, z, yaw in ((-62, -128, 40), (-84, -150, 55), (-48, -170, 25), (-104, -118, 70), (58, -140, -35), (82, -165, -50), (70, -205, -30), (-70, -215, 30),
                      (-35, -235, 12), (108, -130, -65), (38, -260, -10), (-110, -250, 40), (120, -240, -45), (15, -330, 0), (-60, -350, 15)):
        out.append((x, float(height(x, z)), z, yaw))
    return np.array(out, "<f4")


# ------------------------------------------------------------------------------------------------ passants et mobilier
def ovale(m, rings, slot, sides=12, top=False, bottom=False):
    """Volume à sections ovales empilées : (y, demi-largeur, demi-épaisseur, décalage en z). Normales lissées."""
    if LITE:
        sides = max(5, sides // 2)
        rings = rings if len(rings) < 7 else [rings[k] for k in sorted({0, *range(0, len(rings), 3), len(rings) - 1})]
    P, N = [], []
    for i, (y, rx, rz, cz) in enumerate(rings):
        lo, hi = rings[max(i - 1, 0)], rings[min(i + 1, len(rings) - 1)]
        slope = -(hi[1] + hi[2] - lo[1] - lo[2]) / 2 / max(hi[0] - lo[0], 1e-3)
        row, nrm = [], []
        for k in range(sides):
            t = math.tau * k / sides
            row.append(V(math.sin(t) * rx, y, math.cos(t) * rz + cz))
            nrm.append(unit(V(math.sin(t) / max(rx, .01), 0, math.cos(t) / max(rz, .01))) + UP * max(-2., min(2., slope)))
        P.append(row)
        N.append([unit(q) for q in nrm])
    for i in range(len(rings) - 1):
        for k in range(sides):
            l = (k + 1) % sides
            m.quad(P[i][k], P[i][l], P[i + 1][l], P[i + 1][k], slot, None, [N[i][k], N[i][l], N[i + 1][l], N[i + 1][k]])
    for ok, i, up in ((top, -1, 1), (bottom, 0, -1)):
        if ok:
            c = sum(P[i]) / sides
            for k in range(sides):
                q = [P[i][k], P[i][(k + 1) % sides]]
                m.tri(*(q if up > 0 else q[::-1]), c, slot)


def passant(seed, h=1.74, bag=False, skis=False):
    """Promeneur en tenue d'hiver : doudoune cintrée, écharpe, bonnet, gants, chaussures montantes. x = 1 : bras (balancement)."""
    m = Mesh(seed)
    k = h / 1.74
    for s in (-1, 1):
        fz = .05 * s
        m.push((s * .088, 0, 0))
        ovale(m, [(.10, .055, .062, fz), (.28, .062, .070, fz * .9), (.46, .066, .072, fz * .6 + .01), (.68, .080, .086, 0), (.84, .078, .080, 0)], "trousers", 10)
        ovale(m, [(0, .052, .125, fz + .045), (.05, .056, .130, fz + .045), (.10, .052, .095, fz + .02), (.19, .060, .070, fz)], "tyre", 10, True, True)
        m.pop()
    # Doudoune : bourrelets horizontaux, taille marquée, épaules arrondies.
    body = []
    for i in range(15):
        t = i / 14
        y = .80 + .66 * t
        w = .190 - .028 * math.sin(math.pi * min(1, t * 1.5)) + .030 * smooth(.45, .80, t)
        w *= 1 - .52 * smooth(.84, 1., t) ** 1.5
        puff = .010 * (i % 2)
        body.append((y, w + puff, w * .66 + puff, -.005))
    ovale(m, body, "coat", 14, True, True)
    ovale(m, [(1.41, .098, .092, .005), (1.46, .108, .100, .01), (1.52, .090, .088, .01)], "fabric_a", 12, True, True)
    m.box(V(.02, 1.12, .118), V(.085, 1.44, .150), "fabric_a", .012)
    m0 = len(m.p)
    for s in (-1, 1):
        hx, hz = s * .262, (.10 if skis and s > 0 else .03)
        m.tube([V(s * .120, 1.400, -.005), V(s * .185, 1.365, -.005), V(s * .222, 1.29, -.008), V(s * .245, 1.12, -.015), V(hx, .95, hz)], [.050, .064, .062, .056, .046], "coat", 9)
        m.tube([V(hx, .955, hz), V(hx, .90, hz + .01), V(hx * .99, .845, hz + .02)], [.040, .046, .026], "tyre", 7)
    for i in range(m0, len(m.x)):
        m.x[i] = (1., 1., 1.)
    ovale(m, [(1.49, .045, .050, .005), (1.53, .066, .078, .018), (1.58, .076, .092, .016), (1.64, .080, .096, .010), (1.70, .078, .092, .004)], "skin", 12)
    m.box(V(-.011, 1.585, .098), V(.011, 1.625, .124), "skin", .004)
    for s in (-1, 1):
        m.box(V(s * .030 - .008, 1.632, .094), V(s * .030 + .008, 1.646, .104), "tyre")
    ovale(m, [(1.52, .070, .050, -.045), (1.60, .086, .070, -.040), (1.68, .086, .075, -.030)], "bark", 10)
    ovale(m, [(1.655, .092, .108, .002), (1.700, .095, .111, .002), (1.702, .088, .104, 0), (1.76, .080, .094, -.004), (1.81, .055, .064, -.008), (1.835, .012, .014, -.01)], "fabric_a", 12)
    ovale(m, [(1.815, .012, .012, -.01), (1.84, .036, .036, -.01), (1.87, .036, .036, -.01), (1.895, .010, .010, -.01)], "fabric_b", 8, True)
    if bag:
        ovale(m, [(.98, .125, .060, -.205), (1.04, .145, .078, -.210), (1.30, .140, .078, -.210), (1.40, .110, .055, -.200)], "shutter", 10, True, True)
        m.box(V(-.075, 1.05, -.315), V(.075, 1.20, -.275), "shutter", .015)
    if skis:
        for q in (0, .07):
            m.beam(V(.20 + q, 1.02, .42), V(.20 + q, 1.92, -.72), .060, .018, "letters")
    for i in range(len(m.p)):
        m.p[i] = [q * k for q in m.p[i]]
    return m


def dame(seed, h=1.68, kid=False):
    """Promeneuse en manteau long à col de fourrure, cheveux aux épaules, sac à main, bottes hautes."""
    m = Mesh(seed)
    k = h / 1.68
    for s in (-1, 1):
        fz = .045 * s
        m.push((s * .075, 0, 0))
        ovale(m, [(.10, .050, .056, fz), (.26, .058, .064, fz), (.42, .066, .070, fz * .6), (.60, .070, .076, 0), (.80, .074, .078, 0)], "trousers", 10)
        ovale(m, [(0, .044, .112, fz + .040), (.05, .048, .118, fz + .040), (.10, .046, .080, fz + .015), (.30, .064, .070, fz), (.36, .070, .076, fz)], "shutter", 10, True, True)
        m.pop()
    ovale(m, [(.62, .186, .172, -.01), (.66, .184, .170, -.01), (.84, .174, .150, -.008), (1.00, .160, .122, -.005), (1.05, .152, .114, -.005), (1.10, .158, .118, -.005), (1.24, .176, .128, 0),
              (1.33, .172, .118, 0), (1.40, .120, .090, 0), (1.44, .070, .066, 0)], "coat", 16, True, True)
    ovale(m, [(1.045, .158, .120, -.005), (1.085, .158, .120, -.005)], "door", 14, True, True)
    ovale(m, [(1.36, .118, .108, .004), (1.40, .132, .120, .006), (1.45, .118, .108, .008), (1.485, .086, .082, .008)], "fabric_b", 12, True, True)
    m0 = len(m.p)
    for s in (-1, 1):
        hx = s * .232
        m.tube([V(s * .110, 1.345, 0), V(s * .170, 1.315, 0), V(s * .205, 1.23, -.004), V(s * .222, 1.07, -.010), V(hx, .91, .03)], [.044, .056, .054, .048, .042], "coat", 9)
        m.tube([V(hx, .915, .03), V(hx, .865, .04), V(hx * .99, .815, .05)], [.034, .040, .022], "tyre", 7)
    m.box(V(.205, .64, -.02), V(.255, .80, .16), "shutter", .012)
    m.tube([V(.23, .80, .0), V(.232, .87, .05), V(.23, .80, .13)], .008, "shutter", 5, False)
    for i in range(m0, len(m.x)):
        m.x[i] = (1., 1., 1.)
    ovale(m, [(1.43, .040, .046, .004), (1.47, .058, .070, .016), (1.52, .068, .084, .015), (1.58, .073, .089, .010), (1.64, .072, .086, .004)], "skin", 12)
    m.box(V(-.009, 1.525, .090), V(.009, 1.560, .113), "skin", .004)
    for s in (-1, 1):
        m.box(V(s * .027 - .007, 1.570, .086), V(s * .027 + .007, 1.583, .096), "tyre")
    ovale(m, [(1.36, .078, .034, -.080), (1.44, .092, .052, -.062), (1.54, .092, .076, -.034), (1.64, .088, .082, -.020)], "bark", 12, True, True)
    ovale(m, [(1.600, .088, .102, .000), (1.640, .091, .105, .000), (1.645, .084, .098, 0), (1.70, .076, .088, -.004), (1.745, .050, .058, -.008), (1.765, .012, .014, -.01)], "fabric_a", 12)
    for i in range(len(m.p)):
        m.p[i] = [q * k for q in m.p[i]]
    return m


def chien(seed=31):
    """Chien de montagne assis au bout de sa laisse, tourné vers +z."""
    m = Mesh(seed)
    m.tube([V(0, .16, -.20), V(0, .26, -.14), V(0, .40, .02), V(0, .52, .12)], [.10, .145, .125, .085], "bark", 10)
    m.tube([V(0, .50, .10), V(0, .62, .17), V(0, .64, .27)], [.075, .088, .060], "bark", 10)
    m.tube([V(0, .625, .24), V(0, .61, .345)], [.045, .032], "coat", 8)
    m.box(V(-.016, .612, .340), V(.016, .636, .358), "tyre", .004)
    m.tube([V(0, .30, .100), V(0, .43, .150), V(0, .52, .165)], [.05, .075, .05], "snow", 8)
    for s in (-1, 1):
        m.beam(V(s * .055, .68, .15), V(s * .088, .58, .16), .018, .045, "tyre")
        m.tube([V(s * .062, .36, .10), V(s * .062, .06, .13), V(s * .062, .03, .17)], [.040, .030, .034], "bark", 7)
        m.tube([V(s * .10, .13, -.16), V(s * .115, .06, .0), V(s * .115, .035, .06)], [.075, .045, .036], "bark", 7)
    m.tube([V(0, .10, -.27), V(.10, .05, -.38), V(.20, .06, -.36)], [.036, .034, .018], "bark", 7)
    ovale(m, [(.485, .092, .092, .105), (.515, .090, .090, .115)], "fabric_a", 10)
    return m


def bac(seed=32):
    """Bac en bois avec conifère nain, liseré de neige."""
    m = Mesh(seed)
    for i in range(4):
        m.box(V(-.42, .06 + i * .135, -.42), V(.42, .185 + i * .135, .42), "rail", .012)
    for x in (-1, 1):
        for z in (-1, 1):
            m.box(V(x * .43 - .035, 0, z * .43 - .035), V(x * .43 + .035, .64, z * .43 + .035), "rail", .008)
    snow_cap(m, V(0, .60, 0), .40, .40, .10)
    return m


def poubelle(seed=33):
    m = Mesh(seed)
    m.tube([V(0, .05, 0), V(0, .08, 0), V(0, .80, 0), V(0, .84, 0)], [.18, .22, .235, .20], "metal", 12)
    for k in range(12):
        a = k * math.tau / 12
        m.beam(V(math.sin(a) * .225, .12, math.cos(a) * .225), V(math.sin(a) * .24, .76, math.cos(a) * .24), .055, .020, "rail")
    m.tube([V(0, .98, 0), V(0, 1.03, 0)], [.26, .22], "metal", 12)
    for s in (-1, 1):
        m.beam(V(s * .19, .80, 0), V(s * .19, 1.0, 0), .025, .025, "metal")
    snow_cap(m, V(0, 1.02, 0), .20, .20, .09)
    return m


def panneau(seed=34):
    """Poteau de sentier : lames jaunes et blanches pointées dans plusieurs directions."""
    m = Mesh(seed)
    m.tube([V(0, 0, 0), V(0, 2.55, 0)], [.05, .045], "rail", 8)
    for i, (a, sl) in enumerate(((.3, "letters"), (3.5, "letters"), (1.9, "letters"))):
        d = V(math.sin(a), 0, math.cos(a))
        y = 2.35 - i * .26
        m.beam(V(0, y, 0) + d * .04, V(0, y, 0) + d * .86, .03, .17, sl)
        m.beam(V(0, y, 0) + d * .86, V(0, y, 0) + d * .97, .03, .09, sl)
        m.beam(V(0, y, 0) + d * .16, V(0, y, 0) + d * .68, .034, .030, "tyre")
    snow_cap(m, V(0, 2.55, 0), .07, .07, .08)
    return m


def passage(seed=35):
    """Panneau de passage piéton : poteau et carré bleu à triangle blanc."""
    m = Mesh(seed)
    m.tube([V(0, 0, 0), V(0, 2.75, 0)], .030, "metal", 7)
    m.box(V(-.30, 2.10, .032), V(.30, 2.70, .052), "shutter", .008)
    m.tri(V(-.20, 2.22, .0535), V(.20, 2.22, .0535), V(0, 2.60, .0535), "frame")
    m.box(V(-.29, 2.11, .020), V(.29, 2.69, .032), "metal", .004)
    snow_cap(m, V(0, 2.70, .04), .28, .03, .07)
    return m


def lampadaire():
    m = Mesh(4)
    m.tube([V(0, 0, 0), V(0, .10, 0), V(0, .55, 0), V(0, .62, 0)], [.15, .15, .10, .06], "metal", 10)
    m.tube([V(0, .6, 0), V(0, 3.55, 0)], [.055, .042], "metal", 8)
    m.tube([V(0, 3.0, 0), V(0, 3.08, 0)], [.08, .08], "metal", 8)
    m.beam(V(-.32, 3.15, 0), V(.32, 3.15, 0), .035, .035, "metal")
    m.tube([V(0, 3.55, 0), V(0, 3.62, 0)], [.05, .14], "metal", 6)
    m.tube([V(0, 3.62, 0), V(0, 4.02, 0)], [.115, .175], "lamp", 6, False)
    for k in range(6):
        d = V(math.cos(k * math.tau / 6), 0, math.sin(k * math.tau / 6))
        m.beam(V(0, 3.60, 0) + d * .13, V(0, 4.04, 0) + d * .19, .02, .02, "metal")
    m.tube([V(0, 4.03, 0), V(0, 4.10, 0), V(0, 4.26, 0), V(0, 4.42, 0)], [.24, .22, .06, .015], "metal", 6)
    snow_cap(m, V(0, 4.09, 0), .20, .20, .16)
    return m


def banc():
    m = Mesh(5)
    for i in range(3):
        m.box(V(-.85, .44, -.20 + i * .15), V(.85, .49, -.08 + i * .15), "rail", .01)
    for i in range(2):
        m.box(V(-.85, .62 + i * .16, -.30), V(.85, .74 + i * .16, -.25), "rail", .01)
    for s in (-1, 1):
        m.box(V(s * .65 - .03, 0, -.28), V(s * .65 + .03, .46, .22), "metal")
        m.box(V(s * .65 - .03, .4, -.31), V(s * .65 + .03, .92, -.26), "metal")
    snow_cap(m, V(0, .49, -.02), .80, .22, .13)
    return m


def guirlande(span=15.):
    """Guirlande lumineuse tendue au-dessus de la rue (le long de x)."""
    m = Mesh(6)
    y = lambda u: -1.15 * (1 - (2 * u - 1) ** 2)
    p = [V(-span / 2 + span * i / 20, y(i / 20), 0) for i in range(21)]
    m.tube(p, .012, "metal", 4, False)
    for i in range(1, 40):
        u = i / 40
        q = V(-span / 2 + span * u, y(u), 0)
        d = .12 + (.34 if i % 4 == 0 else .16 if i % 4 == 2 else 0)
        m.beam(q, q - UP * d, .010, .010, "metal")
        m.tube([q - UP * d, q - UP * (d + .04), q - UP * (d + .11)], [.018, .045, .008], "lamp", 5, False)
    return m


def buisson(seed):
    """Genévrier bas : mêmes rameaux que l'épicéa, en boule ; la neige vient de la matière."""
    return epicea(seed, h=1.15, tiers=6, per=13, segs=2, base=.12, spread=.70, trunk=4)


# ------------------------------------------------------------------------------------------------ relief
def _hash(i, j, s):
    n = (i * 374761393 + j * 668265263 + s * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.


def noise(x, z, s=0):
    x, z = np.asarray(x, float), np.asarray(z, float)
    i, j = np.floor(x).astype(np.int64), np.floor(z).astype(np.int64)
    f, g = x - i, z - j
    f, g = f * f * f * (f * (f * 6 - 15) + 10), g * g * g * (g * (g * 6 - 15) + 10)
    h = lambda a, b: _hash(a, b, s)
    return (h(i, j) * (1 - f) + h(i + 1, j) * f) * (1 - g) + (h(i, j + 1) * (1 - f) + h(i + 1, j + 1) * f) * g


def center(z):
    """Axe de la rue : légère courbe."""
    return 2.2 * np.sin((np.asarray(z, float) - 6) / 30.)


def smooth(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ridged(x, z, oct_=6, s=0):
    v, a, w = 0., .5, 1.
    for o in range(oct_):
        n = 1 - np.abs(2 * noise(x, z, s + o * 7) - 1)
        n = n * n * w
        w = np.clip(n * 1.6, 0, 1)
        v = v + n * a
        a *= .5
        x, z = x * 2.03 + 11.7, z * 2.03 - 5.3
    return v


def height(x, z):
    """Relief général : fond de vallée plat autour de la rue, versants boisés, haute chaîne au nord (-z)."""
    x, z = np.asarray(x, float), np.asarray(z, float)
    dx = np.abs(x - center(z))
    wx, wz = x + 90 * (noise(x / 260, z / 260, 5) - .5), z + 90 * (noise(x / 260, z / 260, 9) - .5)
    h = 26 * smooth(34, 150, dx) + .34 * np.maximum(0, dx - 90)
    n = np.maximum(0, -z - 95)
    h = h + n * .10 + 210 * smooth(60, 900, n)
    r = ridged(wx / 720 + 3.1, wz / 720 + 1.7, 7, 21)
    peak = np.exp(-(((x + 150) / 520) ** 2 + ((z + 1900) / 620) ** 2)) * 620 + np.exp(-(((x - 700) / 420) ** 2 + ((z + 1500) / 480) ** 2)) * 380 \
        + np.exp(-(((x + 1050) / 460) ** 2 + ((z + 1500) / 520) ** 2)) * 430
    m = smooth(120, 1300, n) + .55 * smooth(250, 900, dx)
    h = h + r * 620 * m + peak * smooth(200, 1300, n)
    h = h + (noise(x / 60, z / 60, 3) - .5) * 16 * smooth(20, 160, np.maximum(dx - 20, n))
    return h


def rue():
    """Sol proche : uv = (distance à l'axe, position le long de la rue) ; la matière est choisie par le shader."""
    m = Mesh(8)
    lat = [0, .8, 1.6, 2.4, 3.05, 3.22, 3.30, 3.42, 3.5, 4.3, 5.1, 5.7, 5.95, 6.3, 6.8, 7.5, 8.5, 10, 12, 14.5, 17.5, 21, 25, 30, 36, 43, 51, 60]
    lat = np.array([-q for q in lat[:0:-1]] + lat, float)
    zs = np.concatenate([np.arange(60, -70, -1.25), np.arange(-70, -112, -4.)])

    def y(d, z):
        a = abs(d)
        cx = float(center(z))
        if a <= 3.25:
            return -.0 + .05 * (1 - (a / 3.2) ** 2) - .05
        if a <= 3.36:
            return .13
        if a <= 5.75:
            return .13 + .012 * (a - 3.3)
        bank = math.exp(-((a - 6.35) / .55) ** 2) * (.18 + .55 * float(noise(z / 2.3 + d, d * .3, 4)))
        f = .16 + .20 * float(noise((cx + d) / 5, z / 5, 6)) * smooth(6, 9, a) + .9 * (float(noise((cx + d) / 17, z / 17, 8)) - .35) * float(smooth(13, 26, a))
        return f + bank + float(height(cx + d, z))

    m.surface(lambda i, j: V(float(center(zs[i])) + lat[j], y(lat[j], zs[i]), zs[i]), len(zs) - 1, len(lat) - 1, "ground",
              uv=lambda i, j: (lat[j], zs[i]), flip=True)
    return m


def montagnes(scale=20.):
    m = Mesh(9)
    ax = lambda a, b, k: np.sign(np.linspace(-1, 1, k)) * np.abs(np.linspace(-1, 1, k)) ** 1.35 * (b - a) / 2 + (a + b) / 2
    xs = ax(-1900, 1900, 131)
    zs = np.concatenate([np.linspace(130, -95, 14)[:-1], -95 - 2400 * np.linspace(0, 1, 118) ** 1.45])
    X, Z = np.meshgrid(xs, zs, indexing="ij")
    H = height(X, Z)
    inside = (np.abs(X - center(Z)) < 57) & (Z > -108)
    H = np.where(inside, -8., H)
    # Occlusion large : creux plus sombres.
    k = np.ones((9, 9)) / 81
    pad = np.pad(H, 4, mode="edge")
    bl = sum(pad[i:i + H.shape[0], j:j + H.shape[1]] * k[i, j] for i in range(9) for j in range(9))
    ao = np.clip(.88 + (H - bl) / 90, .45, 1.)
    m.surface(lambda i, j: V(xs[i], H[i, j], zs[j]) / scale, len(xs) - 1, len(zs) - 1, "ground",
              uv=lambda i, j: (0, 0), x=lambda i, j: float(ao[i, j]), flip=False)
    return m


def foret(seed=12, n=5200):
    """Positions (x, y, z, taille) des sapins : lisières proches puis versants."""
    g = np.random.default_rng(seed)
    out = []
    while len(out) < n:
        z = 40 - 1050 * g.random() ** 1.5
        x = (g.random() * 2 - 1) * (130 + .62 * (40 - z))
        dx = abs(x - float(center(z)))
        if dx < 27 and z > -100 or dx < 16 - .02 * z:
            continue
        if noise(x / 48, z / 48, 31) < .43:
            continue
        y = float(height(x, z))
        s = math.hypot(float(height(x + 4, z)) - y, float(height(x, z + 4)) - y) / 4
        if y > 270 + 60 * g.random() or s > 1.05:
            continue
        out.append((x, y - .3, z, 7.5 + 6 * g.random()))
    return np.array(out, "<f4")
