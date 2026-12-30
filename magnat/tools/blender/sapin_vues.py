"""Épicéa enneigé très détaillé, rendu sous 8 angles et 3 hauteurs de vue vers une planche unique (assets/street/sapins.webp).
Le jeu n'affiche ensuite que deux triangles par arbre (render/street/fir.gdshader), choisis selon la position de la caméra.
Canaux : R lumière et creux, G part de neige, B teinte des aiguilles, A découpe.
Usage : /home/user/tools/bl/bin/python sapin_vues.py <dossier de travail> [apercu] [ete] [meleze]"""
# meleze : silhouette claire et étagée ; avec « ete », ses aiguilles (vertes ou dorées dans le jeu), sinon ses branches nues enneigées.
import math
import os
import sys
import bpy
import numpy as np

OUT = sys.argv[1]
QUICK = "apercu" in sys.argv
BARE = "ete" in sys.argv           # sans neige
LARCH = "meleze" in sys.argv
W, H = 256, 384                  # une vue
AZ, EL = 8, [10., 34., 60.]
TOP = 10.0                       # hauteur de l'arbre (m)
FRAME = 12.4                     # hauteur cadrée (m)
rng = np.random.default_rng(7)


def rot(v, axis, a):
    axis = axis / np.linalg.norm(axis)
    return v * math.cos(a) + np.cross(axis, v) * math.sin(a) + axis * np.dot(axis, v) * (1 - math.cos(a))


tri, tone = [], []               # aiguilles
snow = []                        # coussins de neige : (centre, axe, travers, demi-longueur, demi-largeur, épaisseur)


def needles(a, b, up, n, ln, t):
    """Manchon d'aiguilles autour d'un rameau a-b."""
    if LARCH:
        wood.append((a, b))
        if not BARE:
            return
        n, ln = int(n * .62), ln * .95
    ax = (b - a) / max(np.linalg.norm(b - a), 1e-6)
    side = np.cross(ax, up)
    side /= max(np.linalg.norm(side), 1e-6)
    top = np.cross(side, ax)
    for k in range(n):
        p = a + (b - a) * (k + rng.random()) / n
        th = rng.uniform(-math.pi, math.pi)
        d = side * math.cos(th) + top * math.sin(th) * .75 + ax * .85
        d /= np.linalg.norm(d)
        q = p + d * ln * rng.uniform(.75, 1.15)
        w = np.cross(d, ax)
        w = w / max(np.linalg.norm(w), 1e-6) * .011
        tri.append((p - w, p + w, q))
        tone.append(t + rng.uniform(-.12, .12))


wood = []


def branch(z, yaw, ln, droop, age):
    out = np.array([math.cos(yaw), math.sin(yaw), 0.])
    up = np.array([0., 0., 1.])
    side = np.cross(out, up)
    pts = []
    n = 9
    lift = .10 * ln if age < .3 else .02 * ln
    for i in range(n + 1):
        s = i / n
        # La branche part vers le bas puis relève sa pointe, comme un épicéa chargé.
        pts.append(np.array([0., 0., z]) + out * ln * s + up * (lift * s - droop * ln * (s ** 1.35) + .20 * ln * max(0., s - .62) ** 1.2) + side * math.sin(s * 5 + yaw * 7) * .03 * ln)
    t = .35 + .4 * rng.random()
    for i in range(n):
        a, b = pts[i], pts[i + 1]
        s = (i + .5) / n
        if s > .12:
            needles(a, b, up, int(26 * ln / n * 3) + 6, .13, t + .25 * s)
        if i < 1:
            continue
        # Rameaux latéraux, pendants.
        for sd in (-1, 1):
            tl = ln * .46 * (1. - .72 * s) * rng.uniform(.75, 1.15) + .10
            d = side * sd * .80 + (b - a) / np.linalg.norm(b - a) * .72 + up * rng.uniform(-.34, -.06)
            d /= np.linalg.norm(d)
            m = 3
            p0 = a + (b - a) * rng.random()
            for j in range(m):
                p1 = p0 + (d + up * -.10 * j) * tl / m
                needles(p0, p1, up, int(30 * tl / m * 3) + 5, .115, t + .30 * (j + 1) / m)
                p0 = p1
    # Neige : un tapis bosselé sur le dessus de la branche.
    if rng.random() < .93:
        i0 = 1 + int(rng.integers(0, 2))
        for i in range(i0, n):
            s = (i + .5) / n
            if rng.random() < .30:
                continue
            c = (pts[i] + pts[i + 1]) * .5 + up * .055
            ax = pts[i + 1] - pts[i]
            wd = ln * .235 * (1. - .62 * s) * rng.uniform(.7, 1.1) + .06
            snow.append((c + side * rng.uniform(-.04, .04), ax / np.linalg.norm(ax), side, np.linalg.norm(ax) * .72, wd, rng.uniform(.06, .11) + .02 * ln))
            for sd in (-1, 1):
                if rng.random() < .42:
                    snow.append((c + side * sd * wd * rng.uniform(.8, 1.25) - up * rng.uniform(.05, .12) + ax * .3, (ax / np.linalg.norm(ax) + side * sd * .7), side, wd * .55 + .05, wd * .38 + .03, rng.uniform(.04, .07)))


z = .85 if not LARCH else 1.5
while z < TOP - .35:
    f = (z - .85) / (TOP - .85)
    ln = (2.25 * (1. - f) ** .86 + .10) if not LARCH else 1.75 * (1. - f) ** .70 * rng.uniform(.75, 1.15) + .10
    per = max(5, int(round(11 - 5 * f))) if not LARCH else max(4, int(round(7 - 3 * f)))
    y0 = rng.random() * 6.28
    for k in range(per):
        branch(z + rng.uniform(-.10, .10), y0 + 6.283 * k / per + rng.uniform(-.18, .18), ln * rng.uniform(.80, 1.12), (.44 - .34 * f) * (.45 if LARCH else 1.) + rng.uniform(-.05, .05), f)
    z += .46 - .20 * f if not LARCH else .52 - .20 * f
needles(np.array([0., 0., TOP - .9]), np.array([0., 0., TOP]), np.array([1., 0., 0.]), 150, .14, .7)
snow.append((np.array([0., 0., TOP - .02]), np.array([1., 0., .1]), np.array([0., 1., 0.]), .07, .07, .10))
if LARCH and not BARE:      # rameaux nus : fines lames sombres ; la neige n'en couvre qu'une partie
    for a, b in wood:
        ax = b - a
        for w in (np.cross(ax, [0., 0., 1.]), np.cross(ax, [1., .3, 0.])):
            w = w / max(np.linalg.norm(w), 1e-6) * (.010 + .012 * np.linalg.norm(ax))
            tri += [(a - w, a + w, b + w * .6), (a - w, b + w * .6, b - w * .6)]
            tone += [.3, .3]
    snow = [(c, a, s_, hl, w * .55, t * .8) for c, a, s_, hl, w, t in snow if rng.random() < .75]
print("aiguilles", len(tri), "neige", len(snow))

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene


def mat(name, attr=None, emit=None, col=(.8, .8, .8)):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    if emit is None:
        b = nt.nodes.new("ShaderNodeBsdfDiffuse")
        b.inputs["Color"].default_value = (*col, 1)
        nt.links.new(b.outputs[0], out.inputs[0])
        return m
    e = nt.nodes.new("ShaderNodeEmission")
    e.inputs["Color"].default_value = (*emit, 1)
    if attr:
        a = nt.nodes.new("ShaderNodeAttribute")
        a.attribute_name = attr
        nt.links.new(a.outputs["Color"], e.inputs["Color"])
    nt.links.new(e.outputs[0], out.inputs[0])
    return m


def mesh(name, v, f):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(p) for p in v], [], f)
    o = bpy.data.objects.new(name, me)
    sc.collection.objects.link(o)
    return o


V = np.array(tri).reshape(-1, 3)
me = bpy.data.meshes.new("aiguilles")
me.vertices.add(len(V))
me.vertices.foreach_set("co", V.ravel())
me.loops.add(len(V))
me.loops.foreach_set("vertex_index", np.arange(len(V)))
me.polygons.add(len(tri))
me.polygons.foreach_set("loop_start", np.arange(0, len(V), 3))
me.update()
ca = me.color_attributes.new("ton", "FLOAT_COLOR", "POINT")
tv = np.repeat(np.clip(tone, 0, 1), 3)
ca.data.foreach_set("color", np.stack([tv * 0, tv * 0, tv, tv * 0 + 1], 1).ravel())
needle = bpy.data.objects.new("aiguilles", me)
sc.collection.objects.link(needle)
if BARE:
    snow = snow[-1:]
# Coussins de neige : ellipsoïdes bosselés.
sv, sf = [], []
NU, NV = 9, 6
for c, ax, sd, hl, hw, th in snow:
    ax = ax / np.linalg.norm(ax)
    sd = np.cross(np.cross(ax, sd), ax)
    sd /= np.linalg.norm(sd)
    up = np.cross(ax, sd)
    if up[2] < 0:
        up = -up
    o = len(sv)
    ph = rng.random(4) * 6.28
    for j in range(NV + 1):
        la = -math.pi / 2 + math.pi * j / NV
        for i in range(NU):
            lo = 2 * math.pi * i / NU
            r = 1. + .18 * math.sin(3 * lo + ph[0]) + .12 * math.sin(5 * lo + ph[1])
            zz = math.sin(la)
            sv.append(c + ax * math.cos(la) * math.cos(lo) * hl * r + sd * math.cos(la) * math.sin(lo) * hw * r + up * (zz if zz > 0 else zz * .35) * th)
    for j in range(NV):
        for i in range(NU):
            sf.append((o + j * NU + i, o + j * NU + (i + 1) % NU, o + (j + 1) * NU + (i + 1) % NU, o + (j + 1) * NU + i))
white = mesh("neige", sv, sf)
for p in white.data.polygons:
    p.use_smooth = True
tk = []
for zz, r in ((-.6, .24), (1.5, .19), (6., .09), (9.4, .02)):
    tk += [(r * math.cos(a), r * math.sin(a), zz) for a in np.linspace(0, 6.283, 9)[:-1]]
trunk = mesh("tronc", tk, [(8 * j + i, 8 * j + (i + 1) % 8, 8 * j + 8 + (i + 1) % 8, 8 * j + 8 + i) for j in range(3) for i in range(8)])

sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.use_denoising = False
sc.render.film_transparent = True
sc.render.resolution_x, sc.render.resolution_y = W, H
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_mode = "RGBA"
sc.view_settings.view_transform = "Raw"
world = bpy.data.worlds.new("ciel")
sc.world = world
world.use_nodes = True
nt = world.node_tree
nt.nodes.clear()
bg = nt.nodes.new("ShaderNodeBackground")
ow = nt.nodes.new("ShaderNodeOutputWorld")
geo = nt.nodes.new("ShaderNodeNewGeometry")
sep = nt.nodes.new("ShaderNodeSeparateXYZ")
mp = nt.nodes.new("ShaderNodeMapRange")
mp.inputs["From Min"].default_value, mp.inputs["From Max"].default_value = -1., .8
mp.inputs["To Min"].default_value, mp.inputs["To Max"].default_value = .25, 1.25
nt.links.new(geo.outputs["Incoming"], sep.inputs[0])
inv = nt.nodes.new("ShaderNodeMath")
inv.operation = "MULTIPLY"
inv.inputs[1].default_value = -1.
nt.links.new(sep.outputs["Z"], inv.inputs[0])
nt.links.new(inv.outputs[0], mp.inputs["Value"])
nt.links.new(mp.outputs[0], bg.inputs["Strength"])
nt.links.new(bg.outputs[0], ow.inputs[0])
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.type = "ORTHO"
cam.data.ortho_scale = FRAME
cam.data.sensor_fit = "VERTICAL"
sc.collection.objects.link(cam)
sc.camera = cam
from mathutils import Vector
C = Vector((0, 0, TOP * .5))


def view(az, el):
    a, e = math.radians(az), math.radians(el)
    d = Vector((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e)))
    cam.location = C + d * 40
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()


def shoot(path, spp):
    sc.cycles.samples = spp
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(path)
    im.colorspace_settings.name = "Non-Color"
    px = np.empty(W * H * 4, np.float32)
    im.pixels.foreach_get(px)
    bpy.data.images.remove(im)
    return px.reshape(H, W, 4)[::-1]


GREY, WHITE, WOOD = mat("gris", col=(.62, .62, .62)), mat("blanc", col=(.86, .86, .86)), mat("bois", col=(.35, .35, .35))
E_N, E_S, E_T = mat("m_a", attr="ton", emit=(0, 0, 1)), mat("m_n", emit=(0, 1, 0)), mat("m_t", emit=(1, 0, 0))
azs = range(AZ) if not QUICK else [0, 3]
els = EL
sheet = np.zeros((H * len(els), W * len(list(azs)), 4), np.float32)
for r, el in enumerate(els):
    for c, k in enumerate(azs):
        view(k * 360. / AZ, el)
        for o, m in ((needle, GREY), (white, WHITE), (trunk, WOOD)):
            o.data.materials.clear()
            o.data.materials.append(m)
        light = shoot(OUT + "/a.png", 48)
        for o, m in ((needle, E_N), (white, E_S), (trunk, E_T)):
            o.data.materials.clear()
            o.data.materials.append(m)
        ident = shoot(OUT + "/b.png", 24)
        al = np.maximum(ident[..., 3], 1e-4)
        cell = np.stack([np.clip(light[..., 0], 0, 1), np.clip(ident[..., 1], 0, 1), np.clip(ident[..., 2] + ident[..., 0] * .02, 0, 1), ident[..., 3]], -1)
        sheet[r * H:(r + 1) * H, c * W:(c + 1) * W] = cell
np.save(OUT + "/planche" + ("_meleze" if LARCH else "") + ("_ete" if BARE else "") + ".npy", sheet)
print("planche", sheet.shape, "alpha moyen", sheet[..., 3].mean(), "lumière", sheet[..., 0][sheet[..., 3] > .9].mean())
print('Ensuite : python3 tools/make_firs.py', OUT)
