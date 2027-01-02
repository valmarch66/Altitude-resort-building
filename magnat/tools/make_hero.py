"""Accueil : détoure le personnage de l'illustration et prépare les deux plans (ui/hero.gd, web/shell.html).
python tools/make_hero.py <dossier contenant titre_portrait.png et titre_paysage.png>   (demande opencv-python-headless)
Le personnage est découpé par GrabCut à partir des rectangles et points de REGLAGES, puis le bord est adouci."""
import json
import pathlib
import sys

import cv2
import numpy as np
from PIL import Image

SRC, OUT = pathlib.Path(sys.argv[1]), pathlib.Path(__file__).resolve().parent.parent / "assets/hero"
# rect : zone du personnage (x0, y0, x1, y1) ; sur : boîtes sûrement dedans ; hors : sûrement dehors ; soleil ; ax : cadrage horizontal. En parts.
REGLAGES = json.loads((pathlib.Path(__file__).resolve().parent / "hero_reglages.json").read_text())
ECHELLE = 1.5
info = {}
for mode, R in REGLAGES.items():
    im = Image.open(SRC / f"titre_{mode}.png").convert("RGB")
    a = np.asarray(im)[..., ::-1].copy()
    h, w = a.shape[:2]
    box = lambda b: (slice(int(b[1] * h), int(b[3] * h)), slice(int(b[0] * w), int(b[2] * w)))
    m = np.full((h, w), cv2.GC_BGD, np.uint8)
    m[box(R["rect"])] = cv2.GC_PR_FGD
    for b in R["sur"]:
        m[box(b)] = cv2.GC_FGD
    for b in R["hors"]:
        m[box(b)] = cv2.GC_BGD
    cv2.grabCut(a, m, None, np.zeros((1, 65)), np.zeros((1, 65)), 8, cv2.GC_INIT_WITH_MASK)
    f = ((m == cv2.GC_FGD) | (m == cv2.GC_PR_FGD)).astype(np.uint8)
    n, lab, st, _ = cv2.connectedComponentsWithStats(f)
    f = (lab == 1 + int(np.argmax(st[1:, 4]))).astype(np.uint8)
    f = cv2.morphologyEx(f, cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8))
    W, H = round(w * ECHELLE), round(h * ECHELLE)
    al = cv2.GaussianBlur(cv2.resize(f.astype(np.float32), (W, H), interpolation=cv2.INTER_CUBIC), (0, 0), 1.6)
    al = np.clip((al - .35) / .5, 0, 1)
    big = im.resize((W, H), Image.LANCZOS)
    sharp = np.asarray(big, np.float32)
    sharp = np.clip(sharp + .55 * (sharp - cv2.GaussianBlur(sharp, (0, 0), 1.4)), 0, 255).astype(np.uint8)
    Image.fromarray(sharp).save(OUT / f"{mode}_fond.webp", quality=84, method=6)
    Image.fromarray(np.dstack([sharp, (al * 255).astype(np.uint8)])).save(OUT / f"{mode}_sujet.webp", quality=84, method=6)
    info[mode] = {"w": W, "h": H, "ax": R["ax"], "ay": R["ay"], "soleil": R["soleil"]}
    print(mode, W, H, *[(OUT / f"{mode}_{p}.webp").stat().st_size // 1024 for p in ("fond", "sujet")], "ko")
(OUT / "hero.json").write_text(json.dumps(info, separators=(",", ":")))
