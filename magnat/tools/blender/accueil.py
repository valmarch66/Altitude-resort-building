"""Grand tableau de l'accueil : le village au crépuscule, calculé par Cycles avec les modèles du jeu.
<python avec bpy> tools/blender/accueil.py <portrait|paysage> <fond|village|tout> <sortie.png> [échelle] [échantillons]
`fond` : ciel et montagnes ; `village` : premier plan seul, sur transparence. La page les anime l'un devant l'autre.
Écrit aussi <sortie>.json : cheminées, câble et lampadaires en coordonnées de l'image (fumée et cabines animées)."""
import json
import math
import os
import struct
import sys
import tempfile
import zlib

import bpy
import numpy as np
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(HERE, "../../assets/street")
SLOTS = ["plaster", "siding", "beam", "stone", "roof", "snow", "frame", "shutter", "glass", "metal", "rail", "fabric_a", "fabric_b", "lamp", "door",
         "pave", "foliage", "bark", "paint", "tyre", "carglass", "headlight", "taillight", "letters", "board", "skin", "coat", "trousers", "ground",
         "ice", "chrome", "shopglass"]
BASE = {"plaster": (0, "ece2cf"), "siding": (1, "8a5a36"), "beam": (2, "6b4429"), "stone": (3, "a59c90"), "roof": (4, "7d6a58"), "snow": (6, "f3f0ea"),
        "frame": (10, "efe6d6"), "shutter": (9, "8e2a26"), "glass": (10, "ffffff"), "metal": (10, "2b2a2c"), "rail": (9, "9a6238"), "fabric_a": (10, "9b2b2a"),
        "fabric_b": (10, "efe5d2"), "lamp": (10, "ffd9a0"), "door": (9, "5d3a24"), "pave": (8, "8c857d"), "foliage": (10, "41583c"), "bark": (2, "7a5a42"),
        "paint": (10, "8d1f22"), "tyre": (10, "1d1d20"), "carglass": (10, "1a2028"), "headlight": (10, "eef2f5"), "taillight": (10, "a01418"),
        "letters": (10, "e0a850"), "board": (9, "3c2a20"), "skin": (10, "d9a583"), "coat": (10, "35506e"), "trousers": (10, "2c2f38"), "ground": (0, "b8b0a4"),
        "ice": (10, "cfe4f2"), "chrome": (10, "b9bcc0"), "shopglass": (10, "ffffff")}
TILE = [2.2, 1.7, 1.2, 2.4, 1.9, 2.4, 2.8, 3., 2., 1.2, 1., 1.]
WALLS = [["ecdfc8", "a5764a", "8a2420", "a8835c", "f1e8d8", "785a42", "a89e92"], ["e2cba4", "8a6242", "2f5546", "947251", "efe4cf", "6a503c", "a0968a"],
         ["ddd5c8", "7a573c", "31495f", "82664d", "ece5da", "5d4738", "9d978e"], ["e6d3bd", "a5764a", "6b3a26", "b28c65", "f0e6d6", "81624a", "aba193"],
         ["e6ba86", "94683f", "2d5a41", "9c7a4f", "f3ead8", "6d533c", "a89e92"], ["f3eee4", "a5815a", "6d6357", "bda37f", "3b3734", "9f8464", "c4bbad"]]
CHIMNEY = {"chalet": [(1.9, 10.5, -1.5)], "chalet_luxe": [(2.6, 11.5, -1.8), (-3.3, 11.3, -2.7)], "ferme": [(2.6, 9.9, -2.)],
           "immeuble3": [(-5.3, 14.6, -1.3), (4.9, 14.6, -1.3)], "immeuble": [(-4.6, 17.3, -1.3), (4.3, 17.3, -1.3)],
           "residence": [(-6.2, 17.4, -1.3), (5.8, 17.4, -1.3)], "hotel": [(-6.2, 17.6, -1.3), (5.8, 17.6, -1.3)], "commerce": [], "pub_eglise": []}
lin = lambda h: tuple(((int(h[i:i + 2], 16) / 255) ** 2.2) for i in (0, 2, 4)) + (1.,)
B = lambda x, y, z: (x, -z, y)           # repère du jeu (y en haut) vers Blender (z en haut)


# ------------------------------------------------------------------------------------------------ relief
def vn(x, z, seed):
    """Bruit de valeur lissé (quintique) et ses dérivées."""
    xi, zi = np.floor(x).astype(np.int64), np.floor(z).astype(np.int64)
    fx, fz = x - xi, z - zi

    def h(i, j):
        n = (i * 374761393 + j * 668265263 + seed * 982451653) & 0xffffffff
        n = ((n ^ (n >> 13)) * 1274126177) & 0xffffffff
        return ((n ^ (n >> 16)) & 0xffff) / 65535.
    ux, uz = fx ** 3 * (fx * (fx * 6 - 15) + 10), fz ** 3 * (fz * (fz * 6 - 15) + 10)
    dx, dz = 30 * fx * fx * (fx * (fx - 2) + 1), 30 * fz * fz * (fz * (fz - 2) + 1)
    a, b, c, d = h(xi, zi), h(xi + 1, zi), h(xi, zi + 1), h(xi + 1, zi + 1)
    k1, k2, k4 = b - a, c - a, a - b - c + d
    return a + k1 * ux + k2 * uz + k4 * ux * uz, dx * (k1 + k4 * uz), dz * (k2 + k4 * ux)


def fbm(x, z, seed, n=5):
    v, a = 0., .5
    for i in range(n):
        v = v + a * vn(x * 2 ** i, z * 2 ** i, seed + i)[0]
        a *= .5
    return v


def massif(x, z, seed=3, n=10):
    """Crêtes nettes : bruit en arêtes dont le détail s'efface là où la pente est forte (érosion à la manière d'IQ)."""
    v, a, gx, gz = 0., .5, 0., 0.
    c, s = .8, .6
    for i in range(n):
        q, dx, dz = vn(x, z, seed + i * 7)
        r = 1 - np.abs(2 * q - 1)
        sg = -np.sign(2 * q - 1) * 2
        gx, gz = gx + a * dx * sg * .55, gz + a * dz * sg * .55
        v = v + a * r * r / (1 + (gx * gx + gz * gz) * .55)
        a *= .47
        x, z = (c * x - s * z) * 2.03, (s * x + c * z) * 2.03
    return v


RELIEF = np.load(os.path.join(HERE, "relief.npz"))["h"] / 16.          # carte produite par relief.py
RL = 3400.                                # côté de la carte érodée, posée derrière les versants


def eroded(x, z):
    """Massif érodé (tools/blender/relief.py), lu en bicubique : le grand sommet tombe un peu à droite de l'axe."""
    n = RELIEF.shape[0]
    u = np.clip((x - 120) / RL + .5, 0, 1) * (n - 1)
    v = np.clip(1 - (-z - 560) / RL, 0, 1) * (n - 1)
    i, j = np.clip(np.floor(u).astype(int), 1, n - 3), np.clip(np.floor(v).astype(int), 1, n - 3)
    a, b = u - i, v - j
    w = lambda t: ((-t + 2 * t * t - t ** 3) / 2, (2 - 5 * t * t + 3 * t ** 3) / 2, (t + 4 * t * t - 3 * t ** 3) / 2, (-t * t + t ** 3) / 2)
    A, B_ = w(a), w(b)
    return sum(B_[q] * sum(A[p] * RELIEF[j + q - 1, i + p - 1] for p in range(4)) for q in range(4))


sm = lambda a, b, t: (lambda q: q * q * (3 - 2 * q))(np.clip((t - a) / (b - a), 0, 1))
bump = lambda x, z, cx, cz, rx, rz: np.exp(-(((x - cx) / rx) ** 2 + ((z - cz) / rz) ** 2))


def height(x, z):
    x, z = np.asarray(x, float), np.asarray(z, float)
    d = -z
    village = 1.5 * (fbm(x / 40, z / 40, 5) - .5) * 2 + .055 * np.maximum(d + 60, 0) + .00028 * x * x * sm(10, 90, np.abs(x))
    slope = 95 * sm(120, 700, d) + 70 * sm(500, 1000, d)
    side = 95 * sm(110, 620, np.abs(x + 30) - .05 * d) * sm(60, 420, d)
    wall = sm(620, 1250, d)
    e = eroded(x, z)
    top = np.maximum(e - 210, 0) / 750
    rel = sm(640, 1500, d) * 760 * top ** 1.25 + sm(150, 500, e) * sm(900, 1500, d) * ((massif(x / 210, z / 210, 5, 6) - .45) * 95 + (fbm(x / 22, z / 22, 31, 4) - .5) * 14)
    rough = (fbm(x / 60, z / 60, 11) - .5) * 26 * sm(140, 420, d) * (1 - .4 * wall)
    return village + slope + side + rel + rough


def piste_x(d, k):
    """Axe des deux pistes éclairées selon l'éloignement."""
    return (26 + 34 * math.sin(d / 105 + .6) + .06 * d) if k == 0 else (-62 + 26 * math.sin(d / 130 + 2.2) - .16 * d)


def road_x(z):
    return 11 * np.sin(np.asarray(z, float) / 30 + .4)


# ------------------------------------------------------------------------------------------------ matières
def nodes(mat):
    mat.use_nodes = True
    t = mat.node_tree
    t.nodes.clear()
    return t


def N(t, kind, **k):
    n = t.nodes.new(kind)
    for a, v in k.items():
        if a == "ins":
            for i, q in v.items():
                if hasattr(q, "node"):
                    t.links.new(q, n.inputs[i])
                else:
                    n.inputs[i].default_value = q
        else:
            setattr(n, a, v)
    return n


def hazed(t, shader, k=1.0):
    """Perspective aérienne : la brume du soir gagne avec la distance, plus dense dans la vallée."""
    cam = N(t, "ShaderNodeCameraData")
    geo = N(t, "ShaderNodeNewGeometry")
    z = N(t, "ShaderNodeSeparateXYZ", ins={0: geo.outputs["Position"]}).outputs[2]
    far = N(t, "ShaderNodeMapRange", ins={0: cam.outputs["View Distance"], 1: 120., 2: 3800., 3: 0., 4: .60 * k}).outputs[0]
    low = N(t, "ShaderNodeMapRange", ins={0: z, 1: 60., 2: 330., 3: 1., 4: .38}).outputs[0]
    f = N(t, "ShaderNodeMath", operation="MULTIPLY", ins={0: far, 1: low}).outputs[0]
    col = N(t, "ShaderNodeMix", data_type="RGBA")
    t.links.new(N(t, "ShaderNodeMapRange", ins={0: z, 1: 80., 2: 420.}).outputs[0], col.inputs[0])
    col.inputs[6].default_value, col.inputs[7].default_value = (.10, .16, .36, 1), (.50, .30, .36, 1)
    e = N(t, "ShaderNodeEmission", ins={0: col.outputs[2], 1: .72})
    mix = N(t, "ShaderNodeMixShader", ins={0: f, 1: shader, 2: e.outputs[0]})
    out = N(t, "ShaderNodeOutputMaterial")
    t.links.new(mix.outputs[0], out.inputs[0])


def atlas(name):
    im = bpy.data.images.get(name) or bpy.data.images.load(os.path.join(ASSETS, name))
    return im


TILES = {}


def tile(name, layer):
    """Une tuile de 512 px de la planche de matières."""
    if (name, layer) in TILES:
        return TILES[(name, layer)]
    im = atlas(name)
    w, h = im.size
    px = np.array(im.pixels[:], np.float32).reshape(h, w, -1)
    x, y = layer % 4 * 512, h - (layer // 4 + 1) * 512
    q = bpy.data.images.new(f"{name}{layer}", 512, 512)
    c = np.ones((512, 512, 4), np.float32)
    c[..., :3] = px[y:y + 512, x:x + 512, :3]
    q.pixels = c.ravel()
    q.filepath_raw, q.file_format = os.path.join(tempfile.gettempdir(), f"accueil_{MODE}_{PART}_{name[:-5]}{layer}.png"), "PNG"
    q.save()
    q = bpy.data.images.load(q.filepath_raw)
    q.colorspace_settings.name = "sRGB" if "albedo" in name else "Non-Color"
    TILES[(name, layer)] = q
    return q


MATS = {}


def material(slot, layer, hexa):
    key = (slot, layer, hexa)
    if key in MATS:
        return MATS[key]
    mat = MATS[key] = bpy.data.materials.new(slot)
    t = nodes(mat)
    x = N(t, "ShaderNodeAttribute", attribute_name="x").outputs["Fac"]
    ob = N(t, "ShaderNodeObjectInfo").outputs["Random"]
    p = N(t, "ShaderNodeBsdfPrincipled", ins={"Base Color": lin(hexa), "Roughness": .65})
    out = N(t, "ShaderNodeOutputMaterial")
    t.links.new(p.outputs[0], out.inputs[0])
    if slot in ("glass", "shopglass"):
        r = N(t, "ShaderNodeMath", operation="FRACT", ins={0: N(t, "ShaderNodeMath", operation="MULTIPLY_ADD", ins={0: x, 1: 7.31, 2: ob}).outputs[0]}).outputs[0]
        uv = N(t, "ShaderNodeUVMap").outputs[0]
        no = N(t, "ShaderNodeTexNoise", ins={0: uv, "Scale": 2.2}).outputs[0]
        ramp = N(t, "ShaderNodeValToRGB", ins={0: no})
        ramp.color_ramp.elements[0].color, ramp.color_ramp.elements[0].position = (1., .27, .05, 1), .32
        ramp.color_ramp.elements[1].color, ramp.color_ramp.elements[1].position = (1., .55, .20, 1), .66
        on = N(t, "ShaderNodeMapRange", interpolation_type="SMOOTHSTEP", ins={0: r, 1: .16 if slot == "glass" else -1., 2: .30 if slot == "glass" else -.5, 3: .05, 4: 1.9}).outputs[0]
        t.links.new(ramp.outputs[0], p.inputs["Emission Color"])
        t.links.new(on, p.inputs["Emission Strength"])
        p.inputs["Base Color"].default_value, p.inputs["Roughness"].default_value = (.02, .025, .04, 1), .06
    elif slot in ("lamp", "letters"):
        p.inputs["Emission Color"].default_value = (1., .60, .25, 1)
        p.inputs["Emission Strength"].default_value = 22. if slot == "lamp" else 5.
    elif slot in ("headlight", "taillight"):
        p.inputs["Emission Color"].default_value = (1., .85, .6, 1) if slot == "headlight" else (1., .05, .02, 1)
        p.inputs["Emission Strength"].default_value = 14. if slot == "headlight" else 5.
    elif slot == "snow":
        snowy(t, p)
    elif slot == "foliage":
        geo = N(t, "ShaderNodeNewGeometry")
        uv = N(t, "ShaderNodeSeparateXYZ", ins={0: N(t, "ShaderNodeUVMap").outputs[0]})
        u, v = uv.outputs[0], uv.outputs[1]
        ph = N(t, "ShaderNodeMath", operation="SUBTRACT", ins={0: N(t, "ShaderNodeMath", operation="MULTIPLY", ins={0: u, 1: 7.}).outputs[0],
                                                               1: N(t, "ShaderNodeMath", operation="MULTIPLY", ins={0: v, 1: 1.15}).outputs[0]}).outputs[0]
        comb = N(t, "ShaderNodeMath", operation="PINGPONG", ins={0: ph, 1: .5}).outputs[0]
        lim = N(t, "ShaderNodeMath", operation="MULTIPLY_ADD", ins={0: comb, 1: 1.48, 2: .26}).outputs[0]
        cut = N(t, "ShaderNodeMath", operation="LESS_THAN", ins={0: v, 1: lim}).outputs[0]
        t.links.new(cut, p.inputs["Alpha"])
        no = N(t, "ShaderNodeTexNoise", ins={0: geo.outputs["Position"], "Scale": 1.7, "Detail": 3.}).outputs[0]
        nz = N(t, "ShaderNodeSeparateXYZ", ins={0: geo.outputs["Normal"]}).outputs[2]
        nz = N(t, "ShaderNodeMath", operation="ABSOLUTE", ins={0: nz}).outputs[0]
        s = N(t, "ShaderNodeMath", operation="MULTIPLY_ADD", ins={0: nz, 1: .45, 2: no}).outputs[0]
        s = N(t, "ShaderNodeMapRange", interpolation_type="SMOOTHSTEP", ins={0: s, 1: .74, 2: .90}).outputs[0]
        m = N(t, "ShaderNodeMix", data_type="RGBA")
        t.links.new(s, m.inputs[0])
        m.inputs[6].default_value, m.inputs[7].default_value = (.018, .045, .035, 1), (.78, .82, .90, 1)
        t.links.new(m.outputs[2], p.inputs["Base Color"])
        p.inputs["Roughness"].default_value = .9
    elif layer != 10:
        uv = N(t, "ShaderNodeMapping", ins={0: N(t, "ShaderNodeUVMap").outputs[0], "Scale": (1 / TILE[layer],) * 3}).outputs[0]
        a = N(t, "ShaderNodeTexImage", image=tile("mat_albedo.webp", layer), ins={0: uv}).outputs[0]
        m = N(t, "ShaderNodeMix", data_type="RGBA", blend_type="MULTIPLY", clamp_result=False)
        m.inputs[0].default_value, m.inputs[6].default_value = 1., tuple(min(q * 3.6, 6) for q in lin(hexa)[:3]) + (1,)
        t.links.new(a, m.inputs[7])
        t.links.new(m.outputs[2], p.inputs["Base Color"])
        nt = N(t, "ShaderNodeTexImage", image=tile("mat_normal.webp", layer), ins={0: uv}).outputs[0]
        sp = N(t, "ShaderNodeSeparateColor", ins={0: nt})
        cb = N(t, "ShaderNodeCombineColor", ins={0: sp.outputs[0], 1: sp.outputs[1], 2: 1.})
        t.links.new(N(t, "ShaderNodeNormalMap", ins={0: 1.2, 1: cb.outputs[0]}).outputs[0], p.inputs["Normal"])
        p.inputs["Roughness"].default_value = .8
    elif slot in ("metal", "chrome"):
        p.inputs["Metallic"].default_value, p.inputs["Roughness"].default_value = .7, .4
    elif slot in ("paint", "carglass"):
        p.inputs["Roughness"].default_value = .15
    return mat


def snowy(t, p, scale=1.):
    geo = N(t, "ShaderNodeNewGeometry").outputs["Position"]
    b = N(t, "ShaderNodeTexNoise", ins={0: geo, "Scale": 1.6 * scale, "Detail": 7., "Roughness": .55}).outputs[0]
    bu = N(t, "ShaderNodeBump", ins={"Strength": .35, "Distance": .25 / scale, "Height": b}).outputs[0]
    t.links.new(bu, p.inputs["Normal"])
    p.inputs["Base Color"].default_value = (.86, .88, .93, 1)
    p.inputs["Roughness"].default_value = .75
    p.inputs["Subsurface Weight"].default_value = .25
    p.inputs["Subsurface Radius"].default_value = (.12, .2, .35)


# ------------------------------------------------------------------------------------------------ modèles
RAW = {}


def raw(name):
    if name in RAW:
        return RAW[name]
    f = open(f"{ASSETS}/{name}.pkm", "rb").read()
    nv, ni, _ = struct.unpack("<III", f[4:16])
    if f[:4] == b"PKM2":                    # gros modèles recompressés par tools/pack_models.gd
        import zstandard
        b = zstandard.ZstdDecompressor().decompress(f[16:], max_output_size=struct.unpack("<I", f[12:16])[0])
        q = lambda n_, off: np.frombuffer(b, "<f4", nv * n_, nv * off).reshape(-1, n_)
        P, n, U = q(3, 0), q(3, 12), q(2, 24)
        s, x = np.frombuffer(b, "u1", nv, nv * 56), np.frombuffer(b, "u1", nv, nv * 58) / 255.
        i = np.frombuffer(b, "<u4", ni, nv * 59).reshape(-1, 3)[:, ::-1]
    else:
        b = zlib.decompress(f[16:])
        P = np.frombuffer(b, "<i2", nv * 3).reshape(-1, 3) / 256.
        n = np.frombuffer(b, "i1", nv * 3, nv * 6).reshape(-1, 3) / 127.
        U = np.frombuffer(b, "<i2", nv * 2, nv * 9).reshape(-1, 2) / 256.
        s = np.frombuffer(b, "u1", nv, nv * 13)
        x = np.frombuffer(b, "u1", nv, nv * 15) / 255.
        i = np.frombuffer(b, "<u4", ni, nv * 16).reshape(-1, 3)[:, ::-1]
    me = bpy.data.meshes.new(name)
    me.from_pydata(np.stack([P[:, 0], -P[:, 2], P[:, 1]], 1).tolist(), [], i.tolist())
    uv = me.uv_layers.new(name="UVMap")
    uv.data.foreach_set("uv", U[i.ravel()].astype(np.float32).ravel())
    at = me.attributes.new("x", "FLOAT", "POINT")
    at.data.foreach_set("value", x.astype(np.float32))
    used = sorted(set(s.tolist()))
    for q in used:
        me.materials.append(None)
    lut = np.zeros(64, int)
    lut[used] = range(len(used))
    me.polygons.foreach_set("material_index", lut[s[i[:, 0]]])
    me.polygons.foreach_set("use_smooth", np.ones(len(i), bool))
    me.normals_split_custom_set_from_vertices(np.stack([n[:, 0], -n[:, 2], n[:, 1]], 1).tolist())
    RAW[name] = (me, used)
    return RAW[name]


def put(name, x, y, z, yaw=0., pal=None, scale=1., col=None):
    me, used = raw(name)
    ob = bpy.data.objects.new(name, me)
    ob.matrix_world = Matrix.Translation(B(x, y, z)) @ Matrix.Rotation(math.radians(yaw), 4, "Z") @ Matrix.Scale(scale, 4)
    (col or FG).objects.link(ob)
    pal = {**BASE, **(pal or {})}
    for k, q in enumerate(used):
        ob.material_slots[k].link = "OBJECT"
        ob.material_slots[k].material = material(SLOTS[q], *pal[SLOTS[q]])
    return ob


def facade(v):
    c = WALLS[v % len(WALLS)]
    return {"plaster": (0, c[0]), "siding": (1, c[1]), "shutter": (9, c[2]), "rail": (9, c[3]), "frame": (10, c[4]), "beam": (2, c[5]), "stone": (3, c[6])}


def sheet(name, xs, zs, col, mat, cut=None):
    X, Z = np.meshgrid(xs, zs, indexing="ij")
    H = height(X, Z)
    if cut is not None:
        H = cut(X, Z, H)
    V = np.stack([X, -Z, H], -1).reshape(-1, 3)
    a, b = len(xs), len(zs)
    i = (np.arange(a - 1)[:, None] * b + np.arange(b - 1)[None]).ravel()
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(V))
    me.vertices.foreach_set("co", V.astype(np.float32).ravel())
    F = np.stack([i, i + 1, i + b + 1, i + b], 1)
    me.loops.add(F.size)
    me.loops.foreach_set("vertex_index", F.ravel().astype(np.int32))
    me.polygons.add(len(F))
    me.polygons.foreach_set("loop_start", (np.arange(len(F)) * 4).astype(np.int32))
    me.update(calc_edges=True)
    me.polygons.foreach_set("use_smooth", np.ones(len(F), bool))
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    col.objects.link(ob)
    return ob


# ------------------------------------------------------------------------------------------------ scène
MODE, PART, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
SCALE = float(sys.argv[4]) if len(sys.argv) > 4 else .4
SAMPLES = int(sys.argv[5]) if len(sys.argv) > 5 else 32
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
FG = bpy.data.collections.new("village")
BG = bpy.data.collections.new("fond")
sc.collection.children.link(FG)
sc.collection.children.link(BG)
rng = np.random.default_rng(7)

cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
wide = MODE == "paysage"
W, HH = (2200, 1240) if wide else (1100, 2200)
cam.data.sensor_fit = "VERTICAL"
cam.data.angle = math.radians(44 if wide else 58)
cam.data.clip_end = 9000
eye = Vector(B(-4, 30 if wide else 34, 108 if wide else 100))
aim = Vector(B(6, 104 if wide else 66, -260))
cam.matrix_world = Matrix.Translation(eye) @ (aim - eye).to_track_quat("-Z", "Y").to_matrix().to_4x4()

# Ciel : bleu nuit au zénith, pêche au ras des crêtes.
sc.world = bpy.data.worlds.new("w")
wt = sc.world.node_tree if sc.world.node_tree else None
sc.world.use_nodes = True
wt = sc.world.node_tree
wt.nodes.clear()
gz = N(wt, "ShaderNodeSeparateXYZ", ins={0: N(wt, "ShaderNodeTexCoord").outputs["Generated"]}).outputs[2]
ramp = N(wt, "ShaderNodeValToRGB", ins={0: gz})
cr = ramp.color_ramp
cr.elements[0].position, cr.elements[0].color = .0, (.95, .50, .30, 1)
cr.elements[1].position, cr.elements[1].color = 1., (.012, .035, .115, 1)
for pos, c in ((.22, (1.15, .56, .30, 1)), (.34, (.92, .43, .34, 1)), (.44, (.42, .30, .44, 1)), (.54, (.13, .18, .40, 1)), (.68, (.035, .08, .23, 1))):
    cr.elements.new(pos).color = c
bg = N(wt, "ShaderNodeBackground", ins={0: ramp.outputs[0], 1: .8})
amb = N(wt, "ShaderNodeBackground", ins={0: (.20, .33, .74, 1), 1: .42})       # la vallée est dans l'ombre bleue
wm = N(wt, "ShaderNodeMixShader", ins={0: N(wt, "ShaderNodeLightPath").outputs["Is Camera Ray"], 1: amb.outputs[0], 2: bg.outputs[0]})
wt.links.new(wm.outputs[0], N(wt, "ShaderNodeOutputWorld").inputs[0])

# Matière des montagnes : neige sur les replats, roche dans les raides, brume d'altitude.
mt = bpy.data.materials.new("mont")
t = nodes(mt)
p = N(t, "ShaderNodeBsdfPrincipled", ins={"Roughness": .85})
geo = N(t, "ShaderNodeNewGeometry")
pos = geo.outputs["Position"]
nz = N(t, "ShaderNodeSeparateXYZ", ins={0: geo.outputs["True Normal"]}).outputs[2]
n1 = N(t, "ShaderNodeTexNoise", ins={0: pos, "Scale": .035, "Detail": 9., "Roughness": .62}).outputs[0]
st = N(t, "ShaderNodeTexNoise", ins={0: N(t, "ShaderNodeMapping", ins={0: pos, "Scale": (.02, .02, .16)}).outputs[0], "Scale": 1., "Detail": 8., "Distortion": .6}).outputs[0]
s = N(t, "ShaderNodeMath", operation="MULTIPLY_ADD", ins={0: N(t, "ShaderNodeMath", operation="SUBTRACT", ins={0: n1, 1: .5}).outputs[0], 1: .75, 2: nz}).outputs[0]
s = N(t, "ShaderNodeMapRange", interpolation_type="SMOOTHSTEP", ins={0: s, 1: .40, 2: .56}).outputs[0]
rock = N(t, "ShaderNodeValToRGB", ins={0: st})
rock.color_ramp.elements[0].color, rock.color_ramp.elements[0].position = (.035, .034, .045, 1), .34
rock.color_ramp.elements[1].color, rock.color_ramp.elements[1].position = (.24, .20, .19, 1), .70
m = N(t, "ShaderNodeMix", data_type="RGBA")
t.links.new(s, m.inputs[0])
t.links.new(rock.outputs[0], m.inputs[6])
m.inputs[7].default_value = (.84, .87, .93, 1)
t.links.new(m.outputs[2], p.inputs["Base Color"])
t.links.new(N(t, "ShaderNodeBump", ins={"Strength": .35, "Distance": 5., "Height": st}).outputs[0], p.inputs["Normal"])
hazed(t, p.outputs[0])

sn = bpy.data.materials.new("sol")
t = nodes(sn)
p = N(t, "ShaderNodeBsdfPrincipled")
snowy(t, p, .5)
hazed(t, p.outputs[0], .8)


def carve(X, Z, H):
    """Route tassée entre deux bourrelets, traces de pas et congères du village."""
    d = np.abs(X - road_x(Z))
    r = sm(4.6, 3.4, d)
    drift = .55 * np.exp(-((d - 5.6) / 1.1) ** 2) * (.6 + .8 * fbm(X / 3, Z / 3, 21))
    fine = .22 * (fbm(X / 1.6, Z / 1.6, 23, 4) - .5) * (1 - r) + .05 * np.sin((X - road_x(Z)) * 5.2) * r * sm(.3, .8, d)
    return H - .35 * r + drift + fine + .7 * (fbm(X / 9, Z / 9, 25, 3) - .5) * (1 - r)


near_x = np.linspace(-150, 150, 900) if wide else np.linspace(-95, 95, 760)
FGZ = -150.
sheet("proche", near_x, np.linspace(112, FGZ, 1000), FG, sn, carve)
far_z = -(np.linspace(0, 1, 1250) ** 1.3 * 3500 + 120)
sheet("montagnes", np.concatenate([np.linspace(-2300, -700, 200)[:-1], np.linspace(-700, 800, 1100), np.linspace(800, 2300, 200)[1:]]), far_z, BG, mt)

# Pistes damées, éclairées par des projecteurs : rubans posés sur le versant.
groom = bpy.data.materials.new("piste")
t = nodes(groom)
p = N(t, "ShaderNodeBsdfPrincipled", ins={"Base Color": (.92, .93, .97, 1), "Roughness": .55})
wv = N(t, "ShaderNodeTexWave", ins={0: N(t, "ShaderNodeUVMap").outputs[0], "Scale": 3., "Distortion": .3}).outputs[1]
t.links.new(N(t, "ShaderNodeBump", ins={"Strength": .25, "Distance": .3, "Height": wv}).outputs[0], p.inputs["Normal"])
hazed(t, p.outputs[0], .8)
lights = []
for k, (d0, d1, w0, w1) in enumerate(((128, 700, 8, 22), (150, 640, 7, 17))):
    ds = np.linspace(d0, d1, 160)
    cx = np.array([piste_x(q, k) for q in ds])
    w = np.interp(ds, (d0, d1), (w0, w1))
    V_, F_, UV_ = [], [], []
    for i, q in enumerate(ds):
        for j in range(9):
            f = j / 8 * 2 - 1
            x = cx[i] + f * w[i]
            hc = float(height(cx[i] + f * w[i] * .6, -q)) if abs(f) < 1 else float(height(x, -q)) - 1.2
            V_.append(B(x, max(hc, float(height(x, -q))) + (1.1 if abs(f) < 1 else -.8), -q))
            UV_.append((f * w[i] / 3, q / 3))
    for i in range(len(ds) - 1):
        for j in range(8):
            a = i * 9 + j
            F_.append((a, a + 1, a + 10, a + 9))
    me = bpy.data.meshes.new("piste")
    me.from_pydata(V_, [], F_)
    uv = me.uv_layers.new()
    for l in me.loops:
        uv.data[l.index].uv = UV_[l.vertex_index]
    for q in me.polygons:
        q.use_smooth = True
    me.materials.append(groom)
    BG.objects.link(bpy.data.objects.new("piste", me))
    for q in np.arange(d0 + 20, d1, 46):
        for sg in (-1, 1):
            if (int(q) // 46 + (sg > 0)) % 2 == 0:
                ww = float(np.interp(q, (d0, d1), (w0, w1)))
                lights.append((piste_x(q, k) + sg * ww * 1.05, -q, 2600. + 9. * q))
for x, z, e in lights:
    l = bpy.data.lights.new("proj", "POINT")
    l.energy, l.color, l.shadow_soft_size = e * 1.5, (1., .80, .52), .6
    ob = bpy.data.objects.new("proj", l)
    ob.location = B(x, float(height(x, z)) + 9, z)
    BG.objects.link(ob)

# Forêts des versants.
n = 0
while n < int(os.environ.get("SAPINS", 8200)):
    d = 135 + 640 * rng.random() ** 1.2
    x = (rng.random() * 2 - 1) * (150 + .75 * d)
    if min(abs(x - piste_x(d, 0)) - np.interp(d, (128, 700), (12, 26)), abs(x - piste_x(d, 1)) - np.interp(d, (150, 640), (11, 21))) < 0:
        continue
    if abs(x - (-14 - .035 * d)) < 9 or float(fbm(x / 70, -d / 70, 41, 3)) < .34 + .10 * rng.random():
        continue
    y = float(height(x, -d))
    if y > 265 + 40 * rng.random():
        continue
    sc_ = .75 + .75 * rng.random()
    put("epicea_c" if d > 330 else "epicea_b", x, y - .4, -d, rng.random() * 360, None, sc_ * (1.15 if d > 330 else 1.), BG)
    n += 1

# Village : la rue monte en lacet vers l'église ; façades tournées vers nous.
chimneys, lamps = [], []


def house(kind, x, z, yaw, v, col=None):
    y = min(float(height(x + dx, z + dz)) for dx in (-4, 4) for dz in (-4, 4))
    ob = put(kind, x, y + .1, z, yaw, facade(v))
    r = math.radians(yaw)
    for cx, cy, cz in CHIMNEY.get(kind, []):
        chimneys.append((x + math.cos(r) * cx + math.sin(r) * cz, y + .1 + cy, z - math.sin(r) * cx + math.cos(r) * cz))
    return ob


HOUSES = [("chalet_luxe", 27, 52, -24, 0), ("chalet", -21, 56, 32, 1), ("chalet", -27, 30, 24, 3), ("chalet", 28, 26, -30, 4), ("commerce", -17, 9, 38, 0),
          ("immeuble3", 25, 2, -22, 1), ("ferme", -34, -6, 20, 2), ("chalet", 47, 18, -30, 2), ("chalet_luxe", -26, -30, 26, 0), ("hotel", 33, -36, -14, 5),
          ("pub_eglise", 1, -58, 6, 0), ("chalet", -48, -34, 22, 4), ("chalet", 15, -62, -12, 3), ("immeuble", -24, -66, 14, 4), ("chalet", -47, -66, 18, 1),
          ("chalet", 55, -24, -24, 1), ("chalet_luxe", 36, -76, -18, 3), ("chalet", -8, -92, 8, 2), ("chalet", 14, -98, -8, 0), ("chalet", -34, -98, 16, 3),
          ("chalet", 56, -62, -26, 0), ("chalet", 52, -98, -22, 4), ("chalet", -52, -8, 28, 0)]
if wide:
    HOUSES += [("chalet_luxe", -50, 40, 34, 4), ("chalet", 52, 48, -34, 1), ("chalet", 70, 4, -30, 3), ("immeuble3", -70, -20, 28, 2), ("chalet", -72, 14, 34, 1),
               ("chalet", -76, -58, 24, 0), ("chalet_luxe", 80, -40, -28, 2), ("chalet", 78, -84, -26, 4), ("chalet", -72, -92, 20, 3), ("chalet", 96, -8, -34, 0),
               ("chalet", -98, -38, 30, 4), ("residence", 104, -70, -26, 5), ("chalet", -100, -80, 26, 2), ("chalet", 74, 34, -34, 2), ("chalet", -92, 6, 34, 3)]
for h_ in HOUSES:
    house(*h_)
for i, z in enumerate(np.arange(66, -118, -13.)):
    for sg in (-1, 1):
        zz = z + (0 if sg < 0 else 6.5)
        x = float(road_x(zz)) + sg * 6.4
        y = float(height(x, zz))
        put("lampadaire", x, y + .2, zz, 90 * sg)
        l = bpy.data.lights.new("lampe", "POINT")
        l.energy, l.color, l.shadow_soft_size = 330, (1., .58, .26), .22
        ob = bpy.data.objects.new("lampe", l)
        ob.location = B(x - sg * .8, y + 4.0, zz)
        FG.objects.link(ob)
        lamps.append((x - sg * .5, y + 4.2, zz))
for x, z, e in ((1, -46, 900), (-6, -50, 500)):       # la façade de l'église est éclairée du sol
    l = bpy.data.lights.new("eglise", "SPOT")
    l.energy, l.color, l.spot_size = e * 9, (1., .70, .40), 1.2
    ob = bpy.data.objects.new("eglise", l)
    ob.location = B(x, float(height(x, z)) + 1, z)
    ob.rotation_euler = (Vector(B(1, float(height(1, -58)) + 14, -58)) - ob.location).to_track_quat("-Z", "Y").to_euler()
    FG.objects.link(ob)
CARS = [("suv", 58, 1.9, 0, "8d1f22"), ("break", 20, -1.9, 180, "c9c2b4"), ("citadine", -22, 1.9, 0, "24424a"), ("bus", -44, -1.9, 180, "8d1f22")]
for k, z, dx, yaw, c in CARS:
    x = float(road_x(z)) + dx
    ang = math.degrees(math.atan(float(road_x(z + .5) - road_x(z - .5))))
    put(k, x, float(height(x, z)) - .1, z, yaw + ang, {"paint": (10, c)})
for i in range(26):
    z = 62 - 150 * rng.random()
    sg = 1 if rng.random() > .5 else -1
    x = float(road_x(z)) + sg * (4.9 + .8 * rng.random())
    put("passant_" + "abcd"[rng.integers(4)], x, float(height(x, z)) + .05, z, 360 * rng.random(), {"coat": (10, ["b3262a", "1f4e8c", "e2a32b", "1f6b52", "e8e6e1"][rng.integers(5)])})
R_ = {"chalet": 8.5, "chalet_luxe": 11, "ferme": 11, "commerce": 10, "immeuble3": 12, "immeuble": 11, "hotel": 14, "residence": 14, "pub_eglise": 12}
hw = 130 if wide else 78
n = tries = 0
while n < (250 if wide else 170) and tries < 9000:
    tries += 1
    x, z = (rng.random() * 2 - 1) * hw, 84 - 228 * rng.random()
    if abs(x - road_x(z)) < 9 or any(math.hypot(x - q[1], z - q[2]) < R_[q[0]] for q in HOUSES):
        continue
    if any(0 < z - q[2] < 26 and abs(x - q[1] + (z - q[2]) * q[1] / 200) < 6 for q in HOUSES) or (abs(x) < 24 and z > 40):
        continue
    if z > -105 and abs(x) < 62 and rng.random() < .55:
        continue
    put(["epicea_a", "epicea_b"][rng.integers(2)], x, float(height(x, z)) - .3, z, rng.random() * 360, None, .8 + .55 * rng.random())
    n += 1
for x, z, k in ((-15.5, 78, .95), (17.5, 74, .85), (-19.5, 71, 1.1), (22.5, 66, 1.05)):
    put("epicea_a", x, float(height(x, z)) - .4, z, rng.random() * 360, None, k)
put("guirlande", float(road_x(30)), float(height(road_x(30), 30)) + 6.2, 30, 0)

# Télécabine : pylônes et câbles du village jusqu'au col.
ca, cb = (-16, -118.), (-46, -900.)
cable = []
for q in np.linspace(0, 1, 13):
    x, z = ca[0] + (cb[0] - ca[0]) * q, ca[1] + (cb[1] - ca[1]) * q
    y = float(height(x, z))
    me, _ = raw("pylone_mat")
    put("pylone_mat", x, y, z, 0, None, 1., BG).scale = (1.5, 1.5, 13. / max(v.co.z for v in me.vertices))
    put("pylone_tete", x, y + 13, z, 0, None, 1.3, BG)
    cable.append((x, y + 13.4, z))
for sg in (-1, 1):
    cu = bpy.data.curves.new("cable", "CURVE")
    cu.dimensions, cu.bevel_depth = "3D", .07
    sp = cu.splines.new("POLY")
    pts = []
    for a, b in zip(cable, cable[1:]):
        for f in np.linspace(0, 1, 8)[:-1]:
            pts.append((a[0] + (b[0] - a[0]) * f + sg * 2.6, a[1] + (b[1] - a[1]) * f - 5 * f * (1 - f), a[2] + (b[2] - a[2]) * f))
    sp.points.add(len(pts) - 1)
    for i, q in enumerate(pts):
        sp.points[i].co = (*B(*q), 1)
    cu.materials.append(material("metal", 10, "2b2a2c"))
    BG.objects.link(bpy.data.objects.new("cable", cu))
    if sg > 0:
        track = pts

# Clarté du ciel sur les façades, vues de notre côté.
fill = bpy.data.objects.new("clarte", bpy.data.lights.new("clarte", "SUN"))
fill.data.energy, fill.data.color, fill.data.angle = .55, (.80, .78, 1.), 1.2
fill.rotation_euler = (-Vector(B(-.55, .50, .75))).to_track_quat("-Z", "Y").to_euler()
sc.collection.objects.link(fill)
walls = bpy.data.collections.new("facades")
for ob in FG.objects:
    if ob.type == "MESH" and not ob.name.startswith("proche"):
        walls.objects.link(ob)
fill.light_linking.receiver_collection = walls

# Dernier soleil : il ne touche plus que les crêtes. Une lueur bleue remplit la vallée.
sun = bpy.data.objects.new("soleil", bpy.data.lights.new("soleil", "SUN"))
sun.data.energy, sun.data.color, sun.data.angle = 9., (1., .42, .19), .012
sun.rotation_euler = (-Vector(B(-.78, .33, .64))).to_track_quat("-Z", "Y").to_euler()
sc.collection.objects.link(sun)
only = bpy.data.collections.new("cretes")
for ob in BG.objects:
    if ob.type == "MESH" and ob.name.startswith("montagnes"):
        only.objects.link(ob)
sun.light_linking.receiver_collection = only

# ------------------------------------------------------------------------------------------------ calcul
sc.render.engine = "CYCLES"
c = sc.cycles
c.samples, c.use_denoising, c.denoiser = SAMPLES, True, "OPENIMAGEDENOISE"
c.max_bounces, c.diffuse_bounces, c.glossy_bounces, c.transparent_max_bounces = 5, 3, 2, 12
c.sample_clamp_indirect = 6.
c.use_adaptive_sampling, c.adaptive_threshold = True, .02
c.use_light_tree = True
sc.render.threads_mode = "AUTO"
sc.render.resolution_x, sc.render.resolution_y = int(W * SCALE), int(HH * SCALE)
sc.render.resolution_percentage = 100
sc.view_settings.view_transform = "AgX"
sc.view_settings.look = "AgX - Medium High Contrast"
sc.view_settings.exposure = .4
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_mode = "RGBA"
if PART == "fond":
    for ob in FG.objects:
        if ob.type != "LIGHT" and not ob.name.startswith("proche"):
            ob.hide_render = True
if PART == "village":
    sc.render.film_transparent = True
    for ob in BG.objects:
        if ob.type != "LIGHT":
            ob.visible_camera = False
sc.render.filepath = os.path.abspath(OUT)
bpy.context.view_layer.update()


def proj(q):
    v = world_to_camera_view(sc, cam, Vector(B(*q)))
    return [round(v.x, 4), round(1 - v.y, 4), round(v.z, 1)]


json.dump({"w": W, "h": HH, "f": .5 / math.tan(cam.data.angle / 2), "cheminees": [proj(q) for q in chimneys], "lampes": [proj(q) for q in lamps], "cable": [proj(q) for q in track]},
          open(os.path.splitext(OUT)[0] + ".json", "w"))
bpy.ops.render.render(write_still=True)
