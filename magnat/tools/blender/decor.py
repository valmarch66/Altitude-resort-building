"""Décor de la rue témoin : arbres, véhicules, passants, mobilier, sol de la rue, montagnes et forêts."""
import math

import numpy as np

from batiments import snow_cap
from kit import UP, V, Mesh, unit


# ------------------------------------------------------------------------------------------------ arbres
LITE = False          # version lointaine des voitures et des passants


def epicea(seed, h=9., tiers=13, per=11, segs=3, base=.9, spread=.30, trunk=6, fat=1.):
    """Épicéa : étages de rameaux retombants, plus courts vers la cime. Feuillage à deux faces (matière sans élimination)."""
    m = Mesh(seed)
    g = m.rng
    m.tube([V(0, -.3, 0), V(0, h * .5, 0), V(0, h * .97, 0)], [h * .020, h * .012, .01], "bark", trunk, False)
    for t in range(tiers):
        f = t / (tiers - 1)
        y = base + (h - base) * f ** .92 * .97
        R = h * spread * (1 - f) ** .85 * (.92 + .16 * g.random()) + .12
        n = max(4, round(per * (1 - .55 * f)))
        a0 = g.random() * 6.28
        for k in range(n):
            a = a0 + math.tau * (k + .5 * (g.random() - .5)) / n
            d = V(math.cos(a), 0, math.sin(a))
            s = V(-d[2], 0, d[0])
            L = R * (.80 + .35 * g.random())
            droop = .30 + .22 * (1 - f)
            pt = lambda q: d * (L * q) + UP * (y + L * (.10 * q - droop * q ** 1.7 + .10 * max(0, q - .75)))
            wd = lambda q: fat * L * .34 * (math.sin(math.pi * min(1, .16 + q * .86)) ** .8) * (1 - .25 * q) + .015
            for i in range(segs):
                q0, q1 = i / segs, (i + 1) / segs
                c0, c1 = pt(q0), pt(q1)
                w0, w1 = wd(q0), wd(q1) if i < segs - 1 else 0.
                dz0, dz1 = UP * w0 * .55, UP * w1 * .55
                nn = unit(UP * .8 + d * .6)
                for sg in (1, -1):
                    q = [c0, c0 + s * w0 * sg - dz0, c1 + s * w1 * sg - dz1, c1]
                    sn = unit(nn + s * sg * .55)
                    uv = [(L * q0, 0), (L * q0, 1), (L * q1, 1), (L * q1, 0)]    # le shader y découpe les rameaux
                    if sg > 0:
                        q.reverse()
                        uv.reverse()
                    m.quad(*q, "foliage", uv, [unit(nn + s * sg * .2)] * 4 if False else [nn if j in ((0, 3)) else sn for j in range(4)])
    return m


def sapin_loin(seed):
    m = Mesh(seed)
    for i, (y, r, h) in enumerate(((.10, .235, .42), (.34, .18, .38), (.58, .12, .42))):
        for k in range(6):
            a, b = math.tau * (k + i * .5) / 6, math.tau * (k + 1 + i * .5) / 6
            p = lambda q, j: V(math.cos(q) * r, y + (.03 if j else -.02), math.sin(q) * r)
            m.tri(p(b, k % 2), p(a, 1 - k % 2), V(0, y + h, 0), "foliage", [(0, 0)] * 3)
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


# ------------------------------------------------------------------------------------------------ véhicules
def voiture(kind, seed=1):
    """kind : 'citadine', 'suv' ou 'fourgon'. Avant vers +z, sol à y = 0. Carrosserie en sections arrondies."""
    m = Mesh(seed)
    P = {"citadine": dict(L=4.0, W=1.76, belt=.92, roof=1.47, hood=.86, ws=(1.02, .30), rear=(-1.62, -1.28), wb=(1.24, -1.26), r=.315, gap=.22),
         "suv": dict(L=4.7, W=1.90, belt=1.08, roof=1.72, hood=1.03, ws=(1.18, .48), rear=(-2.12, -1.78), wb=(1.42, -1.40), r=.375, gap=.30),
         "fourgon": dict(L=5.2, W=1.98, belt=1.22, roof=2.12, hood=1.10, ws=(1.95, 1.18), rear=(-2.52, -2.44), wb=(1.72, -1.60), r=.355, gap=.26)}[kind]
    L, W, belt, roof_, hood, r = P["L"], P["W"], P["belt"], P["roof"], P["hood"], P["r"]
    zf, zr = L / 2, -L / 2
    lerp = lambda a, b, t: a + (b - a) * min(1, max(0, t))
    # Coque basse : sections superelliptiques le long de z.
    N, K = (10, 10) if LITE else (26, 20)
    zs = [zr + L * (.5 - .5 * math.cos(math.pi * i / N)) for i in range(N + 1)]

    def top(z):
        if z > P["ws"][0]:
            return lerp(belt, hood - .10, ((z - P["ws"][0]) / (zf - P["ws"][0])) ** 1.6)
        return belt

    def sec(i, j):
        z = zs[i]
        e = min((zf - z) / .55, (z - zr) / .40, 1)
        e = math.sqrt(max(0, 1 - (1 - max(e, 0)) ** 2))
        hw = W / 2 * (.80 + .20 * e) * (1 if 0 < i < N else .92)
        y1, y0 = top(z) - (1 - e) * .16, P["gap"] + (1 - e) * .10
        a = math.tau * j / K
        ca, sa = math.cos(a), math.sin(a)
        p = 3.6
        x = hw * abs(ca) ** (2 / p) * (1 if ca > 0 else -1)
        y = (y0 + y1) / 2 + (y1 - y0) / 2 * abs(sa) ** (2 / p) * (1 if sa > 0 else -1)
        x *= 1 - .05 * max(0, (y - y0) / (y1 - y0) - .55)
        return V(x, y, z)

    skirt = lambda i, j: "tyre" if math.sin(math.tau * (j + .5) / K) < -.80 else "paint"
    m.surface(sec, N, K, skirt, flip=True)
    for i, sg in ((0, -1), (N, 1)):
        c = (sec(i, 0) + sec(i, K // 2)) / 2
        for j in range(K):
            a, b = sec(i, j), sec(i, j + 1)
            m.tri(*((a, b, c) if sg > 0 else (b, a, c)), "paint")
    # Pavillon et vitrages.
    w0, w1 = W / 2 * .93, W / 2 * .77
    zb = [P["rear"][0], P["rear"][1], P["ws"][1], P["ws"][0]]       # bas arrière, haut arrière, haut avant, bas avant
    ny, nz = 5, 12

    def cab(i, j):                                                    # i : le long de z ; j : contour gauche -> toit -> droite
        t = i / nz
        s = j / (2 * ny + 6)
        prof = [(-w0, 0), (-lerp(w0, w1, .5) - .015, .5), (-w1 - .02, .86), (-w1 + .10, .985), (-w1 * .45, 1.02),
                (0, 1.03), (w1 * .45, 1.02), (w1 - .10, .985), (w1 + .02, .86), (lerp(w0, w1, .5) + .015, .5), (w0, 0)]
        x, k = prof[j]
        y = belt - .03 + (roof_ - belt + .03) * k
        kk = min(k, 1)
        za, zc = lerp(zb[0], zb[1], kk ** 1.15), lerp(zb[3], zb[2], kk ** .95)
        return V(x, y, za + (zc - za) * t)

    pil = {"citadine": (0, 5, 6, 11), "suv": (0, 4, 8, 11), "fourgon": (0, 1, 2, 3, 4, 5, 6, 7, 11)}[kind]

    def cslot(i, j):
        if 2 <= j <= 7:
            return "paint"
        return "paint" if i in pil and not (kind != "fourgon" and i not in (0, 11)) else ("tyre" if i in pil else "carglass")

    m.surface(cab, nz, 10, cslot, flip=False)
    for i, sg in ((0, -1), (nz, 1)):                                  # lunette arrière et pare-brise
        ring = [cab(i, j) for j in range(11)]
        cen = V(0, belt + (roof_ - belt) * .5, (ring[0][2] + ring[5][2]) / 2)
        inner = [cen + (q - cen) * .86 for q in ring]
        gl = "carglass" if not (kind == "fourgon" and sg < 0) else "paint"
        for j in range(10):
            a, b, c, d = ring[j], ring[j + 1], inner[j + 1], inner[j]
            m.quad(*((a, b, c, d) if sg < 0 else (b, a, d, c)), "tyre" if gl == "carglass" else "paint")
            m.tri(*((inner[j], inner[j + 1], cen) if sg < 0 else (inner[j + 1], inner[j], cen)), gl)
        a, b, c, d = ring[10], ring[0], inner[0], inner[10]
        m.quad(*((a, b, c, d) if sg < 0 else (b, a, d, c)), "tyre")
        m.tri(*((inner[10], inner[0], cen) if sg < 0 else (inner[0], inner[10], cen)), gl)
    # Roues, passages de roues, boucliers, feux, plaques, rétroviseurs.
    for z in P["wb"]:
        for s in (-1, 1):
            x = s * (W / 2 - .10)
            if LITE:
                m.tube([V(x - s * .10, r, z), V(x + s * .115, r, z)], r, "tyre", 9)
                m.tube([V(x + s * .11, r, z), V(x + s * .125, r, z)], [r * .6, r * .5], "chrome", 6)
                continue
            arc = [V(s * (W / 2 + .012), r + (r + .07) * math.sin(math.pi * k / 12), z + (r + .07) * math.cos(math.pi * k / 12)) for k in range(13)]
            c = V(s * (W / 2 + .012), r, z)
            for a, b in zip(arc, arc[1:]):
                m.tri(*((a, b, c) if s < 0 else (b, a, c)), "tyre")
            m.tube([V(x - s * .10, r, z), V(x + s * .085, r, z), V(x + s * .125, r, z)], [r, r, r * .90], "tyre", 18)
            m.tube([V(x + s * .11, r, z), V(x + s * .132, r, z)], [r * .66, r * .60], "chrome", 12)
            for k in range(5):
                a = math.tau * k / 5
                d = V(0, math.sin(a), math.cos(a))
                m.obox(V(x + s * .136, r, z) + d * r * .38, (V(1, 0, 0), d, np.cross(V(1, 0, 0), d)), (.006, r * .16, r * .09), "tyre")
    y = P["gap"] + .16
    m.box(V(-W * .40, y - .10, zf - .10), V(W * .40, y + .10, zf + .03), "tyre", .03)
    m.box(V(-W * .28, hood - .34, zf - .10), V(W * .28, hood - .22, zf + .012), "tyre", .01)
    m.box(V(-.26, y - .06, zf), V(.26, y + .06, zf + .045), "letters" if False else "snow")
    m.box(V(-W * .40, y - .10, zr - .03), V(W * .40, y + .10, zr + .10), "tyre", .03)
    m.box(V(-.26, y + .20, zr - .02), V(.26, y + .32, zr + .05), "snow")
    for s in (-1, 1):
        m.box(V(s * W * .30, hood - .36, zf - .22), V(s * W * .455, hood - .20, zf - .045), "headlight", .03)
        yt = belt - .22 if kind != "fourgon" else belt - .1
        m.box(V(s * W * .36, yt - (.10 if kind == "citadine" else .22), zr + .02), V(s * W * .462, yt + .06, zr + .16), "taillight", .02)
        m.box(V(s * (W / 2 - .02), belt + .02, P["ws"][0] - .42), V(s * (W / 2 + .17), belt + .17, P["ws"][0] - .30), "paint", .03)
        m.box(V(s * (W / 2 - .012), belt - .20, -.05), V(s * (W / 2 + .010), belt - .17, .14), "chrome")
    if kind == "suv":
        for s in (-1, 1):
            m.beam(V(s * .66, roof_ + .05, -1.5), V(s * .66, roof_ + .05, .35), .04, .05, "tyre")
        for z in (-1.1, -.1):
            m.beam(V(-.70, roof_ + .09, z), V(.70, roof_ + .09, z), .06, .03, "chrome")
        m.box(V(-.42, roof_ + .11, -1.75), V(.34, roof_ + .42, .35), "tyre", .10)
    if kind == "fourgon":
        m.box(V(-.012, .45, zr - .012), V(.012, roof_ - .15, zr + .05), "tyre")
    m.push((0, roof_ + (.43 if kind == "suv" else .015), (zb[1] + zb[2]) / 2))
    snow_cap(m, V(-.04 if kind == "suv" else 0, 0, -.1 if kind == "suv" else 0), .36 if kind == "suv" else w1 * .86,
             1.0 if kind == "suv" else (zb[2] - zb[1]) / 2 * .93, .10 if kind == "suv" else .15, 3 if LITE else 8)
    m.pop()
    return m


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
