#!/usr/bin/env python3
"""Étalonne les rendus de tools/blender/accueil.py (halo des lumières, contraste) et écrit assets/hero/.
Usage : make_hero.py <dossier des rendus>   (portrait_fond.png, portrait_village.png, paysage_*.png et .json)"""
import json
import pathlib
import sys

import numpy as np
from PIL import Image

SRC, OUT = pathlib.Path(sys.argv[1]), pathlib.Path(__file__).resolve().parent.parent / "assets/hero"
OUT.mkdir(exist_ok=True)


def blur(a, r):
    """Flou presque gaussien : trois moyennes glissantes de suite, en flottant (pas d'aplats dans les halos)."""
    n = max(1, int(round(r)))
    for axis in (0, 1):
        for _ in range(3):
            pad = [(0, 0)] * a.ndim
            pad[axis] = (n + 1, n)
            c = np.cumsum(np.pad(a, pad, mode="edge"), axis=axis, dtype=np.float64)
            hi = np.take(c, range(2 * n + 1, c.shape[axis]), axis=axis)
            lo = np.take(c, range(0, c.shape[axis] - 2 * n - 1), axis=axis)
            a = ((hi - lo) / (2 * n + 1)).astype(np.float32)
    return a


info = json.loads((OUT / "hero.json").read_text()) if (OUT / "hero.json").exists() else {}
for mode in ("portrait", "paysage"):
    for part in ("fond", "village"):
        f = SRC / f"{mode}_{part}.png"
        if not f.exists():
            continue
        a = np.asarray(Image.open(f).convert("RGBA"), np.float32) / 255
        rgb, al = a[..., :3], a[..., 3:]
        k = a.shape[0] / 1000
        hot = np.clip(rgb.max(-1, keepdims=True) - .72, 0, 1) * np.clip((rgb[..., :1] - rgb[..., 2:]) * 5, 0, 1) * rgb * al
        glow = blur(hot, 5 * k) * 1.5 + blur(hot, 22 * k) * 1.6
        rgb = rgb + glow * np.array([1., .62, .30]) * (1 - rgb * .5)
        rgb = np.clip(rgb, 0, 1)
        g = rgb.mean(-1, keepdims=True)
        rgb = np.clip(g + (rgb - g) * 1.16, 0, 1)
        rgb = np.clip(rgb + .10 * (rgb - .5) * (1 - np.abs(2 * rgb - 1)), 0, 1)
        im = np.concatenate([rgb, al], -1)
        im = Image.fromarray((im * 255).round().astype(np.uint8))
        (im if part == "village" else im.convert("RGB")).save(OUT / f"{mode}_{part}.webp", quality=84, method=6)
        print(mode, part, im.size, (OUT / f"{mode}_{part}.webp").stat().st_size // 1024, "ko")
    j = SRC / f"{mode}_village.json"
    if j.exists():
        d = json.loads(j.read_text())
        # f : focale rapportée à la hauteur de l'image, pour la taille des cabines et des panaches.
        info[mode] = {"w": d["w"], "h": d["h"], "f": d["f"], "cable": d["cable"][::4], "cheminees": [c for c in d["cheminees"] if -.05 < c[0] < 1.05 and .2 < c[1] < 1]}
    j = SRC / f"{mode}_fond.json"          # fond recalculé seul : la ligne de télécabine suit son relief
    if j.exists():
        info[mode]["cable"] = json.loads(j.read_text())["cable"][::4]
if (SRC / "gondole.png").exists():
    im = Image.open(SRC / "gondole.png").convert("RGBA")
    im.save(OUT / "gondole.webp", quality=88, method=6)
    g = json.loads((SRC / "gondole.json").read_text())
    info["gondole"] = {"w": im.width, "h": im.height, "pince": g["pince"]}
    print("gondole", im.size, (OUT / "gondole.webp").stat().st_size // 1024, "ko")
(OUT / "hero.json").write_text(json.dumps(info, separators=(",", ":")))
