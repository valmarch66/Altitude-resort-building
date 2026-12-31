"""Skieurs et surfeurs : une posture par moment du virage (t de -1 à +1), modèles proches et allégés.
Repère : +z vers l'avant, +y vers le haut, semelles des skis à y = 0. t > 0 : virage vers +x (corps à l'intérieur)."""
import math

import numpy as np

from kit import Mesh, V, unit

LITE = False


def loft(m, rings, slot, sides=14, flip=False):
    """Volume à sections elliptiques : (centre, axe des largeurs, axe des profondeurs, demi-largeur, demi-profondeur)."""
    n = max(6, sides // 2) if LITE else sides
    f = lambda i, j: rings[i][0] + rings[i][1] * rings[i][3] * math.cos(math.tau * j / n) + rings[i][2] * rings[i][4] * math.sin(math.tau * j / n)
    up = rings[-1][0] - rings[0][0]
    m.surface(f, len(rings) - 1, n, slot, flip=np.dot(np.cross(rings[0][1], rings[0][2]), up) > 0)


def lame(m, at, yaw, edge, length, waist, tip, slot, board=False):
    """Ski (ou planche) taillé : large en spatule et au talon, étroit au patin, cambré, incliné sur sa carre."""
    fw = V(math.sin(yaw), 0, math.cos(yaw))
    sd = V(math.cos(yaw), 0, -math.sin(yaw))
    side = sd * math.cos(edge) + V(0, -math.sin(edge), 0)
    nrm = np.cross(fw, side)
    S = [(-.50, .30, .030), (-.46, .86, .006), (-.25, .72, 0), (0, .62, 0), (.25, .76, 0), (.42, 1., .012), (.47, .84, .050), (.50, .34, .10 if not board else .06)]
    if board:
        S[0] = (-.50, .34, .06)
        S[1] = (-.45, .92, .022)
    if LITE:
        S = [S[k] for k in (0, 1, 3, 5, 7)]
    lift = abs(math.sin(edge)) * waist * .62
    P = lambda s, u, h: at + fw * s[0] * length + side * u * tip * s[1] + nrm * (s[2] * length * .75 + h) + V(0, lift, 0)
    th = .018
    for a, b in zip(S, S[1:]):
        m.quad(P(a, -1, th), P(b, -1, th), P(b, 1, th), P(a, 1, th), slot)
        m.quad(P(a, 1, 0), P(b, 1, 0), P(b, -1, 0), P(a, -1, 0), "metal")
        for u in (-1, 1):
            q = [P(a, u, 0), P(b, u, 0), P(b, u, th), P(a, u, th)]
            m.quad(*(q if u < 0 else q[::-1]), "chrome")
    return fw, side, nrm, lift


def membre(m, a, b, c, r, slot, sides=9):
    """Cuisse et jambe (ou bras) avec un pli marqué à l'articulation."""
    k = 6 if LITE else sides
    q = [a, a * .55 + b * .45, b + unit(a - b) * .05, b + unit(c - b) * .06, b * .4 + c * .6, c]
    if LITE:
        q, r = [q[0], q[2], q[3], q[5]], [r[0], r[2], r[3], r[5]]
    m.tube(q, r, slot, k)


def chaussure(m, ank, fw, side, nrm, slot, fix=True):
    s = 6 if LITE else 9
    sole = ank - nrm * .085
    m.tube([sole - fw * .13 + nrm * .02, sole + fw * .02 + nrm * .03, sole + fw * .17 + nrm * .005], [.055, .064, .046], slot, s)
    m.tube([ank - nrm * .05 - fw * .02, ank + nrm * .07 + fw * .03, ank + nrm * .20 + fw * .085], [.066, .068, .076], slot, s)
    if not LITE:
        for h in (.02, .10):
            c = ank + nrm * h + fw * (.075 + .03 * h / .1)
            m.beam(c - side * .055, c + side * .055, .022, .018, "chrome")
        for z in (-.20, .21) if fix else ():
            m.beam(sole + fw * z - nrm * .02 - side * .03, sole + fw * z - nrm * .02 + side * .03, .06, .045, "metal")


def buste(m, hip, sh, face, slots, pack=False):
    """Veste ajustée, col, tête casquée avec masque et bavette. `face` : direction du regard (horizontale)."""
    a, b, c = slots
    up = unit(sh - hip)
    f = unit(face - up * np.dot(face, up))
    s = unit(np.cross(up, f))
    L = np.linalg.norm(sh - hip)
    T = lambda q, z=0.: hip + up * L * q + f * z
    # Veste gonflante : ourlet resserré, trois boudins, empiècement d'épaules de la couleur du casque, col montant.
    R = [(-.30, .176, .140, -.006), (-.24, .200, .160, -.006), (-.06, .206, .162, 0), (.00, .190, .148, 0), (.10, .200, .156, .004), (.24, .202, .158, .008), (.30, .190, .148, .008), (.44, .208, .160, .012), (.58, .214, .162, .014),
         (.64, .204, .152, .012), (.80, .222, .152, .008), (.94, .196, .132, .002), (1.04, .130, .112, .006), (1.10, .104, .102, .012), (1.26, .100, .100, .022)]
    yoke = 9
    if LITE:
        R, yoke = [R[k] for k in (0, 2, 5, 9, 10, 12, 14)], 3
    loft(m, [(T(q, z), s, f, w, d) for q, w, d, z in R], lambda i, j: c if i >= yoke else a, 16)
    look = unit(V(face[0], -.10, face[2]))
    hd = T(1.20) + up * .10 + look * .035
    hs = unit(np.cross(V(0, 1, 0), look))
    hu = np.cross(look, hs)
    H = [(-.135, .050, .060, .02), (-.095, .074, .086, .012), (-.02, .088, .104, .006), (.03, .112, .134, -.006), (.085, .106, .128, -.010), (.128, .072, .088, -.014), (.148, .012, .014, -.016)]
    if LITE:
        H = [H[k] for k in (0, 2, 3, 5, 6)]
    cut = 2 if not LITE else 1
    loft(m, [(hd + hu * h + look * z, hs, look, w, d) for h, w, d, z in H], lambda i, j: "skin" if i < cut else c, 16)
    # Masque : écran bombé et monture.
    n = 4 if LITE else 8
    g = lambda i, j: hd + hu * (-.045 + .085 * i) + (look * math.cos((j / n - .5) * 2.1) + hs * math.sin((j / n - .5) * 2.1)) * (.122 + .006 * (i == 1)) + look * .004
    m.surface(g, 1, n, "carglass", flip=np.dot(np.cross(g(1, n // 2) - g(0, n // 2), g(0, n // 2 + 1) - g(0, n // 2)), look) < 0)
    if not LITE:
        m.tube([hd + hs * .115 + hu * .0, hd - look * .125 + hu * .012, hd - hs * .115 + hu * .0], [.013] * 3, "tyre", 5)
        m.tube([T(1.02, .135), T(.10, .165)], [.007, .007], "metal", 4)                                                  # fermeture
        for u in (-1, 1):
            m.beam(T(.12, .160) + s * .06 * u, T(.28, .160) + s * .14 * u, .012, .018, "metal")                                 # poches
    if pack:
        loft(m, [(T(q, -.19), s, f, w, d) for q, w, d in ((.12, .10, .05), (.20, .125, .085), (.60, .125, .095), (.86, .105, .07), (.93, .06, .03))], c, 12)
    return up, f, s, T


def bras(m, sh, el, ha, slot, glove="tyre"):
    membre(m, sh, el, ha, [.088, .080, .074, .072, .066, .054], slot, 8)
    d = unit(ha - el)
    m.tube([ha - d * .01, ha + d * .05, ha + d * .11], [.058, .070, .040], glove, 5 if LITE else 7)


def baton(m, ha, tip):
    d = unit(tip - ha)
    m.tube([ha - d * .10, ha + d * .02], [.016, .016], "tyre", 5)
    m.tube([ha, tip], [.010, .006], "chrome", 4 if LITE else 5)
    m.tube([tip - d * .075, tip - d * .065], [.036, .036], "tyre", 5 if LITE else 8)


def skieur(t=0., pose="virage", pack=False, seed=3):
    """pose : « virage » (t = appui), « schuss » (recherche de vitesse), « debout » (file d'attente, pause)."""
    m = Mesh(seed)
    a, b, c = "coat", "trousers", "fabric_a"
    k = abs(t)
    tuck = pose == "schuss"
    idle = pose == "debout"
    wedge = pose == "chasse"
    edge = math.radians(44) * t if not idle else 0
    gap = .30 if wedge else .115 if idle else (.14 if tuck else .165)
    hip = V(0, .92, -.03) if idle else (V(0, .60, -.20) if tuck else V(.40 * t, .76 - .15 * k, -.15))
    for s in (-1, 1):
        inside = s * t > 0
        lead = (.10 if inside else -.06) * k + (.03 * s if idle else 0)
        ft = V(s * gap + (.05 * t if not idle else 0), 0, lead)
        yaw = -s * math.radians(13) if wedge else 0. if idle else math.radians(2.5) * -t
        fw, side, nrm, lift = lame(m, ft, yaw, edge if not wedge else -s * .22, 1.66, .040, .060, "fabric_a")
        ank = ft + nrm * .125 + V(0, lift, 0) - fw * .04
        chaussure(m, ank, fw, side, nrm, "tyre")
        cuff = ank + nrm * .17 + fw * .07
        h = hip + V(s * .095, -.02 - (.05 * k if inside else 0), 0)
        # Genou : au milieu, poussé vers l'avant et vers l'intérieur du virage, selon la longueur de jambe disponible.
        mid = (h + cuff) / 2
        gapd = np.linalg.norm(h - cuff)
        bend = math.sqrt(max(.0, .435 ** 2 - (gapd / 2) ** 2))
        dirk = unit(V(.55 * t + s * .06, .25, 1.))
        dirk = unit(dirk - unit(h - cuff) * np.dot(dirk, unit(h - cuff)))
        knee = mid + dirk * bend
        membre(m, h, knee, cuff, [.122, .116, .102, .100, .102, .116], b)
    lean = V(0, 1, .06) if idle else (V(0, .42, .92) if tuck else V(-.30 * t, 1, .52 + .12 * k))
    sh = hip + unit(lean) * .47
    face = V(-.42 * t, 0, 1) if not idle else V(.18, 0, 1)
    up, f, s_, T = buste(m, hip, sh, unit(face), (a, b, c), pack)
    for s in (-1, 1):
        q = T(.88) + s_ * .195 * s
        if idle:
            el, ha = q + V(s * .07, -.25, .02), q + V(s * .13, -.36, .24)
            tip = V(ha[0] + s * .06, .01, ha[2] + .06)
        elif tuck:
            el, ha = q + V(-s * .02, -.17, .20), q + V(-s * .10, -.02, .42)
            tip = ha + V(s * .16, .02, -1.06)
        else:
            out = -s * t                                  # bras extérieur plus haut et plus écarté, l'intérieur vers l'avant
            el = q + s_ * s * (.15 + .05 * max(out, 0)) + V(0, -.20 + .05 * out, .07)
            ha = el + s_ * s * .04 + V(0, -.05 + .07 * out, .25)
            tip = ha + V(s * .12, -.78 - .10 * out, -.68)
            tip[1] = max(tip[1], .10)
        bras(m, q - s_ * s * .03, el, ha, a)
        baton(m, ha + unit(ha - el) * .05, tip)
    return m


def surfeur(t=0., seed=5):
    """Surfeur de côté : pied gauche devant, regard dans la pente, corps penché dans la courbe."""
    m = Mesh(seed)
    k = abs(t)
    edge = math.radians(38) * t
    fw, side, nrm, lift = lame(m, V(.05 * t, 0, 0), 0, edge, 1.54, .125, .15, "fabric_b", True)
    hip = V(.34 * t, .78 - .13 * k, -.02)
    for z in (.26, -.26):
        ank = fw * z + nrm * .135 + V(.05 * t, lift, 0)
        d = unit(side * -1 + fw * (.25 if z > 0 else -.2))
        chaussure(m, ank, d, unit(np.cross(nrm, d)), nrm, "tyre", False)
        cuff = ank + nrm * .16 + d * .03
        h = hip + V(0, -.02, .09 * np.sign(z))
        mid = (h + cuff) / 2
        bend = math.sqrt(max(0., .435 ** 2 - (np.linalg.norm(h - cuff) / 2) ** 2))
        q = unit(V(-1, .15, .8 * np.sign(z)))
        q = unit(q - unit(h - cuff) * np.dot(q, unit(h - cuff)))
        membre(m, h, mid + q * bend, cuff, [.124, .118, .104, .102, .104, .118], "trousers")
    sh = hip + unit(V(-.26 * t - .16, 1, .10)) * .47
    up, f, s_, T = buste(m, hip, sh, unit(V(-.75, 0, .66)), ("coat", "trousers", "fabric_a"))
    for s in (-1, 1):
        q = T(.88) + s_ * .195 * s
        el = q + s_ * s * .20 + V(0, -.13, .02)
        ha = el + s_ * s * .20 + V(-.06, -.04 + .10 * k, .04)
        bras(m, q - s_ * s * .03, el, ha, "coat")
    return m


def lite(g):
    def h():
        global LITE
        LITE = True
        try:
            return g()
        finally:
            LITE = False
    return h


T5 = (-1., -.5, 0., .5, 1.)
MODELS = {**{f"skieur_v{i}": (lambda t=t: skieur(t)) for i, t in enumerate(T5)}, **{f"surf_v{i}": (lambda t=t: surfeur(t)) for i, t in enumerate(T5)},
          "skieur_schuss": lambda: skieur(0, "schuss"), "skieur_chasse": lambda: skieur(0, "chasse"), "skieur_sac": lambda: skieur(0, "debout", True), "skieur_debout": lambda: skieur(0, "debout")}
MODELS.update({k + "_l": lite(g) for k, g in list(MODELS.items())})
