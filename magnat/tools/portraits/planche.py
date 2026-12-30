"""Assemble des rendus : python3 planche.py <dossier> <sortie> <taille> <colonnes> [noms...]"""
import glob
import os
import sys

from PIL import Image

src, dst, size, cols = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
names = sys.argv[5:] or sorted(os.path.basename(f)[:-4] for f in glob.glob(src + "/*.png"))
sheet = Image.new("RGB", (cols * size, -(-len(names) // cols) * size), "white")
for i, n in enumerate(names):
    sheet.paste(Image.open(f"{src}/{n}.png").convert("RGB").resize((size, size), Image.LANCZOS), (i % cols * size, i // cols * size))
sheet.save(dst)
