"""Range les images peintes (style.py) dans le jeu : python style_installer.py <dossier des .png>
Portraits -> assets/people, « sc_ » -> assets/story ou assets/auction, « dom_ » -> assets/domaines."""
import glob, os, sys
from PIL import Image

RACINE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "assets")


def rogner(im, part, ratio):
    """Centre de l'image (les bords peints peuvent déborder), au rapport demandé."""
    w, h = im.size
    lw, lh = w * part, h * part
    if lw / lh > ratio:
        lw = lh * ratio
    else:
        lh = lw / ratio
    x, y = (w - lw) / 2, (h - lh) / 2
    return im.crop((round(x), round(y), round(x + lw), round(y + lh)))


def ranger(src):
    nom = os.path.splitext(os.path.basename(src))[0]
    im = Image.open(src).convert("RGB")
    if nom.startswith("sc_salle"):
        cible, taille, part, q = "auction/" + nom[3:], (1100, 880), 0.97, 84
    elif nom.startswith("sc_"):
        cible, taille, part, q = "story/" + nom[3:], (800, 576), 0.97, 84
    elif nom.startswith("dom_"):
        cible, taille, part, q = "domaines/" + nom[4:], (576, 384), 0.96, 84
    else:
        cible, part, q = "people/" + nom, 0.94, 88
        vieux = os.path.join(RACINE, cible + ".webp")
        taille = Image.open(vieux).size if os.path.exists(vieux) else (464, 464)
    sortie = os.path.join(RACINE, cible + ".webp")
    os.makedirs(os.path.dirname(sortie), exist_ok=True)
    rogner(im, part, taille[0] / taille[1]).resize(taille, Image.LANCZOS).save(sortie, quality=q, method=6)
    print(cible)


for f in sorted(glob.glob(os.path.join(sys.argv[1], "*.png"))):
    ranger(f)
