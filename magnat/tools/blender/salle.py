"""ANCIEN style, remplacé par tools/portraits (illustrations). Gardé pour mémoire.
Salle des ventes : boiseries, estrade, commissaire-priseur, public de dos. Création propre, Cycles.
<python avec bpy> tools/blender/salle.py <sortie.png> [largeur] [échantillons] [marteau 0|1]"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import portraits as P

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def box(c, s, m, bev=.01):
    bpy.ops.mesh.primitive_cube_add(size=1, location=c)
    o = bpy.context.object
    o.scale = s
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    o.data.materials.append(m)
    if bev:
        b = o.modifiers.new("b", "BEVEL")
        b.width, b.segments = bev, 3
    return o


def wood(name, col, dark, sc=6.):
    m = P.mat(name, col, .38, 0, .45, .25)
    t = m.node_tree
    n, l = t.nodes, t.links
    tc, mp, w, r = n.new("ShaderNodeTexCoord"), n.new("ShaderNodeMapping"), n.new("ShaderNodeTexNoise"), n.new("ShaderNodeValToRGB")
    mp.inputs["Scale"].default_value = (sc, sc, .5)
    w.inputs["Scale"].default_value = 5
    w.inputs["Detail"].default_value = 8
    r.color_ramp.elements[0].color, r.color_ramp.elements[1].color = P.lin(dark), P.lin(col)
    r.color_ramp.elements[0].position, r.color_ramp.elements[1].position = .35, .68
    l.new(tc.outputs["Object"], mp.inputs[0])
    l.new(mp.outputs[0], w.inputs["Vector"])
    l.new(w.outputs[0], r.inputs[0])
    l.new(r.outputs[0], n["Principled BSDF"].inputs["Base Color"])
    return m


def picture(path, c, w, h, power, u0=0., u1=1., v0=0., v1=1.):
    bpy.ops.mesh.primitive_plane_add(size=1, location=c, rotation=(math.pi / 2, 0, 0))
    o = bpy.context.object
    o.scale = (w, h, 1)
    uv = o.data.uv_layers[0].data
    for d in uv:
        d.uv = (u0 + (u1 - u0) * d.uv[0], v0 + (v1 - v0) * d.uv[1])
    m = bpy.data.materials.new("vue")
    m.use_nodes = True
    n = m.node_tree.nodes
    n.clear()
    im, em, ou = n.new("ShaderNodeTexImage"), n.new("ShaderNodeEmission"), n.new("ShaderNodeOutputMaterial")
    im.image = bpy.data.images.load(path)
    em.inputs[1].default_value = power
    m.node_tree.links.new(im.outputs[0], em.inputs[0])
    m.node_tree.links.new(em.outputs[0], ou.inputs[0])
    o.data.materials.append(m)
    return o


def main(out, width, samples, strike):
    tmp = os.path.join(ROOT, "assets/hero/paysage_fond.webp")   # lu par Blender (WebP pris en charge)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    # --- commissaire-priseur (buste des portraits, ramené à l'échelle humaine)
    P.build(P.PEOPLE["maitre"])
    piv = bpy.data.objects.new("p", None)
    sc.collection.objects.link(piv)
    for o in list(sc.objects):
        if o != piv and o.parent is None:
            o.parent = piv
    k = .150
    piv.scale = (k, k, k)
    piv.location = (0, .15, 1.80)
    piv.rotation_euler = (0, 0, math.radians(8))
    oak, dark = wood("chene", "8a5630", "4a2b17"), wood("noyer", "5a3320", "2c170d")
    gold = P.mat("laiton", "d9a94e", .22, 0, .8)
    gold.node_tree.nodes["Principled BSDF"].inputs["Metallic"].default_value = 1.
    wall = P.mat("mur", "24473f", .8, 0, .2)
    red = P.mat("velours", "6b161c", .85, 0, .15)
    cream = P.mat("creme", "efe6d4", .7)
    black = P.mat("veste2", "16181f", .8, 0, .2)
    skin = P.mat("main", "e0ab88", .5, .15, .3)
    # --- bras et marteau
    hy, hz = (-.52, 1.44) if strike else (-.42, 1.93)
    P.tube([(-.26, .16, 1.42), (-.40, -.02, 1.24 if strike else 1.36), (-.38, -.24, 1.36 if strike else 1.60), (-.33, hy + .10, hz - .06)], [.085, .078, .062, .050], black)
    P.tube([(-.33, hy + .11, hz - .07), (-.325, hy + .06, hz - .03)], [.053, .050], cream)
    P.ell((-.32, hy + .02, hz), (.045, .06, .045)).data.materials.append(skin)
    P.tube([(-.32, hy + .06, hz + .01), (-.31, hy - .12, hz + .05)], .011, oak)
    o = P.ell((0, 0, 0), (.05, .05, .05))
    bpy.data.objects.remove(o)
    bpy.ops.mesh.primitive_cylinder_add(radius=.046, depth=.15, location=(-.31, hy - .13, hz + .055), rotation=(0, 0, 0), vertices=40)
    bpy.context.object.data.materials.append(dark)
    for z in (-.05, .05):
        bpy.ops.mesh.primitive_torus_add(major_radius=.046, minor_radius=.006, location=(-.31, hy - .13, hz + .055 + z))
        bpy.context.object.data.materials.append(gold)
    P.tube([(.25, .16, 1.42), (.42, -.02, 1.26), (.36, -.26, 1.27)], [.085, .078, .058], black)
    P.ell((.33, -.33, 1.275), (.05, .075, .035)).data.materials.append(skin)
    # --- pupitre et estrade
    box((0, -.30, .86), (1.50, .50, .72), oak, .02)
    box((0, -.32, 1.235), (1.70, .66, .06), dark, .02)
    for x in (-.5, 0, .5):
        box((x, -.56, .86), (.40, .03, .50), dark, .02)
        box((x, -.575, .86), (.31, .03, .41), oak, .02)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=.10, location=(0, -.60, .88), scale=(1, .22, 1))
    bpy.context.object.data.materials.append(gold)
    box((-.31, -.55, 1.275), (.15, .15, .03), dark, .012)
    box((0, .3, .25), (3.4, 2.2, .5), dark, .02)
    box((0, -.82, .49), (3.44, .05, .05), gold, .01)
    # lampe de pupitre
    P.tube([(.68, -.38, 1.26), (.68, -.38, 1.50), (.60, -.42, 1.56)], .012, gold)
    P.tube([(.46, -.44, 1.56), (.72, -.44, 1.56)], .042, P.mat("abat", "1f6b52", .2, 0, .7))
    # --- fond : boiseries, tableau, fenêtres, rideaux
    box((0, 2.0, 2.4), (9, .1, 5), wall, 0)
    box((0, 1.92, .75), (9, .08, 1.5), oak, 0)
    for i in range(-5, 6):
        box((i * .80, 1.86, .85), (.60, .05, .95), dark, .02)
        box((i * .80, 1.83, .85), (.46, .04, .80), oak, .02)
    box((0, 1.86, 1.55), (9, .14, .08), dark, .02)
    box((0, 1.84, 4.15), (9, .20, .16), dark, .03)
    picture(tmp, (0, 1.80, 2.72), 1.55, 1.05, .55, .30, .72, .30, .80)
    for a, b in (((0, 1.80, 3.29), (1.75, .10, .10)), ((0, 1.80, 2.15), (1.75, .10, .10)), ((-.83, 1.80, 2.72), (.10, .10, 1.05)), ((.83, 1.80, 2.72), (.10, .10, 1.05))):
        box(a, b, gold, .025)
    for s in (-1, 1):
        x = s * 2.02
        picture(tmp, (x, 1.90, 2.75), .98, 2.1, 2.4, .02 if s < 0 else .70, .30 if s < 0 else .98, .25, .95)
        for dx in (-.50, 0, .50):
            box((x + dx, 1.86, 2.75), (.05, .08, 2.15), cream, .008)
        for dz in (-1.05, -.35, .35, 1.05):
            box((x, 1.86, 2.75 + dz), (1.05, .08, .05), cream, .008)
        for t in (-1, 1):
            for i in range(5):
                xx = x + t * (.56 + i * .065)
                P.tube([(xx, 1.72 + .03 * (i % 2), 4.05), (xx, 1.72 + .03 * (i % 2), 2.6), (xx + t * .03 * i, 1.74, 1.55)], .05, red)
        box((x, 1.70, 4.06), (1.9, .16, .28), red, .05)
        # appliques
        for dx in (s * .92,):
            P.tube([(x - dx * 1.02, 1.84, 2.35), (x - dx * 1.02, 1.66, 2.35), (x - dx * 1.02, 1.66, 2.45)], .015, gold)
            e = bpy.data.materials.new("amp")
            e.use_nodes = True
            b = e.node_tree.nodes["Principled BSDF"]
            b.inputs["Emission Color"].default_value = (1, .66, .32, 1)
            b.inputs["Emission Strength"].default_value = 14
            P.ell((x - dx * 1.02, 1.66, 2.52), (.05, .05, .075)).data.materials.append(e)
    # --- public de dos : dossiers rouges, épaules, têtes
    hairs = ["3a2418", "b9b4ac", "18110f", "8a4a26"]
    coats = ["26304a", "5a4130", "3f6d86", "6a3344"]
    y = -1.95
    for i, x in enumerate((-1.02, -.46, .50, 1.04)):
        zz = (.94, .86, .90, .95)[i]
        hm = P.mat("h%d" % i, hairs[i], .55, 0, .4)
        box((x, y - .24, zz - .44), (.50, .07, .56), red, .05)
        for dx in (-.26, .26):
            box((x + dx, y - .24, zz - .42), (.04, .08, .64), dark, .015)
        P.merge([P.ell((x, y, zz - .24), (.24, .14, .24)), P.ell((x - .16, y, zz - .14), (.11, .11, .09)), P.ell((x + .16, y, zz - .14), (.11, .11, .09)), P.ell((x, y - .01, zz - .06), (.10, .09, .05))],
                P.mat("m%d" % i, coats[i], .85), .012, 6)
        P.ell((x, y, zz + .02), (.055, .055, .10)).data.materials.append(skin)
        P.ell((x, y + .02, zz + .14), (.086, .10, .115)).data.materials.append(skin)
        for t in (-1, 1):
            P.ell((x + t * .088, y + .01, zz + .125), (.012, .022, .030)).data.materials.append(skin)
        if i == 3:                                   # carré
            P.merge([P.ell((x, y - .005, zz + .175), (.105, .112, .10)), P.ell((x, y - .05, zz + .09), (.118, .07, .115)), P.ell((x - .08, y - .01, zz + .08), (.045, .08, .10)), P.ell((x + .08, y - .01, zz + .08), (.045, .08, .10))], hm, .008, 5)
        else:
            cl = [P.ell((x, y - .005, zz + .185), (.096, .108, .088)), P.ell((x, y - .045, zz + .125), (.084, .062, .085))]
            if i == 1:
                cl.append(P.ell((x, y - .06, zz + .275), (.05, .05, .045)))
            P.merge(cl, hm, .008, 5)
    # panneau d'enchère levé
    P.tube([(.68, -1.93, .82), (.80, -1.90, .92), (.77, -1.88, 1.14)], [.055, .046, .034], P.mat("mb", coats[2], .85))
    P.ell((.77, -1.88, 1.17), (.034, .034, .042)).data.materials.append(skin)
    P.tube([(.77, -1.88, 1.16), (.77, -1.88, 1.32)], .010, oak)
    bpy.ops.mesh.primitive_cylinder_add(radius=.10, depth=.014, location=(.77, -1.88, 1.40), rotation=(math.pi / 2, 0, 0), vertices=48)
    bpy.context.object.data.materials.append(cream)
    # --- lumière
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.55, .42, .32, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = .16
    for loc, tgt, e, sz, col in (((-1.8, -2.6, 4.0), (0, 0, 1.5), 210, 1.0, (1, .84, .64)), ((2.6, -1.4, 3.6), (0, 0, 1.4), 60, 1.6, (1, .90, .78)),
                                 ((0, 1.2, 4.0), (0, .2, 1.6), 95, .8, (1, .80, .55)), ((0, -4.6, 3.6), (0, -2.4, .9), 60, 2.4, (1, .82, .62)), ((0, .6, 3.6), (0, 2., 2.6), 45, .6, (1, .85, .6))):
        l = bpy.data.lights.new("l", "AREA")
        l.energy, l.size, l.color = e, sz, col
        o = bpy.data.objects.new("l", l)
        o.location = loc
        o.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(o)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    cam.data.lens = 50
    cam.location = (0, -5.0, 1.72)
    cam.rotation_euler = (Vector((0, 0, 1.72)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.dof.use_dof = True
    cam.data.dof.focus_distance = 4.95
    cam.data.dof.aperture_fstop = 1.8
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.render.engine = "CYCLES"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = width, int(width * .80)
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"
    sc.view_settings.exposure = .3
    sc.render.filepath = os.path.abspath(out)
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main(sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else 1200, int(sys.argv[3]) if len(sys.argv) > 3 else 96, len(sys.argv) > 4 and sys.argv[4] == "1")
