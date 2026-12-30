"""Planche des sapins (assets/street/sapins.webp) à partir du rendu de tools/blender/sapin_vues.py, et trame de bruit partagée (noise.png).
Usage : python3 tools/make_firs.py <dossier de travail>"""
import os
import sys
import numpy as np
from PIL import Image

for src, dst in (("planche.npy", "sapins"), ("planche_ete.npy", "sapins_ete"), ("planche_meleze_ete.npy", "melezes"), ("planche_meleze.npy", "melezes_nus")):
    if not os.path.exists(sys.argv[1] + "/" + src):
        continue
    s = np.load(sys.argv[1] + "/" + src)
    a = s[..., 3:4]
    fill, fw = s[..., :3] * a, a.copy()
    for _ in range(20):      # la couleur déborde sous la découpe : pas de liseré sombre au bord des arbres
        fill = sum(np.roll(np.roll(fill, i, 0), j, 1) for i in (-1, 0, 1) for j in (-1, 0, 1)) / 9
        fw = sum(np.roll(np.roll(fw, i, 0), j, 1) for i in (-1, 0, 1) for j in (-1, 0, 1)) / 9
    s[..., :3] = np.where(a > .5, s[..., :3], fill / np.maximum(fw, 1e-5))
    im = Image.fromarray((np.clip(s, 0, 1) * 255 + .5).astype("uint8"), "RGBA")
    if dst != "sapins":
        im = im.resize((1536, 864), Image.LANCZOS)
    im.save("assets/street/" + dst + ".webp", quality=86, alpha_quality=90, exact=True, method=6)
r = np.random.default_rng(3)
Image.fromarray(r.integers(0, 256, (256, 256), dtype="uint8"), "L").save("assets/street/noise.png")
