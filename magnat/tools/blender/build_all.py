"""Fabrique tous les modèles de la rue témoin.  <python avec bpy> tools/blender/build_all.py [nom...]"""
import os
import sys

import numpy as np

import batiments as B
import casino as C
import charme as Q
import decor as D
import engins as E
import entreprises as F
import prestige as R
import publics as P
import remontees as T
import skieurs as S
import villages as L
from kit import Mesh, bake, write

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/street")
# Implantation : modèle, z le long de la rue, côté (-1 gauche, 1 droite), recul depuis l'axe, variante de palette.
LAYOUT = [("chalet", 11.5, -1, 12.4, 0), ("immeuble", -6., -1, 12.9, 1), ("chalet", -23., -1, 12.6, 2), ("commerce", -36., -1, 11.6, 3), ("chalet", -50., -1, 13., 1),
          ("commerce", 8., 1, 11.6, 0), ("chalet", -5.5, 1, 12.6, 3), ("immeuble", -23., 1, 13., 2), ("chalet", -40., 1, 12.8, 0), ("immeuble", -58., 1, 14., 1)]
def coarse(g):
    def h():
        B.fine(False)
        try:
            return g()
        finally:
            B.fine(True)
    return h


BLD = {"chalet": B.chalet, "immeuble": B.immeuble, "commerce": B.commerce,
       "chalet_luxe": lambda: B.chalet(13, 13.2, 13.5, luxe=True), "ferme": lambda: B.chalet(17, 13.0, 14.5, farm=True),
       "immeuble3": lambda: B.immeuble(21, 3, 17.6, 11.8), "residence": lambda: B.immeuble(23, 4, 20.6, 13.6),
       "hotel": lambda: B.immeuble(25, 4, 20.6, 14.4, True, "GRAND HÔTEL"), "boutique": lambda: B.immeuble(27, 1, 14.6, 10.6)}
BLD.update(L.VILLAGES)
PUB = {"pub_" + k: g for k, g in {**P.PUBLICS, **F.FIRMS, **C.CASINO, **R.GRANDS, **Q.ESPACES}.items()}


GEN = {**BLD, **PUB, **{k + "_l": coarse(g) for k, g in {**BLD, **PUB}.items()},
       "epicea_a": lambda: D.epicea(1, 10.5, 17, 13), "epicea_b": lambda: D.epicea(2, 7.6, 13, 11, base=.6, spread=.33),
       "epicea_c": lambda: D.epicea(3, 9.4, 12, 9, segs=2, trunk=4, fat=1.35), "sapin_loin": lambda: D.sapin_loin(1), "chalet_loin": D.chalet_loin,
       **{k: (lambda k=k: E.voiture(k)) for k in E.CARS}, "bus": E.bus, "train_tete": lambda: E.train(True), "train_voiture": lambda: E.train(False),
       "siege2": lambda: E.siege(2, 0), "siege2_plein": lambda: E.siege(2, 1), "siege4": lambda: E.siege(4, 0), "siege4_plein": lambda: E.siege(4, 1),
       "cabine": E.cabine, "perche": E.perche, "pylone_mat": E.pylone_mat, "pylone_tete": E.pylone_tete, "gare_ts": E.gare_ts, "canon": E.canon, "dameuse": E.dameuse,
       "passant_a": lambda: D.passant(1), "passant_b": lambda: D.passant(2, 1.66, bag=True), "passant_c": lambda: D.passant(3, 1.80, skis=True),
       "passant_d": lambda: D.passant(4, 1.22), "lampadaire": D.lampadaire, "banc": D.banc, "guirlande": D.guirlande, "buisson": lambda: D.buisson(1),
       "passant_e": lambda: D.dame(6), "chien": D.chien, "bac": D.bac, "poubelle": D.poubelle, "panneau": D.panneau, "passage": D.passage}




def lite(g):
    def h():
        D.LITE = E.LITE = True
        try:
            return g()
        finally:
            D.LITE = E.LITE = False
    return h


GEN.update({k + "_l": lite(GEN[k]) for k in (*E.CARS, "bus", "train_tete", "train_voiture", "siege2", "siege2_plein", "siege4", "siege4_plein", "cabine",
                                          "pylone_mat", "pylone_tete", "gare_ts", "passant_a", "passant_b", "passant_c", "passant_d", "passant_e")})


GEN.update({**Q.DECOR, **{k + "_l": coarse(g) for k, g in Q.DECOR.items()}})
GEN.update(S.MODELS)
GEN.update(T.MODELS)          # remontées et engins de piste de seconde génération


def main(names):
    names = [n for a in names for n in ([k + e for k in L.VILLAGES for e in ("", "_l")] if a == "villages" else [a])]
    built = {k: f() for k, f in GEN.items() if not names or k in names or (k.startswith("pub_") and "publics" in names) or ("rue" in names and k in ("chalet", "immeuble", "commerce"))}
    todo = [k for k in built if not names or k in names or (k.startswith("pub_") and "publics" in names)]
    for k in todo:
        ao = bake([built[k]], 32, 2.6 if k.removesuffix("_l") in BLD or k.removesuffix("_l") in PUB else 1.2, k not in ("guirlande", "sapin_loin"))[0]
        if k.startswith("epicea") or k in ("sapin_loin", "buisson"):     # l'intérieur de l'arbre est sombre, le bout des rameaux clair
            Q = np.asarray(built[k].p).reshape(-1, 3)
            h = Q[:, 1].max()
            rad = np.hypot(Q[:, 0], Q[:, 2]) / np.maximum(.30 * (h - Q[:, 1]) + .15, .1)
            ao = np.clip(.30 + .75 * rad, .25, 1) * (.75 + .25 * Q[:, 1] / h)
        write(f"{OUT}/{k}.pkm", built[k], ao)
        if hasattr(built[k], "top"):
            print("cheminées", k, [tuple(round(float(q), 1) for q in c) for c in built[k].top])
    if not names or "rue" in names:
        r = D.rue()
        n = len(r.p)
        for k, z, side, back, _ in LAYOUT:
            r.merge(built[k], (float(D.center(z)) + side * back, .12, z), -90 * side)
        ao = bake([r], 48, 4.5, False)[0][:n * 3]
        g = Mesh()
        g.p, g.n, g.uv, g.s, g.x = r.p[:n], r.n[:n], r.uv[:n], r.s[:n], r.x[:n]
        write(f"{OUT}/rue.pkm", g, ao)
    if not names or "montagnes" in names:
        write(f"{OUT}/montagnes.pkm", D.montagnes())
        D.foret().tofile(f"{OUT}/foret.pkf")
        D.hameau().tofile(f"{OUT}/hameau.pkf")


main(sys.argv[1:])
