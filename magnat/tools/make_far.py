"""Modèles « _x » pour le lointain et les ombres : les sommets du modèle « _l » sont regroupés par petits cubes, dont la taille
est ajustée jusqu'à atteindre un nombre de triangles. Usage : python3 tools/make_far.py (depuis magnat/)"""
import glob
import os
import struct
import zlib
import numpy as np

D = "assets/street/"


def read(p):
    b = open(p, "rb").read()
    assert b[:4] == b"PKM1", p + " : déjà converti, relancer Blender d'abord"
    nv, ni, _ = struct.unpack("<III", b[4:16])
    r = zlib.decompress(b[16:])
    o = 0
    out = []
    for t, k in (("<i2", 3), ("i1", 3), ("<i2", 2), ("u1", 1), ("u1", 1), ("u1", 1)):
        n = nv * k * np.dtype(t).itemsize
        out.append(np.frombuffer(r[o:o + n], t).reshape(nv, k).astype(float))
        o += n
    return out, np.frombuffer(r[o:], "<u4").reshape(-1, 3).astype(int)


def reduce(v, tri, c):
    p, n, u, s, a, x = v
    q = np.floor(p / c + .5).astype(int)
    _, cell = np.unique(q, axis=0, return_inverse=True)
    cell = cell.ravel()
    # Position du groupe : le sommet le plus éloigné du centre, pour garder la silhouette.
    ctr = p.mean(0)
    far = np.linalg.norm(p - ctr, axis=1)
    rep = np.zeros(cell.max() + 1, int)
    order = np.argsort(far)
    rep[cell[order]] = order
    P = p[rep][cell]
    t = tri[(cell[tri[:, 0]] != cell[tri[:, 1]]) & (cell[tri[:, 1]] != cell[tri[:, 2]]) & (cell[tri[:, 0]] != cell[tri[:, 2]])]
    if not len(t):
        return None
    # Un seul triangle par trio de groupes (et par sens de face).
    tc = cell[t]
    sh = np.argmin(tc, 1)
    key = np.stack([tc[np.arange(len(t)), (sh + k) % 3] for k in range(3)], 1)
    _, first = np.unique(key, axis=0, return_index=True)
    t = t[np.sort(first)]
    fn = np.cross(P[t[:, 1]] - P[t[:, 0]], P[t[:, 2]] - P[t[:, 0]])
    ar = np.linalg.norm(fn, axis=1)
    t, fn, ar = t[ar > 1e-3], fn[ar > 1e-3], ar[ar > 1e-3]
    return P, t, -fn / ar[:, None]


def write(path, v, P, t):
    p, n, u, s, a, x = v
    k = t.ravel()
    rec = np.zeros(len(k), dtype=[("p", "<i2", 3), ("n", "i1", 3), ("u", "<i2", 2), ("s", "u1"), ("a", "u1"), ("x", "u1")])
    rec["p"], rec["n"], rec["u"] = np.round(P[k]), n[k], u[k]
    rec["s"], rec["a"], rec["x"] = np.repeat(s[t[:, 0], 0], 3), a[k, 0], x[k, 0]
    un, inv = np.unique(rec, return_inverse=True)
    idx = inv.ravel().astype("<u4")
    raw = b"".join(np.ascontiguousarray(un[f]).tobytes() for f in ("p", "n", "u", "s", "a", "x")) + idx.tobytes()
    z = zlib.compress(raw, 9)
    open(path, "wb").write(b"PKM1" + struct.pack("<III", len(un), len(idx), len(raw)) + z)
    return len(z)


tot = 0
if open(D + "pylone_tete.pkm", "rb").read(4) == b"PKM1":
  v0, t0 = read(D + "pylone_tete.pkm")          # répété des dizaines de fois : une version légère, affichée partout
  c0 = 8.
  while True:
      r0 = reduce(v0, t0, c0)
      if len(r0[1]) <= 330:
          break
      c0 *= 1.08
  write(D + "pylone_tete_l.pkm", v0, r0[0], r0[1])
  print("pylone_tete", len(t0), "->", len(r0[1]))
for f in sorted(q for q in glob.glob(D + "*_l.pkm") if "pylone" not in q):
    m = os.path.basename(f)[:-6]
    goal = 130 if m.startswith(("skieur", "surf", "passant")) else 170 if m.startswith(("siege", "cabine")) else 260 if m in ("break", "citadine", "suv", "fourgon", "bus", "train_tete", "train_voiture") else 620
    if open(f, "rb").read(4) == b"PKM2":        # modèle déjà converti : sa version lointaine existe déjà
        continue
    v, tri = read(f)
    if len(tri) <= goal:
        goal = len(tri)
    lo, hi = 2., 1200.
    best = None
    for _ in range(18):
        c = (lo * hi) ** .5
        r = reduce(v, tri, c)
        if r is not None and len(r[1]) > goal:
            lo = c
        else:
            hi = c
            best = r if r is not None else best
    z = write(D + m + "_x.pkm", v, best[0], best[1])
    tot += z
    print(m, len(tri), "->", len(best[1]))
print(tot // 1024, "Ko")
