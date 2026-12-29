"""Roche des sommets : trois photos Poly Haven (CC0) réduites à leur contraste, une par canal.
Usage : python3 -I make_rock.py <dossier des jpg> <sortie.webp>"""
import sys

import numpy as np
from PIL import Image

out = []
for name in ("rock_face_03", "cliff_side", "marble_cliff_02"):
    im = Image.open(f"{sys.argv[1]}/{name}_Diffuse.jpg").convert("L").resize((512, 512), Image.LANCZOS)
    a = np.asarray(im, float)
    a = (a - a.mean()) / a.std() * 42 + 128
    out.append(np.clip(a, 0, 255).astype(np.uint8))
Image.fromarray(np.dstack(out)).save(sys.argv[2], quality=82, method=6)
