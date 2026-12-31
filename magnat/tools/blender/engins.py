"""Véhicules, train et remontées mécaniques du kit alpin. Tout est dessiné pour le jeu : aucun modèle ni marque réels."""
import math

import numpy as np

from batiments import snow_cap
from kit import UP, V, Mesh, unit

LITE = False          # version lointaine
smooth = lambda a, b, t: (lambda q: q * q * (3 - 2 * q))(min(1., max(0., (t - a) / (b - a))))
lerp = lambda a, b, t: a + (b - a) * t


def loft(m, zs, sec, slot, caps=("paint", "paint")):
    """Carrosserie tendue entre des sections : sec(z) -> demi-contour [(x, y)...] du bas de caisse à l'axe du toit."""
    H = [sec(z) for z in zs]
    K = len(H[0])
    full = [[V(x, y, z) for x, y in h] + [V(-x, y, z) for x, y in h[-2::-1]] for h, z in zip(H, zs)]
    n = len(full[0]) - 1
    side = lambda j: j if j < K - 1 else n - 1 - j
    m.surface(lambda i, j: full[i][j], len(zs) - 1, n, lambda i, j: slot((zs[i] + zs[i + 1]) / 2, side(j)), flip=True)
    for i, sg in ((0, -1), (len(zs) - 1, 1)):
        ring = full[i]
        for j in range(K - 1):                       # chaque extrémité : bandes horizontales entre les deux flancs
            a, b, c, d = ring[j], ring[n - j], ring[n - j - 1], ring[j + 1]
            sl = caps[0 if sg < 0 else 1]
            sl = sl(j) if callable(sl) else sl
            m.quad(*((b, a, d, c) if sg > 0 else (a, b, c, d)), sl)


def roue(m, x, y, z, r, s, w=.21):
    """Roue : pneu bombé, jante claire à cinq branches doubles. s : côté extérieur (-1 ou 1)."""
    if LITE:
        m.tube([V(x - s * w, y, z), V(x, y, z)], r, "tyre", 10)
        m.tube([V(x - s * .02, y, z), V(x + s * .008, y, z)], [r * .62, r * .55], "chrome", 7)
        return
    m.tube([V(x - s * w, y, z), V(x - s * .03, y, z), V(x, y, z), V(x + s * .004, y, z)], [r * .97, r, r * .95, r * .70], "tyre", 22)
    m.tube([V(x - s * .05, y, z), V(x + s * .010, y, z)], [r * .70, r * .68], "tyre", 18)
    m.tube([V(x + s * .006, y, z), V(x + s * .014, y, z)], [r * .20, r * .15], "chrome", 10)
    for k in range(10):
        a = math.tau * (k // 2) / 5 + (.17 if k % 2 else -.17)
        d = V(0, math.sin(a), math.cos(a))
        m.obox(V(x + s * .012, y, z) + d * r * .40, (V(1, 0, 0), d, np.cross(V(1, 0, 0), d)), (.008, r * .30, r * .055), "chrome")


CARS = {
    "citadine": dict(L=4.05, W=1.78, gap=.20, r=.325, wb=(1.27, -1.27), belt=(.90, .98), nose=.66, hood=.90, cowl=1.00, wst=.18, roof=1.48, rt=-1.36, rb=-1.92, deck=.96, tail=.74,
                     doors=(.92, -.16, -1.02), pil=(-.16, -1.02)),
    "suv": dict(L=4.65, W=1.92, gap=.26, r=.385, wb=(1.44, -1.42), belt=(1.04, 1.12), nose=.82, hood=1.06, cowl=1.16, wst=.30, roof=1.74, rt=-1.72, rb=-2.18, deck=1.12, tail=.90,
                doors=(1.02, -.12, -1.14), pil=(-.12, -1.14)),
    "break": dict(L=4.75, W=1.84, gap=.19, r=.335, wb=(1.46, -1.42), belt=(.88, .98), nose=.64, hood=.88, cowl=1.12, wst=.26, roof=1.47, rt=-1.66, rb=-2.24, deck=.98, tail=.74,
                  doors=(.98, -.14, -1.14), pil=(-.14, -1.14)),
    "fourgon": dict(L=5.3, W=2.02, gap=.24, r=.36, wb=(1.78, -1.62), belt=(1.16, 1.20), nose=.92, hood=1.18, cowl=1.98, wst=1.26, roof=2.18, rt=-2.52, rb=-2.60, deck=1.20, tail=1.0,
                    doors=(1.62, .62, -.72), pil=(.62,)),
}


def voiture(kind, seed=1):
    """Carrosserie en une seule peau : capot, pare-brise, pavillon et hayon suivent un même profil, les passages de roue
    sont de vraies ouvertures. Avant vers +z, sol à y = 0."""
    m = Mesh(seed)
    C = CARS[kind]
    L, W, gap, r = C["L"], C["W"], C["gap"], C["r"]
    zf, zr = L / 2, -L / 2
    R = r + .065
    van = kind == "fourgon"
    zcow = C["cowl"]                                # pied de pare-brise

    def belt(z):
        return lerp(C["belt"][1], C["belt"][0], smooth(zr, zf, z))

    def top(z):
        """Profil dans l'axe : capot, pare-brise, pavillon bombé, lunette, coffre."""
        if z >= zcow:
            t = (z - zcow) / (zf - zcow)
            return lerp(C["hood"], C["nose"], t ** 2.2)
        if z >= C["wst"]:
            t = (zcow - z) / (zcow - C["wst"])
            return lerp(C["hood"], C["roof"] - .045, t ** .86)
        if z >= C["rt"]:
            t = (C["wst"] - z) / (C["wst"] - C["rt"])
            return C["roof"] - .045 + .05 * math.sin(math.pi * min(1, .25 + t * .75)) - .05 * t ** 3
        if z >= C["rb"]:
            t = (C["rt"] - z) / (C["rt"] - C["rb"])
            return lerp(C["roof"] - .06, C["deck"], t ** 1.15)
        t = (C["rb"] - z) / max(C["rb"] - zr, .01)
        return lerp(C["deck"], C["tail"] + .10, t ** 2)

    def low(z):
        y = gap + .10 * smooth(zf - .35, zf, z) + .12 * smooth(zr + .35, zr, z)
        for c in C["wb"]:
            if abs(z - c) < R:
                y = max(y, r + math.sqrt(R * R - (z - c) ** 2))
        return y

    def sec(z):
        e = min((zf - z) / .62, (z - zr) / .42, 1.)
        e = math.sqrt(max(0., 1 - (1 - max(e, 0.)) ** 2))
        hw = W / 2 * (.80 + .20 * e)
        arch = max(math.exp(-((z - c) / (R * .9)) ** 4) for c in C["wb"])
        fl = hw * (1 + .022 * arch)                  # ailes légèrement galbées
        H, b, y0 = top(z), belt(z), low(z)
        b = min(b, H - .015)
        cab = smooth(.0, .34, H - b)                 # 0 : capot, 1 : habitacle
        yb = max(y0, gap + .02)
        mid = max(lerp(yb, b, .46), y0 + .004)
        sh = max(lerp(yb, b, .80), y0 + .008)
        wx = (.905, .80 if van else .735, .77 if van else .675, .36, 0)
        hx = (.90, .76, .58, .30, 0)
        cy = (.05, .84, .955, 1., 1.012)
        hy = (.25, .60, .80, .96, 1.)
        up = [(hw * lerp(hx[k], wx[k], cab), b + (H - b) * lerp(hy[k], cy[k], cab)) for k in range(5)]
        return [(hw * .90, y0), (fl * .985, y0 + .05 * (1 - arch)), (fl, mid), (fl * .985, sh), (hw * .945, b)] + up

    zs = {zf, zr, zf - .06, zf - .16, zf - .30, zr + .05, zr + .14, zr + .28, zcow, C["wst"], C["rt"], C["rb"], (zcow + C["wst"]) / 2, (C["rt"] + C["rb"]) / 2, (zf + zcow) / 2,
          zcow - .05, C["wst"] + .05, C["rt"] - .04, C["rb"] + .05}
    for c in C["wb"]:
        for k in range(-3, 4) if LITE else range(-6, 7):
            zs.add(c + R * math.sin(math.pi / 2 * k / (3 if LITE else 6)) * 1.0001)
    seams = () if LITE else C["doors"]
    for d in seams:
        zs |= {d - .007, d + .007}
    for p in C["pil"]:
        zs |= {p - .045, p + .045}
    if not LITE:
        zs |= {lerp(C["rt"], C["wst"], k / 6) for k in range(1, 6)}
    zs = sorted(zs)
    zs = [z for i, z in enumerate(zs) if i == 0 or z - zs[i - 1] > .004]
    w0, w1 = C["rt"] + .12, C["wst"] + .30           # vitres latérales

    def slot(z, j):
        if j == 0:
            return "tyre"
        if j <= 3 and any(abs(z - d) < .007 for d in seams):
            return "tyre"
        if j in (2, 3) and z > zf - .30 and j == 3:
            return "headlight"
        if j in (2, 3) and z < zr + .14 and (j == 2 or not van):
            return "taillight"
        glass_side = (van and C["wst"] - .72 < z < zcow - .12 or not van and w0 < z < w1)
        if j == 5 and glass_side:
            return "tyre" if any(abs(z - p) < .045 for p in C["pil"]) else "carglass"
        if j >= 6 and C["wst"] < z < zcow:           # pare-brise et joint noir
            return "carglass" if j >= 7 or van else "paint"
        if j >= 7 and C["rb"] + .05 < z < C["rt"] - .04 and not van:
            return "carglass"
        return "paint"

    grille = lambda j: "tyre" if j in (0, 1) else "paint"
    loft(m, zs, sec, slot, (grille, grille))
    for z in C["wb"]:
        for s in (-1, 1):
            m.box(V(s * (W / 2 - .34), .16, z - R), V(s * (W / 2 - .09), r + R - .01, z + R), "tyre") if not LITE else None
            roue(m, s * (W / 2 - .015), r, z, r, s)
    m.box(V(-W * .36, gap + .02, zr + .3), V(W * .36, gap + .22, zf - .3), "tyre")
    if LITE:
        return m
    # Calandre, plaques, feux de jour, poignées, rétroviseurs, essuie-glaces, antenne.
    ny = C["nose"]
    m.box(V(-W * .27, ny - .235, zf - .04), V(W * .27, ny - .12, zf + .012), "tyre", .02)
    for k in range(3):
        m.box(V(-W * .25, ny - .218 + .032 * k, zf + .010), V(W * .25, ny - .208 + .032 * k, zf + .018), "chrome")
    m.box(V(-.26, gap + .13, zf - .01), V(.26, gap + .24, zf + .022), "frame")
    m.box(V(-.26, C["tail"] - .14, zr - .022), V(.26, C["tail"] - .03, zr + .01), "frame")
    m.box(V(-W * .34, gap + .10, zr - .015), V(W * .34, gap + .26, zr + .04), "tyre", .02)
    for s in (-1, 1):
        hw = W / 2
        zm = C["wst"] + .34 if not van else zcow - .22
        b = belt(zm)
        m.beam(V(s * hw * .90, b + .05, zm), V(s * (hw + .10), b + .10, zm), .05, .04, "tyre")
        m.box(V(s * (hw + .05), b + .06, zm - .07), V(s * (hw + .22), b + .21, zm + .06), "paint", .035)
        for d in C["doors"][1:]:
            m.box(V(s * (hw - .02), b - .17, d + .08), V(s * (hw + .016), b - .135, d + .26), "chrome", .008)
        m.tube([V(s * W * .22, gap + .02, zr + .02), V(s * W * .22, gap + .02, zr - .05)], .035, "chrome", 8)
    m.beam(V(0, top(-1.1) + .02, C["rt"] + .22), V(0, top(-1.1) + .16, C["rt"] + .10), .02, .02, "tyre")
    if kind in ("suv", "break"):
        for s in (-1, 1):
            m.beam(V(s * W * .345, C["roof"] + .02, C["rt"] + .15), V(s * W * .345, C["roof"] + .02, C["wst"] - .1), .035, .035, "chrome")
    if kind == "break":                              # coffre de toit effilé et paire de skis
        for z in (-1.05, -.10):
            m.beam(V(-W * .345, C["roof"] + .07, z), V(W * .345, C["roof"] + .07, z), .06, .03, "tyre")
        rings = [(-1.72, .05, .05), (-1.60, .24, .13), (-1.2, .31, .17), (-.4, .31, .17), (.10, .24, .12), (.34, .06, .03)]
        m.surface(lambda i, j: V(-.24 + rings[i][1] * math.cos(math.tau * j / 14), C["roof"] + .24 + rings[i][2] * math.sin(math.tau * j / 14), rings[i][0]), 5, 14, "tyre", flip=True)
        for q in (.32, .44):
            m.beam(V(q, C["roof"] + .11, -1.45), V(q, C["roof"] + .11, .30), .075, .02, "fabric_a")
            m.beam(V(q, C["roof"] + .11, .30), V(q, C["roof"] + .19, .46), .075, .02, "fabric_a")
    if kind == "suv":
        for q in (-.36, -.22, .1, .24):
            m.beam(V(q, C["roof"] + .09, -1.35), V(q, C["roof"] + .09, .32), .085, .02, "fabric_a" if q < 0 else "chrome")
        for z in (-1.0, 0.0):
            m.beam(V(-W * .345, C["roof"] + .06, z), V(W * .345, C["roof"] + .06, z), .06, .03, "tyre")
    return m


def fenetre(m, x, y0, y1, z0, z1, s, k):
    """Baie vitrée latérale (s : côté) avec joint sombre ; pièce éclairée derrière la vitre."""
    q = [V(s * x, y0, z0), V(s * x, y0, z1), V(s * x, y1, z1), V(s * x, y1, z0)]
    w = abs(z1 - z0)
    uv = [(0, 0), (w, 0), (w, 1.25), (0, 1.25)]
    if s > 0:
        q = [q[1], q[0], q[3], q[2]]
    m.quad(*q, "glass", uv, x=(.11 + .37 * k) % .9)


def caisse(m, L, W, H, y0, bow, band, nose=0., tail=0., slots=("paint", "frame", "paint", "snow")):
    """Longue caisse arrondie (bus, voiture de train). band : (bas, haut) du bandeau vitré ; nose, tail : fuite des bouts."""
    zf, zr = L / 2, -L / 2

    def sec(z):
        fz = smooth(zf - max(nose, .5), zf, z)
        rz = smooth(zr + max(tail, .5), zr, z)
        t = max(fz, rz)
        hw = W / 2 * (1 - bow * t ** 2.2)
        dh = (.16 if nose < .8 else H * .30) * fz ** 2.4 + (.16 if tail < .8 else H * .30) * rz ** 2.4
        top = H - dh
        b0, b1 = band[0], min(band[1], top - .22)
        return [(hw * .93, y0), (hw * .995, y0 + .10), (hw, y0 + .55), (hw, b0), (hw * .985, b1), (hw * .95, top - .12), (hw * .80, top - .025), (hw * .42, top + .02), (0, top + .035)]
    n = 7 if LITE else 14
    e = max(nose, tail, .5)
    zs = sorted({zr + e * (1 - math.cos(math.pi / 2 * k / n)) for k in range(n + 1)} | {zf - e * (1 - math.cos(math.pi / 2 * k / n)) for k in range(n + 1)}
                | set(np.linspace(zr + e, zf - e, 3 if LITE else 8)))
    zs = [z for i, z in enumerate(zs) if i == 0 or z - zs[i - 1] > .003]
    return zs, sec


def bus(seed=5):
    """Navette de station, 7,6 m : caisse arrondie, grandes baies, girouette lumineuse, porte vitrée côté droit."""
    m = Mesh(seed)
    L, W, H = 7.6, 2.28, 2.95
    zs, sec = caisse(m, L, W, H, .34, .16, (1.28, 2.32), .55, .35)
    zf, zr = L / 2, -L / 2

    def slot(z, j):
        if j == 0:
            return "tyre"
        if j == 3:
            return "tyre"
        if j == 1:
            return "frame"
        return "paint"
    loft(m, zs, sec, slot, (lambda j: "carglass" if j == 3 else "paint", lambda j: "carglass" if j in (2, 3) else ("tyre" if j < 1 else "paint")))
    x = W / 2 + .006
    for s in (-1, 1):
        zz = [-3.25, -2.15, -1.05, .05, 1.15, 2.25]
        for k, z in enumerate(zz):
            fenetre(m, x, 1.34, 2.22, z + .05, z + 1.02, s, k + (3 if s > 0 else 0))
        for z in (2.32, -2.15):
            m.tube([V(s * (W / 2 - .30), .46, z), V(s * (W / 2 + .012), .46, z)], .56, "tyre", 9 if LITE else 20)
            roue(m, s * (W / 2 + .03), .46, z, .46, s, .28)
        m.box(V(s * (W / 2 - .42), .72, zf - .05), V(s * (W / 2 - .14), .88, zf + .015), "headlight", .03)
        m.box(V(s * (W / 2 - .30), .80, zr - .015), V(s * (W / 2 - .12), 1.20, zr + .05), "taillight", .02)
        if not LITE:
            m.beam(V(s * (W / 2 - .1), 2.35, zf - .1), V(s * (W / 2 + .16), 2.20, zf + .16), .04, .04, "tyre")
            m.box(V(s * (W / 2 + .08), 1.78, zf + .10), V(s * (W / 2 + .24), 2.16, zf + .18), "tyre", .03)
    for z in (1.42, -1.28):                          # portes côté trottoir (droite : -x quand on roule vers +z)
        m.box(V(-x - .012, .42, z - .02), V(-x, 2.26, z + .02), "tyre")
        fenetre(m, x + .010, .50, 1.26, z - .50, z - .03, -1, 2)
        fenetre(m, x + .010, .50, 1.26, z + .03, z + .50, -1, 5)
    m.box(V(-.78, 2.40, zf - .16), V(.78, 2.64, zf - .02), "lamp", .02)
    m.box(V(-.26, .50, zf - .02), V(.26, .61, zf + .02), "frame")
    m.box(V(-.80, 2.90, -2.7), V(.80, 3.16, -.6), "frame", .10)
    if not LITE:                                     # casiers à skis à l'arrière
        for q in (-.55, -.18, .18, .55):
            m.beam(V(q, .95, zr - .10), V(q * .9, 2.35, zr - .16), .10, .05, "chrome")
        m.beam(V(-.8, 1.0, zr - .10), V(.8, 1.0, zr - .10), .06, .06, "tyre")
    return m


def train(front, seed=6):
    """Voiture de l'automotrice de montagne (14 m). front : voiture de tête à nez incliné vers +z."""
    m = Mesh(seed)
    L, W, H, y0 = 14., 2.65, 3.75, .75
    zs, sec = caisse(m, L, W, H, y0, .20 if front else .05, (1.78, 2.86), 2.3 if front else .2, .2)
    zf, zr = L / 2, -L / 2

    def slot(z, j):
        if j == 0:
            return "tyre"
        if front and z > zf - 1.55 and j in (3, 4) or front and z > zf - 1.9 and 5 <= j and z < zf - .25:
            return "carglass"
        if j == 1:
            return "frame"
        if j == 3:
            return "tyre" if z < zf - (2.2 if front else 0) else "paint"
        if j >= 6:
            return "chrome"
        return "paint"
    loft(m, zs, sec, slot, ("tyre", (lambda j: "carglass" if j in (3, 4) else ("tyre" if j == 0 else "paint")) if front else "tyre"))
    x = W / 2 + .008
    n = 7 if front else 8
    for s in (-1, 1):
        for k in range(n):
            z = zr + .55 + k * 1.52
            if k in (2, 5):                          # portes louvoyantes
                m.box(V(s * (x - .005), .92, z - .02), V(s * (x + .015), 3.0, z + 1.32), "frame")
                fenetre(m, x + .020, 1.55, 2.86, z + .10, z + .60, s, k)
                fenetre(m, x + .020, 1.55, 2.86, z + .70, z + 1.20, s, k + 4)
                continue
            fenetre(m, x, 1.84, 2.80, z, z + 1.32, s, k + (4 if s > 0 else 0))
    for z in (zr + 2.2, zf - (3.0 if front else 2.2)):   # bogies
        m.box(V(-1.05, .34, z - 1.35), V(1.05, .80, z + 1.35), "tyre", .06)
        for dz in (-.85, .85):
            for s in (-1, 1):
                m.tube([V(s * .66, .42, z + dz), V(s * .80, .42, z + dz)], .42, "metal", 8 if LITE else 16)
                if not LITE:
                    m.tube([V(s * .80, .42, z + dz), V(s * .83, .42, z + dz)], [.24, .20], "chrome", 10)
    m.box(V(-1.1, .46, -1.9), V(1.1, .80, 1.7), "tyre", .08)
    if front:
        for s in (-1, 1):
            m.box(V(s * .62, 1.12, zf - .22), V(s * .94, 1.28, zf + .02), "headlight", .03)
            m.box(V(s * .62, .98, zf - .20), V(s * .94, 1.05, zf + .02), "taillight", .01)
        m.box(V(-.22, 2.96, zf - 1.25), V(.22, 3.06, zf - .98), "headlight", .03)
        m.box(V(-.9, .42, zf - .5), V(.9, .74, zf + .05), "tyre", .08)      # chasse-neige
    m.box(V(-.75, H + .0, -3.6), V(.75, H + .22, .6), "frame", .08)
    if not front:
        for s in (-1, 1):                            # pantographe
            m.beam(V(s * .45, H + .20, 2.0), V(s * .38, H + .78, 3.1), .05, .05, "metal")
            m.beam(V(s * .38, H + .78, 3.1), V(s * .30, H + 1.38, 2.2), .04, .04, "metal")
        m.beam(V(-.85, H + 1.40, 2.2), V(.85, H + 1.40, 2.2), .09, .05, "metal")
    m.box(V(-1.05, .95, zr - .30), V(1.05, 3.35, zr + .02), "tyre")          # soufflet
    return m


# ------------------------------------------------------------------------------------------------ remontées
def skieur(m, at, yaw=0., pose="ski", slots=("coat", "trousers", "fabric_a"), k=1.):
    """Skieur. pose « ski » : fléchi, bâtons en arrière ; « assis » : sur un siège, skis pendants ; « debout »."""
    from decor import ovale
    a, b, c = slots
    st = len(m.p)
    m.push(at, yaw)
    sit = pose == "assis"
    hip = V(0, .55 if sit else (.70 if pose == "ski" else .88), -.02 if sit else -.10)
    if sit:
        hip = V(0, 0.10, -.12)
    lean = .10 if sit else (.42 if pose == "ski" else .08)
    sides = 6 if LITE else 10
    for s in (-1, 1):
        h = hip + V(s * .10, 0, 0)
        knee = V(s * .13, .02, .34) if sit else V(s * .13, .46 if pose == "ski" else .50, .16 if pose == "ski" else .02)
        ank = V(s * .13, -.42, .40) if sit else V(s * .13, .14, 0)
        m.tube([h, (h + knee) / 2 + V(0, .02, 0), knee, (knee + ank) / 2 - V(0, 0, .02), ank], [.105, .10, .078, .082, .066], b, sides)
        m.tube([ank + V(0, .10, -.01), ank, ank + V(0, -.10, .02), ank + V(0, -.12, .16)], [.075, .082, .080, .05], "tyre", sides)
        y = ank[1] - .155
        z0, z1 = ank[2] - .70, ank[2] + .82
        m.beam(V(s * .13, y, z0), V(s * .13, y, z1 - .16), .085, .025, "chrome")
        m.beam(V(s * .13, y, z1 - .16), V(s * .13, y + .11, z1), .075, .022, c)
    d = unit(V(0, 1, math.tan(lean)))
    T = lambda q: hip + d * q
    pts = [(-.06, .15, .115), (.08, .155, .12), (.25, .165, .125), (.40, .185, .125), (.50, .165, .115), (.57, .085, .08)]
    n = 7 if LITE else 14
    ax = V(1, 0, 0)
    nz = np.cross(ax, d)
    m.surface(lambda i, j: T(pts[i][0]) + ax * pts[i][1] * math.cos(math.tau * j / n) + nz * pts[i][2] * math.sin(math.tau * j / n), 5, n, a, flip=False)
    head = T(.76) + V(0, .01, .02)
    m.tube([T(.54), T(.66)], [.07, .06], c, sides)
    rr = [(-.13, .06), (-.09, .105), (0, .128), (.07, .115), (.115, .07), (.135, .01)]
    m.surface(lambda i, j: head + V(math.cos(math.tau * j / n) * rr[i][1], rr[i][0], math.sin(math.tau * j / n) * rr[i][1] * 1.12), 5, n, lambda i, j: c if i > 1 else "skin", flip=False)
    m.box(head + V(-.085, -.045, .075), head + V(.085, .025, .142), "carglass", .02)
    for s in (-1, 1):
        sh = T(.47) + V(s * .185, 0, 0)
        if sit:
            el, ha = sh + V(s * .05, -.27, .10), sh + V(s * -.02, -.30, .34)
        elif pose == "ski":
            el, ha = sh + V(s * .13, -.22, .06), sh + V(s * .12, -.30, .32)
        else:
            el, ha = sh + V(s * .06, -.27, -.02), sh + V(s * .08, -.42, .20)
        m.tube([sh - V(s * .04, 0, 0), sh, (sh + el) / 2, el, ha], [.055, .072, .064, .058, .044], a, sides)
        m.tube([ha - V(0, 0, .02), ha + V(0, 0, .08)], [.052, .035], "tyre", 6)
        if not sit:
            tip = ha + (V(s * .10, -.52, -.75) if pose == "ski" else V(s * .02, -ha[1] + .02, .05))
            m.beam(ha + V(0, .06, .03), tip, .018, .018, "chrome")
    m.pop()
    if k != 1.:
        o = np.asarray(at, float)
        for i in range(st, len(m.p)):
            m.p[i] = [o + (q - o) * k for q in m.p[i]]


def siege(places, full, seed=7):
    """Siège suspendu, origine à la pince du câble : suspente galbée, assise garnie, dossier, garde-corps, repose-skis."""
    m = Mesh(seed)
    w = .56 * places / 2 + .06
    ys = -3.35
    m.box(V(-.10, -.10, -.22), V(.10, .12, .22), "metal", .03)
    P = [V(0, 0, 0), V(0, -.55, -.10), V(0, -1.25, -.42), V(0, -1.75, -.46)]
    m.tube(P, .055, "chrome", 6 if LITE else 10)
    m.beam(V(-w, -1.78, -.46), V(w, -1.78, -.46), .09, .09, "chrome")
    for s in (-1, 1):
        m.tube([V(s * w, -1.78, -.46), V(s * w, -2.7, -.50), V(s * w, ys - .02, -.34), V(s * w, ys - .06, .28)], .035, "chrome", 5 if LITE else 8)
        m.tube([V(s * (w - .02), -2.62, -.46), V(s * (w - .02), -2.72, .10), V(s * (w - .02), -2.86, .42)], .024, "metal", 5)
    for k in range(places):
        x = (k - (places - 1) / 2) * .56
        m.box(V(x - .255, ys - .05, -.36), V(x + .255, ys + .07, .20), "tyre", .05)
        m.box(V(x - .255, ys + .10, -.50), V(x + .255, ys + .66, -.38), "paint", .05)
    m.beam(V(-w, -2.86, .42), V(w, -2.86, .42), .05, .05, "metal")
    for x in ((-.56, .56) if places > 2 else (0,)):
        m.beam(V(x, -2.86, .42), V(x, ys - .52, .56), .035, .035, "metal")
        m.beam(V(x - .28, ys - .52, .56), V(x + .28, ys - .52, .56), .05, .05, "metal")
    if full:
        looks = [("coat", "trousers", "fabric_a"), ("shutter", "tyre", "fabric_b"), ("fabric_a", "coat", "tyre"), ("door", "trousers", "coat")]
        for k in range(places):
            if places > 2 and k == 3 and full == 1:
                continue
            skieur(m, V((k - (places - 1) / 2) * .56, ys + .02, .02), 0, "assis", looks[k])
    return m


def perche(seed=14):
    """Perche de téléski de longueur 1, étirée par le jeu : enrouleur au câble, canne et sellette."""
    m = Mesh(seed)
    m.tube([V(-.10, -.02, 0), V(.10, -.02, 0)], .16, "paint", 10)
    m.tube([V(0, 0, 0), V(0, -.96, 0)], .026, "chrome", 5)
    m.tube([V(0, -.985, 0), V(0, -.96, 0)], [.17, .17], "tyre", 10)
    return m


def cabine(seed=8):
    """Télécabine de luxe, sœur de celle de l'accueil (gondole.py) : laque carmin, filets dorés, montants fins, grandes vitres,
    toit enneigé et skis au râtelier. Origine à la pince."""
    m = Mesh(seed)
    m.box(V(-.12, -.10, -.40), V(.12, .06, .40), "metal", .03)
    m.box(V(-.08, .04, -.22), V(.08, .16, .22), "paint", .03)
    m.tube([V(0, -.02, 0), V(.24, .02, 0), V(.37, -.16, .04), V(.37, -.72, .30), V(.24, -1.05, .40), V(0, -1.38, .16), V(0, -1.62, 0), V(0, -1.86, 0)], .055, "metal", 6 if LITE else 10)
    base = -4.14
    prof = [(0., .56), (.04, .74), (.14, .86), (.34, .935), (.62, .975), (.80, .99), (.84, 1.012), (.86, .985), (2.02, .925), (2.04, .955), (2.09, .92), (2.24, .84), (2.34, .72), (2.42, .52)]
    n = 16 if LITE else 40

    def ring(r, y):
        def g(a):
            ca, sa = math.cos(a), math.sin(a)
            p = 3.6
            return V(1.12 * r * abs(ca) ** (2 / p) * np.sign(ca), base + y, 1.26 * r * abs(sa) ** (2 / p) * np.sign(sa))
        return g

    def f(i, j):
        return ring(prof[i][1], prof[i][0])(math.tau * j / n)

    def slot(i, j):
        if i == 7:                                      # grandes vitres : montants aux angles et aux milieux
            return "fabric_a" if j % (n // 8) == 0 else "glass"
        return "letters" if i in (5, 6, 8) else ("tyre" if i == 0 else "fabric_a")
    m.surface(f, len(prof) - 1, n, slot, flip=False)
    cap = [(2.22, .87), (2.30, .86), (2.42, .74), (2.50, .52), (2.54, .02)]
    m.surface(lambda i, j: ring(cap[i][1], cap[i][0] + (0 if LITE else .02 * math.sin(j * .9) * (i < 2)))(math.tau * j / n), len(cap) - 1, n, "snow", flip=False)
    for s in (-1, 1):
        m.box(V(s * 1.08, base + .40, -.62), V(s * 1.22, base + .47, -.10), "metal", .01)
        m.box(V(s * 1.10, base + 1.02, -.62), V(s * 1.20, base + 1.06, -.10), "letters")
        if not LITE:
            for k, c in enumerate(("fabric_b", "chrome", "letters")):
                z = -.54 + k * .18
                m.beam(V(s * 1.16, base + .46, z), V(s * 1.13, base + 2.02, z), .10, .03, c)
        m.box(V(s * 1.115, base + .24, .155), V(s * 1.125, base + 2.0, .175), "tyre")
        m.box(V(-.42, base + .30, s * 1.20), V(-.20, base + .345, s * 1.245), "headlight")
        m.box(V(.20, base + .30, s * 1.20), V(.42, base + .345, s * 1.245), "headlight")
    return m


def pylone_mat(seed=9):
    """Mât tubulaire de hauteur 1 (étiré par le jeu)."""
    m = Mesh(seed)
    m.tube([V(0, -.02, 0), V(0, .5, 0), V(0, 1, 0)], [.46, .40, .33], "chrome", 9 if LITE else 16)
    return m


def pylone_tete(seed=10):
    """Tête de pylône (origine à hauteur du câble) : traverse, balanciers à galets, passerelles, demi-écart 2,6 m."""
    m = Mesh(seed)
    g = 2.6
    m.tube([V(0, -1.0, 0), V(0, .25, 0)], [.33, .30], "chrome", 9 if LITE else 16)
    m.obox(V(0, .20, 0), (V(1, 0, 0), UP, V(0, 0, 1)), (g + .35, .17, .20), "chrome", .04)
    for s in (-1, 1):
        x = s * g
        m.box(V(x - .05, -.34, -1.9), V(x + .05, -.10, 1.9), "metal", .02)
        m.beam(V(x, .10, 0), V(x, -.2, 0), .16, .20, "metal")
        for z in (-1.65, -1.05, -.45, .45, 1.05, 1.65) if not LITE else (-1.5, -.5, .5, 1.5):
            m.tube([V(x - .08, -.24, z), V(x + .08, -.24, z)], .20, "tyre", 7 if LITE else 14)
        px = x + s * .62
        m.box(V(px - .26, -.52, -1.9), V(px + .26, -.47, 1.9), "metal")
        m.beam(V(px, -.5, 0), V(x * .8, .1, 0), .07, .07, "metal")
        if not LITE:
            for z in (-1.85, -.6, .6, 1.85):
                m.beam(V(px + s * .24, -.5, z), V(px + s * .24, .48, z), .035, .035, "metal")
            m.beam(V(px + s * .24, .48, -1.85), V(px + s * .24, .48, 1.85), .035, .035, "metal")
            m.beam(V(px + s * .24, .0, -1.85), V(px + s * .24, .0, 1.85), .025, .025, "metal")
    if not LITE:
        for k in range(2):
            m.beam(V(-.17 + .34 * k, -1.0, -.42), V(-.17 + .34 * k, .1, -.42), .03, .03, "metal")
        m.box(V(-.34, .36, -.02), V(.34, .92, .02), "frame")
    snow_cap(m, V(0, .37, 0), g + .30, .18, .12, 2 if LITE else 6)
    return m


def gare_ts(cab=False, seed=11):
    """Gare de télésiège : coque galbée vitrée sur deux jambes, poulie, quai enneigé, cabane du conducteur.
    Origine au sol sous l'axe de la poulie, +z vers la ligne ; câble à 5,2 m, demi-écart 2,6 m."""
    m = Mesh(seed)
    H = 5.2
    n = 12 if LITE else 28
    zs0, zs1 = -4.6, 7.2
    N = 10 if LITE else 26

    def f(i, j):                                     # coque : superellipse fuselée vers la ligne
        t = i / N
        z = lerp(zs0, zs1, .5 - .5 * math.cos(math.pi * t))
        q = (z - zs0) / (zs1 - zs0)
        e = min(1., (1 - (1 - min(1, q / .30)) ** 2.4), 1 - .62 * smooth(.50, 1., q)) if 0 < q < 1 else .02 if q <= 0 else .36
        hw, hh = 3.55 * max(e, .02), 1.42 * max(e, .02) ** .7
        a = math.pi * j / n
        ca, sa = math.cos(a), math.sin(a)
        return V(hw * abs(ca) ** .75 * np.sign(ca), H + .30 + hh * abs(sa) ** .75, z)

    def slot(i, j):
        k = min(j, n - 1 - j) / n
        if .12 <= k < .27 and N * .16 < i < N * .84:
            return "tyre" if not LITE and i % 4 == 0 else "carglass"
        return "frame" if k < .12 else "paint"
    m.surface(f, N, n, slot, flip=True)
    m.surface(lambda i, j: f(i, 0) * V(1 - 2 * j, 1, 1), N, 1, "metal")
    snow_cap(m, V(0, H + 1.63, -.6), 1.9, 2.7, .26, 3 if LITE else 8)
    # Poulie et moteur.
    m.tube([V(0, H - .16, 0), V(0, H - .05, 0), V(0, H + .05, 0), V(0, H + .16, 0)], [2.6, 2.48, 2.48, 2.6], "fabric_a", 14 if LITE else 36, False)
    m.tube([V(0, H - .02, 0), V(0, H + .02, 0)], 2.35, "metal", 14 if LITE else 28)
    m.tube([V(0, H - .5, 0), V(0, H + .4, 0)], .40, "metal", 12)
    # Jambes en V, socle, quai.
    for z in (-1.9, 3.1):
        for s in (-1, 1):
            m.beam(V(s * .75, -.3, z), V(s * 1.15, H + .35, z), .42, .55, "chrome", V(0, 0, 1), .06)
    m.box(V(-1.5, -.6, -2.8), V(1.5, .30, 4.0), "stone", .06)
    m.box(V(-5.0, -.7, -4.2), V(5.0, .14, 9.5), "snow", .25, ((1, -1),))
    m.box(V(1.75, .13, 1.0), V(3.45, .19, 6.6), "tyre")          # tapis d'embarquement
    for s in (-1, 1):                                # portillons et couloirs d'attente, côté village (derrière la poulie)
        m.box(V(2.6 + s * .95 - .07, .15, -5.0), V(2.6 + s * .95 + .07, 1.25, -4.7), "metal", .02)
        m.beam(V(2.6 + s * .95, 1.0, -4.85), V(2.6 + s * .10, 1.0, -4.85), .05, .05, "paint")
    for x, z0, z1 in ((3.85, -12.6, -5.2), (1.35, -10.6, -5.2), (-1.15, -12.6, -5.2)):
        for z in np.linspace(z0, z1, 4):
            m.beam(V(x, -.3, z), V(x, 1.05, z), .06, .06, "beam")
        for y in (.55, .98):
            m.beam(V(x, y, z0), V(x, y, z1), .05, .08, "beam")
    m.box(V(1.75, .13, -3.9), V(3.45, .19, 1.0), "tyre")         # tapis d'embarquement, côté file
    # Cabane : pierre, bardage, grande vitre vers le quai, toit enneigé.
    cx, cz = 6.6, 2.4
    m.box(V(cx - 1.5, -.5, cz - 1.8), V(cx + 1.5, .75, cz + 1.8), "stone")
    m.box(V(cx - 1.42, .75, cz - 1.72), V(cx + 1.42, 2.75, cz + 1.72), "siding")
    for (a, b, sg) in ((cz - 1.2, cz + 1.2, -1),):
        q = [V(cx - 1.44, 1.05, a), V(cx - 1.44, 1.05, b), V(cx - 1.44, 2.45, b), V(cx - 1.44, 2.45, a)]
        m.quad(*q, "glass", [(0, 0), (1.3, 0), (1.3, 1.25), (0, 1.25)], x=.2)
    q = [V(cx - .9, 1.05, cz + 1.74), V(cx + .5, 1.05, cz + 1.74), V(cx + .5, 2.45, cz + 1.74), V(cx - .9, 2.45, cz + 1.74)]
    m.quad(*q, "glass", [(0, 0), (1.3, 0), (1.3, 1.25), (0, 1.25)], x=.5)
    for s in (-1, 1):
        e, r = V(cx + s * 2.05, 2.62, cz), V(cx, 3.75, cz)
        d = V(0, 0, 2.3)
        qq = [e + d, e - d, r - d, r + d]
        if s < 0:
            qq = [qq[1], qq[0], qq[3], qq[2]]
        m.quad(*qq, "roof")
        m.quad(*[p - V(0, .16, 0) for p in qq[::-1]], "beam")
        m.beam(e + d, r + d, .10, .26, "beam")
        m.beam(e - d, r - d, .10, .26, "beam")
        m.beam(e + d, e - d, .10, .20, "beam")
        up = V(s * .12, .26, 0)
        m.quad(*[p + up for p in qq], "snow", x=.2)
        for t in (1, -1):
            w = [e + d * t, r + d * t, r + d * t + up, e + d * t + up]
            m.quad(*(w if (s * t) < 0 else w[::-1]), "snow")
        w = [e + d, e - d, e - d + up, e + d + up]
        m.quad(*(w if s > 0 else w[::-1]), "snow")
    for t in (-1, 1):
        tri = [V(cx - 1.42, 2.75, cz + t * 1.72), V(cx + 1.42, 2.75, cz + t * 1.72), V(cx, 3.62, cz + t * 1.72)]
        m.tri(*(tri if t > 0 else tri[::-1]), "siding")
    # Panneau de la remontée.
    m.beam(V(-3.9, 0, 6.8), V(-3.9, 2.9, 6.8), .12, .12, "beam")
    m.beam(V(-5.7, 0, 6.8), V(-5.7, 2.9, 6.8), .12, .12, "beam")
    m.box(V(-5.95, 1.35, 6.82), V(-3.65, 2.75, 6.92), "board", .02)
    m.box(V(-5.75, 2.35, 6.92), V(-3.85, 2.62, 6.94), "letters")
    for k, sl in enumerate(("shutter", "coat", "fabric_a")):
        m.box(V(-5.7, 1.55 + .24 * k, 6.92), V(-5.45, 1.70 + .24 * k, 6.945), sl)
        m.box(V(-5.35, 1.58 + .24 * k, 6.92), V(-4.0, 1.66 + .24 * k, 6.94), "frame")
    snow_cap(m, V(-4.8, 2.76, 6.87), 1.15, .14, .14, 2 if LITE else 6)
    return m


def canon(seed=12):
    """Enneigeur sur perche : couronne de buses, tube, pied."""
    m = Mesh(seed)
    m.tube([V(0, -.3, 0), V(0, 2.6, 0)], [.13, .09], "metal", 8)
    d = unit(V(0, .35, 1))
    o = V(0, 3.0, 0)
    n = 18
    m.tube([o - d * .85, o - d * .7, o + d * .55, o + d * .75], [.50, .62, .56, .60], "fabric_a", n, False)
    m.tube([o - d * .70, o - d * .66], [.60, .58], "tyre", n)
    m.tube([o + d * .60, o + d * .64], [.55, .53], "tyre", n)
    m.tube([o + d * .72, o + d * .80], [.63, .60], "chrome", n, False)
    m.box(V(-.30, .2, -.22), V(.30, 1.1, .12), "coat", .05)
    snow_cap(m, o + V(0, .60, 0), .28, .55, .14, 5)
    return m


def dameuse(seed=13):
    """Engin de damage : chenilles, cabine vitrée, lame frontale, fraise arrière."""
    m = Mesh(seed)
    for s in (-1, 1):
        P = [(-2.3, .55), (-2.0, .15), (1.7, .12), (2.35, .60), (2.1, 1.02), (-2.0, 1.02)]
        for i in range(6):
            a, b = P[i], P[(i + 1) % 6]
            m.beam(V(s * 1.45, a[1], a[0]), V(s * 1.45, b[1], b[0]), 1.15, .09, "tyre", V(0, 1, 0) if abs(a[1] - b[1]) < .3 else V(0, 0, 1))
        for k in range(5):
            m.tube([V(s * 1.0, .56, -1.6 + k * .8), V(s * 1.9, .56, -1.6 + k * .8)], .38, "metal", 12)
    m.box(V(-1.05, .55, -2.2), V(1.05, 1.35, 2.0), "paint", .10)
    m.box(V(-1.1, 1.3, -2.1), V(1.1, 1.75, .1), "paint", .12)
    m.box(V(-.95, 1.3, .1), V(.95, 2.65, 1.75), "carglass", .16)
    m.box(V(-1.02, 2.58, .0), V(1.02, 2.78, 1.80), "paint", .08)
    for s in (-1, 1):
        m.box(V(s * .55, 2.78, 1.5), V(s * .85, 2.95, 1.72), "headlight", .03)
        m.beam(V(s * .9, 1.35, 1.75), V(s * .85, 2.65, 1.62), .08, .08, "tyre")
        m.beam(V(s * .8, .6, 2.0), V(s * 1.2, .55, 3.0), .16, .16, "metal")
    m.box(V(-2.4, .10, 3.0), V(2.4, 1.15, 3.14), "fabric_a", .04)
    m.box(V(-2.4, .08, 3.10), V(2.4, .22, 3.24), "chrome")
    m.box(V(-2.35, .12, -3.4), V(2.35, .62, -2.6), "metal", .10)
    m.tube([V(-2.3, .35, -3.45), V(2.3, .35, -3.45)], .26, "tyre", 10)
    m.tube([V(0, 2.78, .5), V(0, 2.95, .5)], .10, "lamp", 8)
    return m
