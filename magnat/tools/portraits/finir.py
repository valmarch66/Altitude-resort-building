"""Met les rendus au format du jeu : python3 tools/portraits/finir.py <dossier des rendus> <dossier assets>
Portraits : png 512 px à palette (moins de 80 Ko). Salle : webp 1100 x 880."""
import glob
import os
import sys

import numpy as np
from PIL import Image


def palette(im: Image.Image) -> Image.Image:
    """256 teintes par k-moyennes, pondérées par la racine des surfaces : lèvres, yeux et cravates gardent leur couleur."""
    a = np.asarray(im).reshape(-1, 3)
    key = (a.astype(np.int64) >> 1) @ np.array([1 << 16, 1 << 8, 1])
    _, first, back, count = np.unique(key, return_index=True, return_inverse=True, return_counts=True)
    col, w = a[first].astype(np.float32), count.astype(np.float32) ** 0.5
    rng = np.random.default_rng(1)
    c = col[rng.choice(len(col), 256, replace=False, p=w / w.sum())]
    near = lambda: np.concatenate([((p[:, None] - c[None]) ** 2).sum(2).argmin(1) for p in np.array_split(col, max(1, len(col) // 4000))])
    for _ in range(14):
        n = near()
        s = np.bincount(n, w, 256)
        for k in range(3):
            v = np.bincount(n, w * col[:, k], 256)
            c[:, k] = np.where(s > 0, v / np.maximum(s, 1e-6), c[:, k])
    out = Image.fromarray(near()[back.reshape(-1)].reshape(im.height, im.width).astype(np.uint8), "P")
    out.putpalette(np.clip(c + 0.5, 0, 255).astype(np.uint8).tobytes())
    return out

src, assets = sys.argv[1:3]
for f in sorted(glob.glob(src + "/*.png")):
    name = os.path.basename(f)[:-4]
    im = Image.open(f).convert("RGB")
    if name.startswith("salle"):
        out = f"{assets}/auction/{name}.webp"
        im.save(out, quality=86, method=6)
    else:
        out = f"{assets}/people/{name}.png"
        im = im.resize((512, 512), Image.LANCZOS)
        palette(im).save(out, optimize=True)
        assert os.path.getsize(out) < 80000, name
    print(name, os.path.getsize(out) // 1024, "Ko")
