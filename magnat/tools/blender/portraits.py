"""ANCIEN style, remplacé par tools/portraits (illustrations). Gardé pour mémoire.
Portraits des candidats majordomes : bustes stylisés modelés ici (personnages inventés) et calculés par Cycles.
<python avec bpy> tools/blender/portraits.py <nom|tous> <dossier> [taille] [échantillons]"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

lin = lambda h: tuple(((int(h[i:i + 2], 16) / 255) ** 2.2) for i in (0, 2, 4)) + (1.,)

PEOPLE = {
    "ines": dict(skin="e0ab86", hair="3a2418", style="queue", eye="5a3d22", jacket="d8623f", shirt="f3efe6", neck="ouvert", fem=1, age=0., bg="f1c9a8", smile=1.),
    "hugo": dict(skin="d9a07c", hair="6d4526", style="court", eye="3f6b8a", jacket="24507a", shirt="eef1f5", neck="ouvert", fem=0, age=.1, bg="a9c6dc", smile=.9),
    "jeanne": dict(skin="8a5638", hair="1c1412", style="chignon", eye="2f1c12", jacket="1f5a4c", shirt="f2ead9", neck="foulard", fem=1, age=.2, bg="c3d8c4", smile=1.),
    "nadia": dict(skin="c98f68", hair="2a1a14", style="carre", eye="3d2716", jacket="7a3b4e", shirt="efe7dc", neck="roule", fem=1, age=.45, bg="dcbcc4", smile=.6, glasses="2a2022"),
    "thomas": dict(skin="e6b799", hair="8d8a86", style="cote", eye="4f6f7d", jacket="4a4f5c", shirt="e8edf4", neck="cravate", tie="8d2f2c", fem=0, age=.65, bg="c4c9d4", smile=.4, glasses="b58a3c"),
    "emile": dict(skin="e2ad8d", hair="efece6", style="degarni", eye="4a5a48", jacket="1b2233", shirt="f7f5f0", neck="noeud", tie="15161c", fem=0, age=1., bg="e6cf9a", smile=.75, moustache=1),
    # Concurrents et commissaire-priseur (sim/rivals.gd)
    "valbrune": dict(skin="e3b596", hair="b9b4ac", style="cote", eye="51707c", jacket="1a1f2e", shirt="f6f4f0", neck="cravate", tie="6e1f2e", fem=0, age=.75, bg="b9a27a", smile=.25, rival=1),
    "orsat": dict(skin="e8b999", hair="7a3420", style="carre", eye="4b7a55", jacket="b8432f", shirt="f2ece2", neck="ouvert", fem=1, age=.35, bg="d8b39b", smile=.9, rival=1),
    "lac": dict(skin="ddab88", hair="cfcac2", style="chignon", eye="3f6f8f", jacket="3f6d86", shirt="eef2f5", neck="foulard", fem=1, age=.8, bg="a9c4cf", smile=.5, glasses="33475a", rival=1),
    "morel": dict(skin="cf9a72", hair="231813", style="court", eye="3a2517", jacket="26282d", shirt="dfe5ec", neck="ouvert", fem=0, age=.25, bg="c98a5a", smile=.6, stubble=1, rival=1),
    "ravel": dict(skin="b97d55", hair="18110f", style="queue", eye="2c1a11", jacket="38444a", shirt="cfd6d6", neck="roule", fem=1, age=.4, bg="9aa7a4", smile=.15, rival=1),
    "carrel": dict(skin="dca285", hair="f1eee8", style="degarni", eye="55707a", jacket="5a4130", shirt="8d2f2c", neck="roule", fem=0, age=1., bg="b7b58a", smile=.8, moustache=1, rival=1),
    "maitre": dict(skin="e6b898", hair="c9a063", style="chignon", eye="466a52", jacket="16181f", shirt="fbfaf6", neck="noeud", tie="16181f", fem=1, age=.5, bg="8f2f2c", smile=.6, rival=1),
}


def mat(name, col, rough=.5, sss=0., spec=.4, coat=0.):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = lin(col)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Specular IOR Level"].default_value = spec
    if sss:
        b.inputs["Subsurface Weight"].default_value = sss
        b.inputs["Subsurface Radius"].default_value = (.12, .04, .02)
        b.inputs["Subsurface Scale"].default_value = 1.
    b.inputs["Coat Weight"].default_value = coat
    return m


def ell(c, r, rot=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=40, ring_count=24, location=c, scale=r)
    o = bpy.context.object
    if rot:
        o.rotation_euler = rot
    return o


def tube(pts, r, m, cyc=False):
    """Boudin lisse le long de points, rayon par point possible."""
    cu = bpy.data.curves.new("c", "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = 1.
    cu.bevel_resolution = 6
    cu.use_fill_caps = True
    s = cu.splines.new("NURBS")
    s.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        s.points[i].co = (*p, 1)
        s.points[i].radius = r[i] if isinstance(r, (list, tuple)) else r
    s.use_endpoint_u = not cyc
    s.use_cyclic_u = cyc
    s.order_u = 4
    s.resolution_u = 12
    o = bpy.data.objects.new("c", cu)
    bpy.context.collection.objects.link(o)
    cu.materials.append(m)
    return o


def merge(objs, m, voxel=.03, smooth=8, fac=.6):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    o = bpy.context.object
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    md = o.modifiers.new("v", "REMESH")
    md.mode = "VOXEL"
    md.voxel_size = voxel
    s = o.modifiers.new("s", "SMOOTH")
    s.iterations = smooth
    s.factor = fac
    bpy.ops.object.modifier_apply(modifier="v")
    bpy.ops.object.modifier_apply(modifier="s")
    o.data.materials.clear()
    o.data.materials.append(m)
    bpy.ops.object.shade_smooth()
    return o


def verts(o):
    a = np.empty(len(o.data.vertices) * 3)
    o.data.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def setv(o, a):
    o.data.vertices.foreach_set("co", a.ravel())
    o.data.update()


def build(p):
    f, age = p["fem"], p["age"]
    skin = mat("peau", p["skin"], .48, .18, .35)
    hair = mat("cheveux", p["hair"], .56, 0, .35)
    white = mat("oeil", "f4f1ec", .12, 0, .6, .6)
    iris = mat("iris", p["eye"], .1, 0, .6, 1.)
    dark = mat("pupille", "0b0a0c", .08, 0, .6, 1.)
    c = Vector(lin(p["skin"])[:3])
    lipm = bpy.data.materials.new("levres")
    lipm.use_nodes = True
    lb = lipm.node_tree.nodes["Principled BSDF"]
    lb.inputs["Base Color"].default_value = (c.x * (.74 if f else .72), c.y * (.42 if f else .55), c.z * (.45 if f else .56), 1)
    lb.inputs["Roughness"].default_value = .38
    # --- tête
    jw = .50 if f else .57
    parts = [ell((0, .08, .28), (.77, .88, .84)), ell((0, -.10, -.34), (jw + .06, .66, .56)), ell((0, -.36, -.66), (.30 if f else .37, .36, .26)),
             ell((0, -.05, 0), (.73, .78, .80)),
             ell((.36, -.50, -.20), (.27, .24, .25)), ell((-.36, -.50, -.20), (.27, .24, .25)),
             ell((0, -.58, .28), (.52, .24, .20 if f else .22)),
             ell((0, -.80, .06), (.085, .16, .26), (-.18, 0, 0)), ell((0, -.95, -.12), (.115 if f else .135, .13, .11)),
             ell((.085, -.86, -.15), (.07, .09, .065)), ell((-.085, -.86, -.15), (.07, .09, .065)),
             ell((0, -.66, -.44), (.27, .17, .17)), ell((0, .16, -1.2), (.33 if f else .43, .36, .8))]
    for s in (-1, 1):
        parts.append(ell((s * .79, .10, .0), (.07, .17, .24), (0, s * .18, s * .35)))
    head = merge(parts, skin, .026, 10, .55)
    a = verts(head)
    # Orbites creusées, sillon du sourire marqué par l'âge.
    for s in (-1, 1):
        d = np.linalg.norm((a - np.array([s * .30, -.74, .10])) / np.array([.23, .30, .17]), axis=1)
        a[:, 1] += .13 * np.exp(-d ** 2 * 1.3)
        t = np.clip((a[:, 2] + .50) / .32, 0, 1)
        xl = s * (.40 - .17 * t)
        g = np.exp(-((a[:, 0] - xl) / .035) ** 2) * (a[:, 1] < -.45) * np.clip(np.sin(t * math.pi), 0, 1)
        a[:, 1] += g * (.014 + .035 * age)
    if age > .5:                                    # rides du front
        for z0 in (.56, .66):
            a[:, 1] += .014 * age * np.exp(-((a[:, 2] - z0 - .02 * np.cos(a[:, 0] * 5)) / .018) ** 2) * (a[:, 1] < -.4) * (abs(a[:, 0]) < .4)
    setv(head, a)
    if p.get("stubble"):
        shade = mat("barbe", p["hair"], .6)
        mx = shade.node_tree
        bs = mx.nodes["Principled BSDF"]
        k = Vector(lin(p["skin"])[:3]) * .72 + Vector(lin(p["hair"])[:3]) * .28
        bs.inputs["Base Color"].default_value = (*k, 1)
        head.data.materials.append(shade)
        for poly in head.data.polygons:
            v = poly.center
            if v.z < -.26 - .10 * math.cos(v.x * 5) and v.z > -.90 and v.y < .1 and not (abs(v.x) < .23 and -.52 < v.z < -.36 and v.y < -.6):
                poly.material_index = 1
    # --- yeux
    for s in (-1, 1):
        e = Vector((s * .295, -.615, .095))
        R = .165
        ell(e, (R, R, R)).data.materials.append(white)
        look = Vector((s * -.05, -1, .02)).normalized()
        for rr, dd, m in ((.082, .952, iris), (.043, .992, dark)):
            o = ell(e + look * R * dd, (rr, .022, rr))
            o.rotation_euler = (0, 0, math.atan2(look.x, -look.y))
            o.data.materials.append(m)
        o = ell(e + look * R * 1.09 + Vector((.028, 0, .035)), (.014, .01, .014))
        o.data.materials.append(mat("reflet", "ffffff", .05))
        # Paupières : calottes de peau, un peu tombantes avec l'âge.
        for up in (1, -1):
            lid = ell(e, (R * 1.075, R * 1.09, R * 1.075))
            bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
            tilt = (.50 - .22 * age) if up > 0 else -.62
            me = lid.data
            kill = [v.index for v in me.vertices if (v.co.z / R < tilt + .20 * (abs(v.co.x) / R) * (-1 if up > 0 else 1) if up > 0 else v.co.z / R > tilt + .22 * abs(v.co.x) / R)]
            import bmesh
            bm = bmesh.new()
            bm.from_mesh(me)
            bm.verts.ensure_lookup_table()
            bmesh.ops.delete(bm, geom=[bm.verts[i] for i in kill], context="VERTS")
            bm.to_mesh(me)
            bm.free()
            sd = lid.modifiers.new("e", "SOLIDIFY")
            sd.thickness = .02
            lid.data.materials.append(skin)
            bpy.context.view_layer.objects.active = lid
            bpy.ops.object.shade_smooth()
        # Cils ou trait de paupière, sourcils.
        z = .5 - .22 * age
        arc = [(e.x + R * 1.09 * math.sin(t), e.y - R * 1.10 * math.cos(t) * math.cos(.5), e.z + R * (z + .03 - .17 * abs(math.sin(t)))) for t in np.linspace(-1.05, 1.05, 9)]
        tube(arc, [.004] + [.014 if f else .008] * 7 + [.004], dark)
        th = .026 if f else .042
        br = [(s * x, y, zz) for x, y, zz in ((.12, -.835, .335), (.22, -.835, .385), (.34, -.785, .405), (.46, -.67, .365), (.52, -.60, .32))]
        tube(br, [th * .8, th, th * .95, th * .6, th * .15], hair)
    # --- bouche
    sm = .055 * p["smile"]
    mw = .20 if f else .215
    ln = [(-mw, -.755, -.435 + sm), (-mw * .5, -.825, -.448 + sm * .2), (0, -.845, -.452), (mw * .5, -.825, -.448 + sm * .2), (mw, -.755, -.435 + sm)]
    tube(ln, [.006, .011, .012, .011, .006], mat("bouche", "4a1c1a", .5))
    k = 1. if f else .72
    tube([(x, y + .004, z + .024 * k) for x, y, z in ln], [.004, .026 * k, .024 * k, .026 * k, .004], lipm)
    tube([(x * .92, y + .010, z - .036 * k) for x, y, z in ln], [.004, .032 * k, .038 * k, .032 * k, .004], lipm)
    if p.get("moustache"):
        for s in (-1, 1):
            tube([(s * .01, -.90, -.300), (s * .10, -.90, -.330), (s * .20, -.84, -.375), (s * .30, -.74, -.385), (s * .36, -.68, -.345)], [.045, .066, .056, .032, .006], hair)
    # --- le buste sera remonté : cou plus court
    st = p["style"]
    clumps = []

    def cap(front, low, grow=1.):
        """Calotte de cheveux : le crâne grossi, coupé au front (`front`) et aux tempes."""
        o = ell((0, .11, .30), (.835 * grow, .915 * grow, .885 * grow))
        bpy.ops.object.transform_apply(location=True, rotation=False, scale=True)
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(o.data)
        dead = [v for v in bm.verts if v.co.z < front(v.co.x) and v.co.y < -.02 or v.co.z < low]
        bmesh.ops.delete(bm, geom=dead, context="VERTS")
        bm.to_mesh(o.data)
        bm.free()
        sd = o.modifiers.new("e", "SOLIDIFY")
        sd.thickness = .09
        sd.offset = -1
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier="e")
        return o

    def lock(pts, r):
        clumps.append(tube(pts, r, hair))
    if st == "court":
        clumps.append(cap(lambda x: .62 - .55 * max(0, abs(x) - .55), -.12))
        for i, x in enumerate(np.linspace(-.60, .60, 9)):
            lock([(x * .95, -.62 + .25 * abs(x), .70), (x * 1.0 + .05, -.68 + .2 * abs(x), .98 - .12 * abs(x)), (x * .95 + .10, -.30, 1.24 - .16 * abs(x)), (x * .8 + .06, .30, 1.20)], [.06, .13, .14, .09])
    elif st == "cote":
        clumps.append(cap(lambda x: .64 - .6 * max(0, abs(x) - .52), -.14))
        for i, t in enumerate(np.linspace(0, 1, 9)):
            y = -.62 + 1.1 * t
            lock([(.46, y, .92 - .1 * t), (.18, y - .06, 1.17), (-.24, y - .05, 1.15), (-.60, y + .02, .88), (-.76, y + .16, .52)], [.05, .09, .10, .09, .05])
    elif st == "degarni":
        o = cap(lambda x: .30 - .3 * max(0, abs(x) - .60), -.22, .985)
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(o.data)
        dead = [v for v in bm.verts if v.co.z > .60 + .10 * v.co.y or (v.co.y < -.18)]
        bmesh.ops.delete(bm, geom=dead, context="VERTS")
        bm.to_mesh(o.data)
        bm.free()
        clumps.append(o)
        for s in (-1, 1):
            for z in np.linspace(-.05, .5, 5):
                lock([(s * .77, -.16, z + .05), (s * .85, .12, z), (s * .74, .52, z - .02)], [.05, .075, .06])
    elif st == "carre":
        clumps.append(cap(lambda x: .66 - .25 * abs(x), -.10, 1.03))
        for s in (-1, 1):
            for i, y in enumerate(np.linspace(-.34, .62, 6)):
                lock([(s * .12, y * .5 - .12, 1.17), (s * .60, y * .8 - .14, .93), (s * .88, y, .35), (s * .90, y - .03, -.25), (s * .74, y - .07, -.66)], [.10, .15, .15, .16, .09])
        for x in np.linspace(-.40, .16, 5):
            lock([(.22, -.46, 1.06), (x + .10, -.76, .92), (x - .10, -.84, .70), (x - .26, -.72, .52)], [.07, .10, .08, .02])
        clumps.append(ell((0, .62, -.1), (.74, .34, .62)))
    elif st == "queue":
        clumps.append(cap(lambda x: .60 - .55 * max(0, abs(x) - .50), -.12, 1.0))
        for x in np.linspace(-.62, .62, 9):
            lock([(x * .9, -.66 + .42 * x * x, .72 - .25 * x * x), (x * 1.05, -.36, 1.02 - .3 * x * x), (x * .9, .30, 1.12 - .3 * x * x), (x * .25, .92, .72)], [.05, .11, .12, .08])
        lock([(0, .92, .74), (.10, 1.25, .86), (.42, 1.42, .55), (.78, 1.28, .0), (.92, 1.0, -.62), (.86, .7, -1.1)], [.12, .22, .26, .25, .19, .03])
        lock([(-.52, -.58, .62), (-.70, -.52, .30), (-.76, -.42, -.10), (-.70, -.46, -.42)], [.05, .05, .04, .01])
    elif st == "chignon":
        clumps.append(cap(lambda x: .60 - .5 * max(0, abs(x) - .50), -.10, 1.02))
        for x in np.linspace(-.60, .60, 9):
            lock([(x * .92, -.64 + .4 * x * x, .74 - .25 * x * x), (x, -.34, 1.06 - .3 * x * x), (x * .7, .22, 1.20 - .2 * x * x), (x * .2, .42, 1.22)], [.05, .11, .12, .10])
        for i in range(9):
            t = i / 9 * math.tau
            clumps.append(ell((.27 * math.cos(t), .34 + .27 * math.sin(t), 1.38 + .05 * math.sin(3 * t)), (.24, .24, .21)))
        clumps.append(ell((0, .34, 1.52), (.27, .27, .20)))
    h = merge(clumps, hair, .024, 5, .5)
    # Mèches : fines ondulations dans le sens de la coiffure.
    a = verts(h)
    n = np.empty(len(h.data.vertices) * 3)
    h.data.vertex_normals.foreach_get("vector", n)
    n = n.reshape(-1, 3)
    if st in ("queue", "chignon", "court", "degarni"):
        ph = np.arctan2(a[:, 0], a[:, 2] + .4) * 34
    elif st == "cote":
        ph = a[:, 1] * 38
    else:
        ph = np.arctan2(a[:, 1], a[:, 0]) * 30 + a[:, 2] * 2
    setv(h, a + n * (.011 * np.sin(ph) + .006 * np.sin(ph * 2.3 + 1.))[:, None])
    # --- lunettes, boucles d'oreilles
    if p.get("glasses"):
        gm = mat("monture", p["glasses"], .25, 0, .6)
        round_ = p["fem"]
        for s in (-1, 1):
            ring = []
            for t in np.linspace(0, math.tau, 20, endpoint=False):
                cx, cz = math.cos(t), math.sin(t)
                sq = 1. if round_ else 1 / max(abs(cx) ** 4 + abs(cz) ** 4, 1e-6) ** .25
                x = s * .305 + .235 * cx * sq
                ring.append((x, -.865 + .30 * abs(x) ** 2.2, .085 + (.205 if round_ else .165) * cz * sq))
            tube(ring, .019, gm, True)
            tube([(s * .54, -.76, .13), (s * .72, -.45, .12), (s * .82, .05, .10)], .018, gm)
        tube([(-.08, -.885, .12), (0, -.90, .145), (.08, -.885, .12)], .016, gm)
    if f:
        gold = mat("or", "e0b45a", .2, 0, .8)
        gold.node_tree.nodes["Principled BSDF"].inputs["Metallic"].default_value = 1.
        if st != "carre":
            for s in (-1, 1):
                ell((s * .815, .02, -.27), (.045, .045, .045)).data.materials.append(gold)
    # --- buste : veste, chemise dans l'échancrure
    before = set(bpy.data.objects)
    w = 1.42 if f else 1.68
    body = merge([ell((0, .22, -2.55), (w * .80, .74, 1.10)), ell((w * .66, .24, -2.16), (.50, .50, .46)), ell((-w * .66, .24, -2.16), (.50, .50, .46)),
                  ell((0, .26, -1.70), (.72 if f else .84, .46, .40)), ell((0, .2, -3.4), (w * .78, .74, 1.2)), ell((w * .84, .22, -3.0), (.42, .48, 1.1)), ell((-w * .84, .22, -3.0), (.42, .48, 1.1))],
                 mat("veste", p["jacket"], .82, 0, .2), .022, 14, .6)
    shirt = mat("chemise", p["shirt"], .75, 0, .2)
    body.data.materials.append(shirt)
    a = verts(body)
    v_w = np.clip((a[:, 2] + 3.05) / 1.35, 0, 1) * .56
    front = a[:, 1] < .25
    inside = front & (abs(a[:, 0]) < v_w)
    if p["neck"] == "roule":
        inside[:] = False
    edge = np.exp(-((abs(a[:, 0]) - v_w - .15) / .10) ** 4) * front * (a[:, 2] > -3.05) * (0 if p["neck"] == "roule" else 1)
    a[:, 1] -= .055 * edge                          # revers
    a[inside, 1] += .05
    setv(body, a)
    sm2 = body.modifiers.new("l", "SMOOTH")
    sm2.iterations, sm2.factor = 5, .5
    for poly in body.data.polygons:
        if all(inside[i] for i in poly.vertices):
            poly.material_index = 1
    if p["neck"] in ("cravate", "noeud", "ouvert"):
        for s in (-1, 1):                           # col de chemise
            op = .30 if p["neck"] == "ouvert" else .10
            tube([(s * .40, .52, -1.26), (s * .47, .12, -1.30), (s * .36, -.24, -1.44), (s * (op + .10), -.42, -1.66), (s * (op + .13), -.47, -1.82)], [.07, .10, .11, .095, .02], shirt)
        if p["neck"] == "ouvert":                   # peau dans l'encolure
            o = ell((0, .10, -1.62), (.36, .40, .42))
            o.data.materials.append(skin)
    if p["neck"] == "cravate":
        tm = mat("cravate", p["tie"], .5, 0, .4)
        ell((0, -.46, -1.66), (.115, .09, .12)).data.materials.append(tm)
        tube([(0, -.47, -1.72), (0, -.60, -2.1), (0, -.68, -2.7), (0, -.70, -3.2)], [.075, .12, .16, .17], tm)
    if p["neck"] == "noeud":
        tm = mat("noeud", p["tie"], .35, 0, .5)
        ell((0, -.50, -1.62), (.075, .07, .08)).data.materials.append(tm)
        for s in (-1, 1):
            tube([(s * .03, -.50, -1.62), (s * .16, -.50, -1.62), (s * .29, -.46, -1.62)], [.05, .10, .135], tm)
        gb = mat("bouton", "d9b45f", .25, 0, .8)
        for z in (-2.0, -2.35):
            ell((0, -.62 - (abs(z) - 2) * .12, z), (.028, .02, .028)).data.materials.append(gb)
    if p["neck"] == "roule":
        rm = mat("maille", p["shirt"], .9, 0, .1)
        for z, r in ((-1.18, .44), (-1.30, .49), (-1.42, .55)):
            tube([(r * math.cos(t), .16 + r * .92 * math.sin(t), z - .10 * (math.sin(t) < 0)) for t in np.linspace(0, math.tau, 14, endpoint=False)], .10, rm, True)
    if p["neck"] == "foulard":
        fm = mat("foulard", "d9a441", .45, 0, .5)
        for z, r in ((-1.22, .43), (-1.38, .50)):
            tube([(r * math.cos(t), .12 + r * .95 * math.sin(t), z - .13 * (math.sin(t) < 0)) for t in np.linspace(0, math.tau, 14, endpoint=False)], .10, fm, True)
        ell((.16, -.44, -1.55), (.13, .11, .12)).data.materials.append(fm)
        for dx in (.06, .34):
            tube([(.16, -.46, -1.58), (dx + .06, -.55, -1.86), (dx, -.60, -2.18)], [.07, .13, .10], fm)
    # Barrette nominative dorée du personnel de maison.
    if not p.get("rival"):
        g2 = mat("badge", "e3bf72", .25, 0, .8)
        g2.node_tree.nodes["Principled BSDF"].inputs["Metallic"].default_value = .9
        bpy.ops.mesh.primitive_cube_add(location=(.68 if f else .80, -.46, -2.25), scale=(.17, .02, .045), rotation=(0, 0, .25))
        bpy.context.object.data.materials.append(g2)

    for o in set(bpy.data.objects) - before:
        o.location.z += .20

def scene(p, out, size, samples):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    build(p)
    # Tête légèrement tournée, comme pour une photo d'identité soignée.
    piv = bpy.data.objects.new("p", None)
    sc.collection.objects.link(piv)
    for o in list(sc.objects):
        if o != piv and o.parent is None:
            o.parent = piv
    piv.rotation_euler = (0, 0, math.radians(-14 if p["fem"] else 13))
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = lin(p["bg"])
    w.node_tree.nodes["Background"].inputs[1].default_value = .55
    bpy.ops.mesh.primitive_plane_add(size=30, location=(0, 5, 0), rotation=(math.pi / 2, 0, 0))
    bpy.context.object.data.materials.append(mat("fond", p["bg"], 1., 0, 0))
    for loc, e, sz, col in (((-3.6, -4.6, 3.4), 330, 2.4, (1, .93, .84)), ((4.2, -3.2, .6), 90, 3.5, (.80, .88, 1)), ((2.6, 3.6, 3.4), 260, 1.6, (1, .95, .88))):
        l = bpy.data.lights.new("l", "AREA")
        l.energy, l.size, l.color = e, sz, col
        o = bpy.data.objects.new("l", l)
        o.location = loc
        o.rotation_euler = (Vector((0, 0, -.2)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(o)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    cam.data.lens = 94
    sc.view_settings.exposure = .45
    cam.data.sensor_width = 36
    cam.location = (0, -9.4, .12)
    cam.rotation_euler = (Vector((0, 0, -.10)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.render.engine = "CYCLES"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.render.resolution_x = sc.render.resolution_y = size
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"
    sc.render.filepath = out
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    who, folder = sys.argv[1], sys.argv[2]
    size = int(sys.argv[3]) if len(sys.argv) > 3 else 384
    sam = int(sys.argv[4]) if len(sys.argv) > 4 else 96
    for n in PEOPLE if who == "tous" else who.split(","):
        scene(PEOPLE[n], os.path.abspath(os.path.join(folder, n + ".png")), size, sam)
