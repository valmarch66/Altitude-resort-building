"""Grande télécabine de l'accueil, calculée par Cycles sur transparence : laque carmin, filets dorés, verre panoramique, salon éclairé.
python3 tools/blender/gondole.py <sortie.png> [échelle] [échantillons]
L'image cadre la cabine et son bras ; le câble passe au point écrit dans <sortie>.json (fraction de l'image)."""
import json
import math
import os
import sys

import bpy
import numpy as np
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector

OUT = sys.argv[1]
SCALE = float(sys.argv[2]) if len(sys.argv) > 2 else .4
SAMPLES = int(sys.argv[3]) if len(sys.argv) > 3 else 32
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
rng = np.random.default_rng(4)


def lin(h):
    return tuple((int(h[i:i + 2], 16) / 255) ** 2.2 for i in (0, 2, 4)) + (1.,)


def mat(name, col, rough=.4, metal=0., coat=0., emit=None, power=0.):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = lin(col)
    p.inputs["Roughness"].default_value, p.inputs["Metallic"].default_value = rough, metal
    p.inputs["Coat Weight"].default_value, p.inputs["Coat Roughness"].default_value = coat, .04
    if emit:
        p.inputs["Emission Color"].default_value, p.inputs["Emission Strength"].default_value = lin(emit), power
    return m


RED = mat("laque", "7c0914", .30, .30, 1.)
DEEP = mat("laque_sombre", "4a0a12", .35, .2, 1.)
GOLD = mat("or", "e9b765", .22, 1.)
STEEL = mat("acier", "30343c", .35, .9)
CHROME = mat("chrome", "c9ced6", .18, 1.)
SEAT = mat("cuir", "ead9bf", .5)
WOOD = mat("noyer", "6b4226", .35, 0., .5)
RUBBER = mat("joint", "0e0f12", .5)
LIGHT = mat("lumiere", "ffd9a0", .5, 0., 0., "ffb765", 16.)
LENS = mat("feu", "ffe9c8", .3, 0., 0., "ffd08a", 40.)
SNOW = mat("neige", "f2f5fb", .75)
SNOW.node_tree.nodes["Principled BSDF"].inputs["Subsurface Weight"].default_value = .3
SKI = [mat("ski_a", "f3f0e8", .25, 0., 1.), mat("ski_b", "1c3f63", .25, 0., 1.), mat("ski_c", "d9912c", .25, 0., 1.)]
GLASS = bpy.data.materials.new("verre")
GLASS.use_nodes = True
t = GLASS.node_tree
t.nodes.clear()
gl, tr, mx, fr, ou = (t.nodes.new(k) for k in ("ShaderNodeBsdfGlossy", "ShaderNodeBsdfTransparent", "ShaderNodeMixShader", "ShaderNodeFresnel", "ShaderNodeOutputMaterial"))
gl.inputs["Roughness"].default_value = .02
tr.inputs["Color"].default_value = (.80, .86, .90, 1)
fr.inputs["IOR"].default_value = 1.55
t.links.new(fr.outputs[0], mx.inputs[0])
t.links.new(tr.outputs[0], mx.inputs[1])
t.links.new(gl.outputs[0], mx.inputs[2])
t.links.new(mx.outputs[0], ou.inputs[0])

# ---------------------------------------------------------------------------------------------- coque
PROF = np.array([(0., .56), (.04, .74), (.14, .86), (.34, .935), (.62, .975), (.92, 1.), (1.40, .995), (1.90, .955), (2.14, .89), (2.30, .78), (2.40, .60), (2.45, .30), (2.46, .0)])
HX, HY, POW = 1.22, 1.36, 3.6


def prof(z):
    """Demi-largeur relative à la hauteur z : Catmull-Rom sur le profil, sans dépassement."""
    k = int(np.clip(np.searchsorted(PROF[:, 0], z) - 1, 0, len(PROF) - 2))
    a, b = PROF[k], PROF[k + 1]
    m = lambda i: (PROF[min(i + 1, len(PROF) - 1)] - PROF[max(i - 1, 0)])
    s = lambda i: m(i)[1] / max(m(i)[0], 1e-6)
    h = b[0] - a[0]
    t = np.clip((z - a[0]) / h, 0, 1)
    return max(0., (2 * t ** 3 - 3 * t * t + 1) * a[1] + (t ** 3 - 2 * t * t + t) * h * s(k) + (-2 * t ** 3 + 3 * t * t) * b[1] + (t ** 3 - t * t) * h * s(k + 1))


def shell(a, z, off=0.):
    r = prof(z)
    c, s = math.cos(a), math.sin(a)
    f = lambda q: abs(q) ** (2 / POW) * (1 if q >= 0 else -1)
    return Vector(((HX * r + off) * f(c), (HY * r + off) * f(s), z))


def patch(name, a0, a1, z0, z1, m, off=0., thick=.03, na=48, nz=16, bevel=.008):
    """Panneau de la coque entre deux angles et deux hauteurs."""
    vs, fs = [], []
    closed = abs(a1 - a0 - math.tau) < 1e-6
    n = na if closed else na + 1
    zs = np.linspace(z0, z1, nz + 1)
    for z in zs:
        for i in range(n):
            vs.append(shell(a0 + (a1 - a0) * i / na, float(z), off))
    for j in range(nz):
        for i in range(na):
            q = (i + 1) % n
            fs.append((j * n + i, j * n + q, j * n + n + q, j * n + n + i))
    return solid(name, vs, fs, m, thick, bevel)


def solid(name, vs, fs, m, thick=0., bevel=0., smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata(vs, [], fs)
    me.materials.append(m)
    for p in me.polygons:
        p.use_smooth = smooth
    ob = bpy.data.objects.new(name, me)
    sc.collection.objects.link(ob)
    if thick:
        q = ob.modifiers.new("e", "SOLIDIFY")
        q.thickness, q.offset = thick, -1.
    if bevel:
        q = ob.modifiers.new("b", "BEVEL")
        q.width, q.segments, q.limit_method = bevel, 2, "ANGLE"
    return ob


def box(c, h, m, bevel=.02, rot=(0, 0, 0)):
    vs = [Vector((sx * h[0], sy * h[1], sz * h[2])) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    fs = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    ob = solid("boite", vs, fs, m, 0., 0.)
    ob.location, ob.rotation_euler = c, rot
    q = ob.modifiers.new("b", "BEVEL")
    q.width, q.segments = bevel, 5
    return ob


def tube(pts, r, m, cyc=False, smooth=True):
    cu = bpy.data.curves.new("t", "CURVE")
    cu.dimensions, cu.bevel_depth, cu.bevel_resolution, cu.use_fill_caps = "3D", r, 6, True
    sp = cu.splines.new("NURBS" if smooth else "POLY")
    sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        sp.points[i].co = (*p, 1)
    sp.use_cyclic_u = cyc
    if smooth:
        sp.order_u, sp.use_endpoint_u, sp.resolution_u = 4, not cyc, 16
    cu.materials.append(m)
    ob = bpy.data.objects.new("t", cu)
    sc.collection.objects.link(ob)
    return ob


ring = lambda z, off, n=160: [shell(math.tau * i / n, z, off) for i in range(n)]
Z0, Z1 = .80, 2.06                          # allège et linteau des vitres
patch("caisse", 0, math.tau, .02, Z0, RED, na=160, nz=24, thick=.05)
patch("jupe", 0, math.tau, .0, .20, DEEP, .012, na=160, nz=10, thick=.03)
patch("toit", 0, math.tau, Z1, 2.455, RED, na=160, nz=22, thick=.05)
for z, r in ((Z0 + .005, .016), (Z1 - .005, .016), (.205, .012), (2.17, .010)):
    tube(ring(z, .012), r, GOLD, True)
patch("vitre", 0, math.tau, Z0, Z1, GLASS, -.012, na=160, nz=18, thick=0., bevel=0.)
# Montants : quatre angles fins, et l'encadrement de la porte (côté +x).
corner = [math.atan2(sy, sx) for sx in (1, -1) for sy in (1, -1)]
for a in corner:
    patch("montant", a - .10, a + .10, Z0 - .02, Z1 + .02, RED, .004, .05, 8, 18)
door = .235
for a in (-door, 0., door):
    w = .0016 if a == 0. else .010
    patch("porte", a - w, a + w, .22, Z1 + .03, RUBBER if a == 0. else RED, .006 if a else .002, .04, 4, 40)
for s in (-1, 1):
    tube([shell(s * (door + .016), z, .014) for z in np.linspace(.23, Z1, 24)], .009, GOLD)
    tube([shell(s * .018, z, .05) for z in np.linspace(1.02, 1.42, 6)], .013, GOLD)        # poignées
patch("fond_dos", math.pi - .012, math.pi + .012, Z0, Z1, RED, .0, .03, 4, 18)
for s in (-1, 1):
    patch("milieu", s * math.pi / 2 - .010, s * math.pi / 2 + .010, Z0, Z1, RED, .0, .03, 4, 18)
# Emblème : deux sommets dorés dans un cercle, sur chaque vantail d'extrémité.
for a in (-math.pi / 2,):
    c = shell(a, .50, .02)
    tube([c + Vector((math.cos(q) * .17, 0, math.sin(q) * .17)) for q in np.linspace(0, math.tau, 40)[:-1]], .010, GOLD, True)
    for dx, h in ((-.045, .15), (.055, .10)):
        solid("sommet", [c + Vector((dx - h * .62, -.008, -.075)), c + Vector((dx + h * .62, -.008, -.075)), c + Vector((dx, -.008, -.075 + h))], [(0, 1, 2)], GOLD, .012, .002, False)

# ---------------------------------------------------------------------------------------------- salon
patch("plancher", 0, math.tau, .30, .33, WOOD, -.05, na=100, nz=1, thick=0., bevel=0.)
solid("sol", [shell(math.tau * i / 80, .32, -.05) for i in range(80)], [tuple(range(80))], WOOD, 0., 0., False)
for s in (-1, 1):
    y = s * .95
    box((-.05, y, .56), (.86, .25, .075), SEAT, .06)
    box((-.05, y + s * .20, .92), (.86, .07, .30), SEAT, .06, (s * -.12, 0, 0))
    box((-.05, y - s * .06, .41), (.70, .16, .09), WOOD, .02)
    for i in range(5):
        tube([Vector((-.05 + (i - 2) * .34, y - s * .02 + s * .15, .70 + .52 * q)) + Vector((0, s * .06 * q - s * .0, 0)) for q in (0, .5, 1)], .006, GOLD)
box((-.30, .80, .72), (.17, .17, .06), mat("coussin", "8e0f1a", .8), .05, (.5, 0, .3))
box((.35, -.82, .72), (.17, .17, .06), mat("coussin2", "c8923e", .8), .05, (-.5, 0, -.2))
for x in (-.62, .62):
    tube([Vector((x, .45, .33)), Vector((x, .45, 2.35))], .017, GOLD, smooth=False)
solid("plafond", [shell(math.tau * i / 80, 2.10, -.06) for i in range(80)], [tuple(range(79, -1, -1))], WOOD, 0., 0., False)
tube([Vector((math.cos(q) * .62, math.sin(q) * .70, 2.06)) for q in np.linspace(0, math.tau, 60)[:-1]], .024, LIGHT, True)
tube([shell(math.tau * i / 120, Z1 - .02, -.10) for i in range(120)], .007, LIGHT, True)

# ---------------------------------------------------------------------------------------------- dehors
for sg in (-1,):                             # porte-skis à gauche de la porte
    y = sg * .86
    x = HX + .09
    box((x, y, .42), (.075, .27, .035), STEEL, .015)
    box((x - .02, y, 1.02), (.05, .27, .020), GOLD, .01)
    for i in range(3):
        yy = y + (i - 1) * .165
        for d in (-.03, .03):
            if (i + (sg > 0)) % 3 == 2 and d > 0:
                continue
            pts = [Vector((x + .0, yy + d, .47)), Vector((x - .015, yy + d, 1.2)), Vector((x - .035, yy + d, 2.0)), Vector((x + .01, yy + d, 2.16)), Vector((x + .07, yy + d, 2.22))]
            vs, fs = [], []
            P = [pts[0].lerp(pts[1], q) for q in np.linspace(0, 1, 6)] + [pts[1].lerp(pts[2], q) for q in np.linspace(0, 1, 8)[1:]] + pts[3:]
            for k, p in enumerate(P):
                w = .024 + (.006 if k > len(P) - 4 else 0.) - (.014 if k == len(P) - 1 else 0.)
                vs += [p + Vector((0, -w, 0)), p + Vector((0, w, 0))]
            for k in range(len(P) - 1):
                fs.append((2 * k, 2 * k + 1, 2 * k + 3, 2 * k + 2))
            solid("ski", vs, fs, SKI[(i + (sg > 0)) % 3], .014, .003)
for a in (-math.pi / 2 - .30, -math.pi / 2 + .30):
    p = shell(a, .285, .012)
    o = box(p, (.10, .02, .022), LENS, .015)

# Neige sur le toit : coussin irrégulier, quelques glaçons.
vs, fs, nr, na = [], [], 26, 90
for j in range(nr + 1):
    q = j / nr
    for i in range(na):
        a = math.tau * i / na
        edge = 2.235 + .035 * math.sin(a * 5 + 1) + .025 * math.sin(a * 11 + 2.3)
        z = 2.46 - (2.46 - edge) * q ** 2.2
        p = shell(a, min(z, 2.4595), .0) if q > .02 else Vector((0, 0, 2.46))
        r = prof(z)
        up = .082 * (1 - q ** 5) * (1 + .22 * math.sin(p.x * 4 + 1) * math.cos(p.y * 3.3)) + .012 * math.sin(p.x * 13) * math.sin(p.y * 11)
        out = 1 + .035 * (1 - q ** 8)
        vs.append(Vector((p.x * out, p.y * out, z + up)))
for j in range(nr):
    for i in range(na):
        fs.append((j * na + i, j * na + (i + 1) % na, j * na + na + (i + 1) % na, j * na + na + i))
sn = solid("neige", vs, fs, SNOW, .02, 0.)
sn.modifiers.new("s", "SUBSURF").render_levels = 1

# Bras, amortisseur, pince et chariot.
TOP = 4.55
tube([Vector((0, 0, 2.40)), Vector((0, 0, 2.75)), Vector((0, .02, 3.0)), Vector((0, .34, 3.35)), Vector((0, .42, 3.8)), Vector((0, .30, 4.2)), Vector((0, .02, 4.36)), Vector((0, 0, TOP - .06))], .058, STEEL)
tube([Vector((0, 0, 2.44)), Vector((0, 0, 2.72))], .11, STEEL, smooth=False)
tube([Vector((0, 0, 2.70)), Vector((0, 0, 2.745))], .125, GOLD, smooth=False)
tube([Vector((0, .40, 3.62)), Vector((0, .42, 3.70))], .072, GOLD, smooth=False)
box((0, 0, TOP - .10), (.10, .34, .055), STEEL, .03)
box((0, 0, TOP + .02), (.075, .20, .075), RED, .03)
for y in (-.27, .27):
    tube([Vector((-.07, y, TOP - .02)), Vector((.07, y, TOP - .02))], .085, CHROME, smooth=False)

# ---------------------------------------------------------------------------------------------- lumière et vue
W, H = 1200, 1900
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
az, el, dist = math.radians(-40), math.radians(-3.5), 17.
aim = Vector((0, 0, 2.26))
eye = aim + Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el))) * dist
cam.location, cam.rotation_euler = eye, (aim - eye).to_track_quat("-Z", "Y").to_euler()
cam.data.sensor_fit, cam.data.angle = "VERTICAL", 2 * math.atan(2.62 / dist)
sc.world = bpy.data.worlds.new("w")
sc.world.use_nodes = True
wt = sc.world.node_tree
wt.nodes.clear()
tc, sep, rp, bg, ow = (wt.nodes.new(k) for k in ("ShaderNodeTexCoord", "ShaderNodeSeparateXYZ", "ShaderNodeValToRGB", "ShaderNodeBackground", "ShaderNodeOutputWorld"))
wt.links.new(tc.outputs["Generated"], sep.inputs[0])
wt.links.new(sep.outputs[2], rp.inputs[0])
cr = rp.color_ramp
cr.elements[0].position, cr.elements[0].color = 0., (.30, .36, .56, 1)
cr.elements[1].position, cr.elements[1].color = 1., (.03, .08, .24, 1)
for q, c in ((.46, (.42, .42, .62, 1)), (.505, (1.2, .62, .38, 1)), (.60, (.72, .42, .42, 1)), (.74, (.16, .20, .42, 1))):
    cr.elements.new(q).color = c
wt.links.new(rp.outputs[0], bg.inputs[0])
bg.inputs[1].default_value = .75
wt.links.new(bg.outputs[0], ow.inputs[0])


def area(pos, to, size, power, col, sy=None):
    l = bpy.data.lights.new("a", "AREA")
    l.energy, l.color, l.size = power, col, size
    if sy:
        l.shape, l.size_y = "RECTANGLE", sy
    o = bpy.data.objects.new("a", l)
    o.location, o.rotation_euler = pos, (Vector(to) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
    o.visible_camera = False
    sc.collection.objects.link(o)


rt = Vector((-math.sin(az), math.cos(az), 0))          # droite de l'image
fw = Vector((math.cos(az), math.sin(az), 0))           # vers la caméra
area(rt * 7 + fw * 1.5 + Vector((0, 0, 3.4)), (0, 0, 1.4), 2.2, 1100, (1., .60, .34), 5.)      # couchant
area(rt * -6 + fw * 4 + Vector((0, 0, 4.6)), (0, 0, 1.4), 3.5, 420, (.62, .74, 1.), 5.)       # ciel
area(rt * -4 + fw * -5 + Vector((0, 0, 4.)), (0, 0, 1.8), 2., 420, (.80, .84, 1.))            # contre-jour
area(rt * 1.5 + fw * 7 + Vector((0, 0, -1.5)), (0, 0, .8), 4., 90, (1., .80, .66))
l = bpy.data.lights.new("salon", "POINT")
l.energy, l.color, l.shadow_soft_size = 260, (1., .60, .28), .3
o = bpy.data.objects.new("salon", l)
o.location = (0, 0, 1.85)
sc.collection.objects.link(o)

sc.render.engine = "CYCLES"
c = sc.cycles
c.samples, c.use_denoising, c.denoiser = SAMPLES, True, "OPENIMAGEDENOISE"
c.max_bounces, c.transparent_max_bounces, c.sample_clamp_indirect = 7, 12, 6.
sc.render.film_transparent, c.film_transparent_glass = True, True
sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = int(W * SCALE), int(H * SCALE), 100
sc.view_settings.view_transform, sc.view_settings.look, sc.view_settings.exposure = "AgX", "AgX - Medium High Contrast", .35
sc.render.image_settings.file_format, sc.render.image_settings.color_mode = "PNG", "RGBA"
sc.render.filepath = os.path.abspath(OUT)
bpy.context.view_layer.update()
v = world_to_camera_view(sc, cam, Vector((0, 0, TOP + .03)))
u = world_to_camera_view(sc, cam, Vector((0, 0, 0)))
json.dump({"w": W, "h": H, "pince": [round(v.x, 4), round(1 - v.y, 4)], "bas": round(1 - u.y, 4)}, open(os.path.splitext(OUT)[0] + ".json", "w"))
bpy.ops.render.render(write_still=True)
