#!/usr/bin/env python3
"""Vignettes des biens : rendus de tools/thumbs.gd -> assets/biens/<id>.webp (480 x 320), léger étalonnage chaud.

  python3 tools/make_thumbs.py dossier_de_rendus
"""
import glob
import os
import sys

import numpy as np
from PIL import Image

W, H = 480, 320
out = os.path.join(os.path.dirname(__file__), "..", "assets", "biens")
os.makedirs(out, exist_ok=True)
for f in sorted(glob.glob(os.path.join(sys.argv[1], "*.png"))):
    k = os.path.basename(f)[:-4]
    if k.startswith("_"):
        continue
    im = Image.open(f).convert("RGB")
    w, h = im.size
    c = int(w * H / W)
    top = int((h - c) * .42)
    im = im.crop((0, top, w, top + c)).resize((W, H), Image.LANCZOS)
    a = np.asarray(im).astype(float) / 255
    a = np.clip(a + .10 * (a - .5) * (1 - abs(2 * a - 1)) * 2, 0, 1)                     # contraste doux
    l = a @ [.3, .59, .11]
    a = l[..., None] + (a - l[..., None]) * 1.10
    hi = np.clip((l - .55) / .45, 0, 1)[..., None]
    a = a * (1 - hi) + a * np.array([1.0, .992, .955]) * hi                            # neige ivoire plutôt que mauve
    yy, xx = np.mgrid[0:H, 0:W]
    v = 1 - .16 * np.clip(np.hypot((xx / W - .5) * 1.25, (yy / H - .5) * 1.25) - .35, 0, 1) * 2
    Image.fromarray((np.clip(a * v[..., None], 0, 1) * 255).astype("uint8")).save(os.path.join(out, k + ".webp"), quality=84, method=6)
