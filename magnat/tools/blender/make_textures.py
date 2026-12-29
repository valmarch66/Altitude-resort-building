"""Prépare les deux planches de matières (4 x 3 tuiles de 512 px) à partir des textures CC0 de Poly Haven.
Usage : python3 make_textures.py <dossier des jpg Poly Haven 1k> <dossier de sortie>
Albédo : ramené à une moyenne de 0,5 (la couleur vient du bâtiment). Normales : R, G = normale, B = rugosité."""
import sys
import numpy as np
from PIL import Image

SRC, OUT = sys.argv[1], sys.argv[2]
S = 512
LAYERS = [("painted_plaster_wall", .8, 1.), ("weathered_plank_siding", .45, 1.15), ("rough_wood", .5, 1.), ("stone_wall_04", .35, 1.),
          ("roof_slates_02", .4, 1.1), ("grey_roof_tiles_02", .5, 1.), ("snow_02", 1., .35), ("clean_asphalt", .8, 1.2),
          ("cobblestone_pavement", .3, 1.1), ("wood_shutter", .5, 1.), (None, 0, 0), ("snow_01", 1., .8)]
alb = Image.new("RGB", (S * 4, S * 3), (128, 128, 128))
nrm = Image.new("RGB", (S * 4, S * 3), (128, 128, 160))
load = lambda n, m, mode: np.asarray(Image.open(f"{SRC}/{n}_{m}.jpg").convert(mode).resize((S, S), Image.LANCZOS), np.float32) / 255
for i, (n, desat, contrast) in enumerate(LAYERS):
    if n is None:
        continue
    c = load(n, "Diffuse", "RGB")
    try:
        c = c * (.35 + .65 * load(n, "AO", "L"))[..., None]
    except FileNotFoundError:
        print("pas d'AO :", n)
    g = c.mean(axis=2, keepdims=True)
    c = c * (1 - desat) / c.mean(axis=(0, 1)) + g / g.mean() * desat
    c = np.clip(.5 + (c - 1) * .5 * contrast, 0, 1)
    pos = (i % 4 * S, i // 4 * S)
    alb.paste(Image.fromarray((c * 255).astype(np.uint8)), pos)
    v = load(n, "nor_gl", "RGB")
    v[..., 2] = load(n, "Rough", "L")
    nrm.paste(Image.fromarray((v * 255).astype(np.uint8)), pos)
alb.save(f"{OUT}/mat_albedo.webp", quality=88, method=6)
nrm.save(f"{OUT}/mat_normal.webp", quality=90, method=6)
