"""Kit alpin : petite bibliothèque de modélisation (repère de Godot : x à droite, y en haut, avant = +z, mètres).
Chaque triangle porte un « emplacement » (mur, poutre, volet...) que le jeu peint avec une palette : une même forme
donne plusieurs façades. L'occlusion ambiante est cuite par Cycles dans les sommets, puis tout est écrit dans un
format compact lu par render/street/kit_mesh.gd."""
import math
import struct
import zlib

import numpy as np

SLOTS = ["plaster", "siding", "beam", "stone", "roof", "snow", "frame", "shutter", "glass", "metal", "rail", "fabric_a",
         "fabric_b", "lamp", "door", "pave", "foliage", "bark", "paint", "tyre", "carglass", "headlight", "taillight",
         "letters", "board", "skin", "coat", "trousers", "ground", "ice", "chrome", "shopglass"]
SID = {n: i for i, n in enumerate(SLOTS)}
UP = np.array([0., 1., 0.])


def V(*a):
    return np.array(a, float)


def unit(v):
    return v / max(np.linalg.norm(v), 1e-9)


def rot_y(deg):
    a = math.radians(deg)
    return np.array([[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]])


class Mesh:
    def __init__(self, seed=1):
        self.p, self.n, self.uv, self.s, self.x = [], [], [], [], []
        self.stack = [(np.eye(3), np.zeros(3))]
        self.rng = np.random.default_rng(seed)
        self.coarse = False                  # version lointaine : ni petites pièces ni tubes

    # --- repères ---
    def push(self, pos=(0, 0, 0), yaw=0.):
        r, t = self.stack[-1]
        self.stack.append((r @ rot_y(yaw), t + r @ np.asarray(pos, float)))

    def pop(self):
        self.stack.pop()

    # --- primitives ---
    def tri(self, a, b, c, slot, uv=None, n=None, x=0.):
        """a, b, c en sens direct vus de l'extérieur ; x : donnée libre (épaisseur de neige, tirage de fenêtre)."""
        a, b, c = (np.asarray(q, float) for q in (a, b, c))
        fn = np.cross(b - a, c - a)
        if np.linalg.norm(fn) < 1e-9:
            return
        fn = unit(fn)
        if uv is None:
            uv = [auto_uv(q, fn) for q in (a, b, c)]
        r, t = self.stack[-1]
        self.p.append([r @ q + t for q in (a, b, c)])
        self.n.append([r @ q for q in (n if n is not None else (fn, fn, fn))])
        self.uv.append(uv)
        self.s.append(SID[slot])
        self.x.append(x if isinstance(x, (list, tuple)) else (x, x, x))

    def quad(self, a, b, c, d, slot, uv=None, n=None, x=0.):
        u = uv or [None] * 4
        xs = x if isinstance(x, (list, tuple)) else (x,) * 4
        nn = n or [None] * 4
        pick = lambda l, i: None if l[0] is None else [l[j] for j in i]
        self.tri(a, b, c, slot, pick(u, (0, 1, 2)), pick(nn, (0, 1, 2)), [xs[0], xs[1], xs[2]])
        self.tri(a, c, d, slot, pick(u, (0, 2, 3)), pick(nn, (0, 2, 3)), [xs[0], xs[2], xs[3]])

    def grid(self, a, b, c, d, slot, step=1.1):
        """Grand pan découpé : l'occlusion cuite dans les sommets a besoin de points intermédiaires."""
        a, b, c, d = (np.asarray(q, float) for q in (a, b, c, d))
        nu = max(1, round(np.linalg.norm(b - a) / step))
        nv = max(1, round(np.linalg.norm(d - a) / step))
        f = lambda i, j: (a * (1 - i / nu) + b * i / nu) * (1 - j / nv) + (d * (1 - i / nu) + c * i / nu) * j / nv
        for i in range(nu):
            for j in range(nv):
                self.quad(f(i, j), f(i + 1, j), f(i + 1, j + 1), f(i, j + 1), slot)

    def obox(self, c, ax, h, slot, bevel=0., skip=()):
        """Boîte orientée : centre, 3 axes unitaires directs, demi-tailles. La fibre du bois suit le plus grand côté."""
        c, h = np.asarray(c, float), np.asarray(h, float)
        if self.coarse and slot != "lamp" and (np.sort(h)[1] < .07 or h.max() < .3):
            return
        ax = [unit(np.asarray(q, float)) for q in ax]
        long = int(np.argmax(h))
        off = self.rng.random(2) * 3
        for k in range(3):
            i, j = (k + 1) % 3, (k + 2) % 3
            for sg in (1, -1):
                if (k, sg) in skip:
                    continue
                n = ax[k] * sg
                hb = [h[i] - bevel, h[j] - bevel]
                q = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
                if sg < 0:
                    q.reverse()
                pts = [c + n * h[k] + ax[i] * hb[0] * u + ax[j] * hb[1] * v for u, v in q]
                if long == i:
                    uv = [(v * h[j] + off[0], u * h[i] + off[1]) for u, v in q]
                else:
                    uv = [(u * h[i] + off[0], v * h[j] + off[1]) for u, v in q]
                self.quad(*pts, slot, uv)
        if bevel > 0:
            for k in range(3):          # chanfreins le long de l'axe k
                i, j = (k + 1) % 3, (k + 2) % 3
                for si in (1, -1):
                    for sj in (1, -1):
                        e = ax[k] * (h[k] - bevel)
                        p1 = c + ax[i] * si * h[i] + ax[j] * sj * (h[j] - bevel)
                        p2 = c + ax[i] * si * (h[i] - bevel) + ax[j] * sj * h[j]
                        pts = [p1 - e, p1 + e, p2 + e, p2 - e]
                        if np.dot(np.cross(pts[1] - pts[0], pts[2] - pts[0]), ax[i] * si + ax[j] * sj) < 0:
                            pts.reverse()
                        self.quad(*pts, slot)

    def box(self, lo, hi, slot, bevel=0., skip=()):
        lo, hi = np.minimum(lo, hi).astype(float), np.maximum(lo, hi).astype(float)
        self.obox((lo + hi) / 2, (V(1, 0, 0), V(0, 1, 0), V(0, 0, 1)), (hi - lo) / 2, slot, bevel, skip)

    def beam(self, a, b, w, h, slot, up=UP, bevel=0.):
        a, b = np.asarray(a, float), np.asarray(b, float)
        d = unit(b - a)
        if abs(np.dot(d, up)) > .98:
            up = V(0, 0, 1)
        r = unit(np.cross(up, d))
        self.obox((a + b) / 2, (r, np.cross(d, r), d), (w / 2, h / 2, np.linalg.norm(b - a) / 2), slot, bevel)

    def tube(self, pts, rad, slot, sides=8, caps=True):
        """Révolution le long d'une ligne ; `rad` : un rayon par point. Normales lissées."""
        if self.coarse:
            return
        pts = [np.asarray(q, float) for q in pts]
        rad = rad if hasattr(rad, "__len__") else [rad] * len(pts)
        rings = []
        for i, q in enumerate(pts):
            d = unit(pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)])
            u = unit(np.cross(d, V(0, 0, 1) if abs(d[2]) < .9 else V(1, 0, 0)))
            v = np.cross(d, u)
            dirs = [u * math.cos(k * math.tau / sides) + v * math.sin(k * math.tau / sides) for k in range(sides)]
            rings.append(([q + w * rad[i] for w in dirs], dirs))
        for i in range(len(pts) - 1):
            for k in range(sides):
                l = (k + 1) % sides
                a, b, c, d = rings[i][0][k], rings[i][0][l], rings[i + 1][0][l], rings[i + 1][0][k]
                na, nb, nc, nd = rings[i][1][k], rings[i][1][l], rings[i + 1][1][l], rings[i + 1][1][k]
                if np.dot(np.cross(b - a, c - a) + np.cross(c - a, d - a), na + nb) < 0:
                    a, b, c, d, na, nb, nc, nd = b, a, d, c, nb, na, nd, nc
                self.quad(a, b, c, d, slot, None, [na, nb, nc, nd])
        if caps:
            for i, sg in ((0, -1), (len(pts) - 1, 1)):
                if rad[i] < 1e-3:
                    continue
                ax = unit(pts[i] - pts[i - sg])
                for k in range(sides):
                    a, b = rings[i][0][k], rings[i][0][(k + 1) % sides]
                    if np.dot(np.cross(b - a, pts[i] - a), ax) < 0:
                        a, b = b, a
                    self.tri(a, b, pts[i], slot)

    def surface(self, f, nu, nv, slot, uv=None, x=None, flip=False):
        """Surface paramétrée lissée : f(i, j) -> point. Sens direct = (di x dj) vers l'extérieur."""
        P = np.array([[f(i, j) for j in range(nv + 1)] for i in range(nu + 1)], float)
        du, dv = np.gradient(P, axis=0), np.gradient(P, axis=1)
        N = np.cross(du, dv)
        N /= np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-9)
        if flip:
            N = -N
        for i in range(nu):
            for j in range(nv):
                c = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
                if flip:
                    c.reverse()
                sl = slot(i, j) if callable(slot) else slot
                if sl is None:
                    continue
                self.quad(*[P[q] for q in c], sl, [uv(*q) for q in c] if uv else None, [N[q] for q in c],
                          [x(*q) for q in c] if x else 0.)

    def merge(self, o, pos=(0, 0, 0), yaw=0.):
        r = rot_y(yaw)
        for i in range(len(o.p)):
            self.p.append([r @ q + np.asarray(pos, float) for q in o.p[i]])
            self.n.append([r @ q for q in o.n[i]])
        self.uv += o.uv
        self.s += o.s
        self.x += o.x


def auto_uv(q, n):
    if abs(n[1]) > .92:
        return (q[0], q[2])
    t = unit(np.cross(UP, n))
    if abs(n[1]) > .25:                      # pan incliné : la coordonnée v suit la pente
        return (float(np.dot(q, t)), float(np.dot(q, np.cross(t, n))))
    return (float(np.dot(q, t)), -q[1])


# ------------------------------------------------------------------------------------------------ cuisson et écriture
def bake(meshes, samples=48, dist=2.6, ground=True):
    """Occlusion ambiante par coin de triangle (Cycles). `meshes` : liste de (Mesh, occluseurs) ; renvoie les AO."""
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = samples
    sc.world = bpy.data.worlds.new("w")
    sc.world.light_settings.distance = dist
    out = []
    for m in meshes:
        P = np.asarray(m.p, float).reshape(-1, 3)
        me = bpy.data.meshes.new("m")
        me.from_pydata(np.stack([P[:, 0], -P[:, 2], P[:, 1]], 1).tolist(), [], np.arange(len(P)).reshape(-1, 3).tolist())
        me.color_attributes.new("ao", "FLOAT_COLOR", "CORNER")
        me.materials.append(bpy.data.materials.new("m"))
        me.materials[0].use_nodes = True
        ob = bpy.data.objects.new("m", me)
        sc.collection.objects.link(ob)
        gr = None
        if ground:
            bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -.01))
            gr = bpy.context.object
        for o in bpy.context.selected_objects:
            o.select_set(False)
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
        c = np.zeros(len(P) * 4)
        me.color_attributes["ao"].data.foreach_get("color", c)
        a = c.reshape(-1, 4)[:, 0]
        # Lissage entre coins confondus de même normale (le bruit de cuisson disparaît).
        N = np.asarray(m.n, float).reshape(-1, 3)
        key = np.round(np.concatenate([P * 200, N * 8], 1)).astype(np.int64)
        _, inv = np.unique(key, axis=0, return_inverse=True)
        inv = inv.ravel()
        a = (np.bincount(inv, a) / np.bincount(inv))[inv]
        out.append(np.clip(a, 0, 1))
        bpy.data.objects.remove(ob)
        if gr:
            bpy.data.objects.remove(gr)
    return out


def write(path, m, ao=None):
    """En-tête « PKM1 », nombre de sommets et d'indices, puis blocs compressés (zlib) :
    position (int16, 1/256 m), normale (int8), uv (int16, 1/256 m), emplacement, occlusion, donnée libre (uint8)."""
    P = np.asarray(m.p, float).reshape(-1, 3)
    N = np.asarray(m.n, float).reshape(-1, 3)
    U = np.asarray(m.uv, float).reshape(-1, 2)
    base = np.floor(U.reshape(-1, 3, 2).mean(1) / 12.) * 0
    U = U - np.repeat(base, 3, 0)
    S = np.repeat(np.asarray(m.s, np.uint8), 3)
    X = np.asarray(m.x, float).reshape(-1)
    A = np.ones(len(P)) if ao is None else ao
    rec = np.zeros(len(P), dtype=[("p", "<i2", 3), ("n", "i1", 3), ("u", "<i2", 2), ("s", "u1"), ("a", "u1"), ("x", "u1")])
    rec["p"] = np.round(P * 256)
    rec["n"] = np.round(N * 127)
    rec["u"] = np.round(np.clip(U * 256, -32767, 32767))
    rec["s"], rec["a"], rec["x"] = S, np.round(A * 255), np.round(np.clip(X, 0, 1) * 255)
    un, inv = np.unique(rec, return_inverse=True)
    idx = inv.ravel().reshape(-1, 3)[:, ::-1].astype("<u4").ravel()      # Godot : faces avant en sens horaire
    raw = b"".join(np.ascontiguousarray(un[k]).tobytes() for k in ("p", "n", "u", "s", "a", "x")) + idx.tobytes()
    z = zlib.compress(raw, 9)
    with open(path, "wb") as f:
        f.write(b"PKM1" + struct.pack("<III", len(un), len(idx), len(raw)) + z)
    print(f"{path.split('/')[-1]:22s} {len(idx) // 3:6d} tri  {len(un):6d} sommets  {len(z) / 1024:6.0f} ko")
