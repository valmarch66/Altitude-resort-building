"""Maquette de la région : relief, vallées, lac et six villages faits avec les modèles du jeu, calculés par Cycles.
<python avec bpy> tools/blender/region.py <sortie.png> [échelle] [échantillons]
Écrit aussi <sortie>.json : place de chaque village et tracé des liaisons en coordonnées de l'image (0 à 1)."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
MODE, PART, OUT = "region", "carte", sys.argv[1]
SCALE = float(sys.argv[2]) if len(sys.argv) > 2 else .4
SAMPLES = int(sys.argv[3]) if len(sys.argv) > 3 else 32
# Outils communs avec le tableau de l'accueil (matières, modèles, bruits) : la partie avant sa scène.
exec(compile(open(os.path.join(HERE, "accueil.py"), encoding="utf8").read().replace(
    "(.018, .045, .035, 1), (.78, .82, .90, 1)", "(.10, .215, .115, 1), (.86, .90, .97, 1)").replace("1: .74, 2: .90}", "1: .50, 2: .72}").replace(
    "    me.normals_split", "    me.validate()   # certains modèles ont des faces en double, que Blender ne supporte pas\n    me.normals_split").split("# ------------------------------------------------------------------------------------------------ scène")[0], "accueil", "exec"))


_material = material


def material(slot, layer, hexa):
    """En plein soleil, les cartes de feuillage prises à revers seraient noires : leur normale regarde vers le haut et vers nous."""
    new = (slot, layer, hexa) not in MATS
    mat = _material(slot, layer, hexa)
    if new and slot == "foliage":
        t = mat.node_tree
        geo = N(t, "ShaderNodeNewGeometry")
        sg = N(t, "ShaderNodeMath", operation="MULTIPLY_ADD", ins={0: geo.outputs["Backfacing"], 1: -2., 2: 1.}).outputs[0]
        v = N(t, "ShaderNodeVectorMath", operation="SCALE", ins={0: geo.outputs["True Normal"], "Scale": sg}).outputs[0]
        v = N(t, "ShaderNodeVectorMath", operation="ADD", ins={0: v, 1: (-.45, -.35, .75)}).outputs[0]
        v = N(t, "ShaderNodeVectorMath", operation="NORMALIZE", ins={0: v}).outputs[0]
        t.links.new(v, next(n for n in t.nodes if n.type == "BSDF_PRINCIPLED").inputs["Normal"])
    return mat

rng = np.random.default_rng(11)
#        nom          x     z     y
V = {0: (-22, -110, 118), 1: (222, -196, 112), 2: (-168, 104, 14), 3: (172, 122, 6), 4: (-246, -186, 104), 5: (56, -400, 236)}
ROUTES = {"0-1": [(60, -92), (140, -140)], "0-2": [(-50, -20), (-110, 40)], "0-3": [(36, -30), (110, 70)], "2-3": [(-60, 150), (70, 160)], "1-3": [(246, -80), (226, 40)],
          "0-4": [], "2-4": [], "0-5": [], "1-5": []}
LAKE = (-226, 166, 104, 50, 6.)


def curve(a, mid, b, n=60):
    p = [np.array(q, float) for q in [a, *mid, b]]
    p = [2 * p[0] - p[1], *p, 2 * p[-1] - p[-2]]
    out = []
    for i in range(1, len(p) - 2):
        for t in np.linspace(0, 1, n // (len(p) - 3), endpoint=i == len(p) - 3):
            out.append(.5 * (2 * p[i] + (p[i + 1] - p[i - 1]) * t + (2 * p[i - 1] - 5 * p[i] + 4 * p[i + 1] - p[i + 2]) * t * t + (3 * p[i] - p[i - 1] - 3 * p[i + 1] + p[i + 2]) * t ** 3))
    return np.array(out)


PATHS, NET = {}, []
for k, mid in {**ROUTES, "0-4": [(-100, -90), (-180, -140)], "0-5": [(10, -210), (-20, -310)]}.items():
    a, b = (int(q) for q in k.split("-"))
    if not mid:
        continue
    c = curve(V[a][:2], mid, V[b][:2])
    t = np.linspace(0, 1, len(c))
    y = V[a][2] + (V[b][2] - V[a][2]) * sm(.05, .95, t)
    PATHS[k] = np.column_stack([c, y])
    NET.append(PATHS[k])
river = curve((-560, 150), [(-226, 166), (-60, 190), (70, 200), (190, 184), (330, 240)], (620, 330), 120)
NET.append(np.column_stack([river, np.full(len(river), 4.)]))
NETP = np.concatenate(NET)[::2]


def near(x, z, pts):
    s = x.shape
    q = np.stack([x.ravel(), z.ravel()], 1)
    d = np.empty(len(q))
    for i in range(0, len(q), 40000):
        d[i:i + 40000] = np.sqrt(((q[i:i + 40000, None] - pts[None, :, :2]) ** 2).sum(2)).min(1)
    return d.reshape(s)


def height(x, z):
    x, z = np.broadcast_arrays(np.asarray(x, float), np.asarray(z, float))
    sh = x.shape
    q = np.stack([x.ravel(), z.ravel()], 1)
    base, dist = np.empty(len(q)), np.empty(len(q))
    for i in range(0, len(q), 20000):
        d2 = ((q[i:i + 20000, None] - NETP[None, :, :2]) ** 2).sum(2)
        w = 1 / (d2 + 60) ** 2.0
        base[i:i + 20000] = (w * NETP[None, :, 2]).sum(1) / w.sum(1)
        dist[i:i + 20000] = np.sqrt(d2.min(1))
    base, dist = base.reshape(sh), dist.reshape(sh)
    m = massif(x / 430 + 5.2, z / 430 + 2.1, 3, 9)
    north = sm(-160, -760, z)
    side = sm(300, 620, np.abs(x)) * sm(330, 0, z)
    amp = 95 + 330 * north + 150 * side
    rise = sm(34, 200, dist)
    south = sm(170, 330, z)
    h = base + rise * (amp * (.18 + .95 * m) * (1 - .72 * south) + 60 * north) + (fbm(x / 26, z / 26, 9) - .5) * 9 * sm(12, 60, dist)
    h = h - 60 * south * sm(20, 120, dist)
    # Le lac et sa rive.
    lx, lz, rx, rz, ly = LAKE
    d = np.hypot((x - lx) / rx, (z - lz) / rz)
    d = d * (1 + .22 * (fbm(x / 34, z / 34, 77, 3) - .45))
    return np.where(d < 1.5, (ly - 5 * sm(1.05, .8, d)) * (1 - sm(1., 1.5, d)) + h * sm(1., 1.5, d), h)


bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
FG = bpy.data.collections.new("carte")
sc.collection.children.link(FG)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
W, HH = 1080, 2160
cam.data.sensor_fit = "VERTICAL"
cam.data.angle = math.radians(64)
cam.data.clip_end = 9000
eye, aim = Vector(B(0, 690, 905)), Vector(B(0, 40, -75))
cam.matrix_world = Matrix.Translation(eye) @ (aim - eye).to_track_quat("-Z", "Y").to_matrix().to_4x4()

sc.world = bpy.data.worlds.new("w")
sc.world.use_nodes = True
wt = sc.world.node_tree
wt.nodes.clear()
gz = N(wt, "ShaderNodeSeparateXYZ", ins={0: N(wt, "ShaderNodeTexCoord").outputs["Generated"]}).outputs[2]
ramp = N(wt, "ShaderNodeValToRGB", ins={0: gz})
cr = ramp.color_ramp
cr.elements[0].position, cr.elements[0].color = 0., (.98, .74, .50, 1)
cr.elements[1].position, cr.elements[1].color = .55, (.10, .26, .62, 1)
cr.elements.new(.07).color = (.62, .68, .84, 1)
bg = N(wt, "ShaderNodeBackground", ins={0: ramp.outputs[0], 1: 1.0})
wt.links.new(bg.outputs[0], N(wt, "ShaderNodeOutputWorld").inputs[0])
s_ = bpy.data.lights.new("soleil", "SUN")
s_.energy, s_.color, s_.angle = 4.2, (1., .80, .58), .02
so = bpy.data.objects.new("soleil", s_)
so.rotation_euler = (Vector((0, 0, 0)) - Vector(B(-1.0, .72, .55))).to_track_quat("-Z", "Y").to_euler()
sc.collection.objects.link(so)

mt = bpy.data.materials.new("relief")
t = nodes(mt)
p = N(t, "ShaderNodeBsdfPrincipled", ins={"Roughness": .85})
geo = N(t, "ShaderNodeNewGeometry")
pos = geo.outputs["Position"]
nz = N(t, "ShaderNodeSeparateXYZ", ins={0: geo.outputs["Normal"]}).outputs[2]
n1 = N(t, "ShaderNodeTexNoise", ins={0: pos, "Scale": .06, "Detail": 9., "Roughness": .62}).outputs[0]
st = N(t, "ShaderNodeTexNoise", ins={0: N(t, "ShaderNodeMapping", ins={0: pos, "Scale": (.04, .04, .3)}).outputs[0], "Scale": 1., "Detail": 8., "Distortion": .6}).outputs[0]
s = N(t, "ShaderNodeMath", operation="MULTIPLY_ADD", ins={0: N(t, "ShaderNodeMath", operation="SUBTRACT", ins={0: n1, 1: .5}).outputs[0], 1: .7, 2: nz}).outputs[0]
s = N(t, "ShaderNodeMapRange", interpolation_type="SMOOTHSTEP", ins={0: s, 1: .50, 2: .66}).outputs[0]
rock = N(t, "ShaderNodeValToRGB", ins={0: st})
rock.color_ramp.elements[0].color, rock.color_ramp.elements[0].position = (.06, .055, .06, 1), .34
rock.color_ramp.elements[1].color, rock.color_ramp.elements[1].position = (.32, .27, .24, 1), .70
m = N(t, "ShaderNodeMix", data_type="RGBA")
t.links.new(s, m.inputs[0])
t.links.new(rock.outputs[0], m.inputs[6])
m.inputs[7].default_value = (.86, .89, .95, 1)
rd = N(t, "ShaderNodeMix", data_type="RGBA")
t.links.new(N(t, "ShaderNodeAttribute", attribute_name="route").outputs["Fac"], rd.inputs[0])
t.links.new(m.outputs[2], rd.inputs[6])
rd.inputs[7].default_value = (.15, .15, .18, 1)
t.links.new(rd.outputs[2], p.inputs["Base Color"])
t.links.new(N(t, "ShaderNodeBump", ins={"Strength": .3, "Distance": 2., "Height": st}).outputs[0], p.inputs["Normal"])
# L'air du matin bleuit les massifs lointains.
far = N(t, "ShaderNodeMapRange", ins={0: N(t, "ShaderNodeCameraData").outputs["View Distance"], 1: 1250., 2: 3000., 3: 0., 4: .62}).outputs[0]
hz = N(t, "ShaderNodeMixShader", ins={0: far, 1: p.outputs[0], 2: N(t, "ShaderNodeEmission", ins={0: (.55, .62, .80, 1), 1: .85}).outputs[0]})
t.links.new(hz.outputs[0], N(t, "ShaderNodeOutputMaterial").inputs[0])

roads = np.concatenate([PATHS[k] for k in PATHS])
ob = sheet("relief", np.linspace(-720, 720, int(500 + 900 * SCALE)), np.linspace(700, -1700, int(700 + 1300 * SCALE)), FG, mt)
co = np.empty(len(ob.data.vertices) * 3, np.float32)
ob.data.vertices.foreach_get("co", co)
co = co.reshape(-1, 3)
dr = near(co[:, 0], -co[:, 1], np.concatenate([curve(r[0, :2], [tuple(r[len(r) // 3, :2]), tuple(r[2 * len(r) // 3, :2])], r[-1, :2], 400) for r in PATHS.values()]))
at = ob.data.attributes.new("route", "FLOAT", "POINT")
at.data.foreach_set("value", (sm(2.6, 1.5, dr) * .8).astype(np.float32))


def water(name, pts, y, col, rough):
    me = bpy.data.meshes.new(name)
    me.from_pydata([B(q[0], y if np.isscalar(y) else y[i], q[1]) for i, q in enumerate(pts)], [], [list(range(len(pts)))[::-1]])
    mm = bpy.data.materials.new(name)
    tt = nodes(mm)
    pp = N(tt, "ShaderNodeBsdfPrincipled", ins={"Base Color": col, "Roughness": rough})
    bn = N(tt, "ShaderNodeTexNoise", ins={0: N(tt, "ShaderNodeNewGeometry").outputs["Position"], "Scale": .5, "Detail": 3.}).outputs[0]
    tt.links.new(N(tt, "ShaderNodeBump", ins={"Strength": .12, "Distance": .5, "Height": bn}).outputs[0], pp.inputs["Normal"])
    tt.links.new(pp.outputs[0], N(tt, "ShaderNodeOutputMaterial").inputs[0])
    me.materials.append(mm)
    FG.objects.link(bpy.data.objects.new(name, me))


th = np.linspace(0, 2 * np.pi, 90, endpoint=False)
water("lac", [(LAKE[0] + math.cos(a) * LAKE[2] * 1.3, LAKE[1] + math.sin(a) * LAKE[3] * 1.3) for a in th], LAKE[4] - .8, (.006, .045, .075, 1), .05)

# Villages : chacun son caractère.
KINDS = {0: ["chalet", "chalet", "ferme", "chalet", "chalet_luxe", "immeuble3", "commerce", "chalet"],
         1: ["residence", "chalet", "chalet", "residence", "chalet", "immeuble3", "chalet"],
         2: ["hotel", "immeuble3", "residence", "chalet", "immeuble3", "commerce", "chalet"],
         3: ["immeuble", "pub_scierie", "immeuble", "pub_btp", "immeuble3", "immeuble", "pub_blanchisserie"],
         4: ["ferme", "chalet", "ferme", "chalet"], 5: ["chalet_luxe", "residence", "hotel", "chalet_luxe", "chalet_luxe", "residence"]}
COUNT = {0: 17, 1: 18, 2: 19, 3: 20, 4: 8, 5: 16}
K = 1.75
spots = []
for v, (vx, vz, vy) in V.items():
    if v != 3:
        put("pub_eglise", vx, float(height(vx, vz)) - .3, vz, 10, facade(5), K * 1.1)
    else:
        put("pub_hydro", vx, float(height(vx, vz)) - .3, vz, 20, None, K * 1.1)
    done, tries = [(vx, vz, 22)], 0
    while len(done) <= COUNT[v] and tries < 6000:
        tries += 1
        a, r = rng.random() * 2 * np.pi, 18 + 58 * rng.random() ** .7
        x, z = vx + math.cos(a) * r * 1.15, vz + math.sin(a) * r * .8
        k = KINDS[v][len(done) % len(KINDS[v])]
        rad = 17 if k in ("chalet", "ferme", "commerce") else 22
        if any(math.hypot(x - q[0], z - q[1]) < (rad + q[2]) * .5 + 3 for q in done) or float(near(np.array([x]), np.array([z]), roads)[0]) < rad * .52:
            continue
        if math.hypot((x - LAKE[0]) / LAKE[2], (z - LAKE[1]) / LAKE[3]) < 1.22 or float(near(np.array([x]), np.array([z]), river)[0]) < 13:
            continue
        hs = [float(height(x + dx, z + dz)) for dx in (-9, 9) for dz in (-9, 9)]
        if max(hs) - min(hs) > 13:
            continue
        put(k, x, min(hs), z, rng.choice([-28, -12, 0, 14, 30]) + rng.random() * 6, facade(int(rng.integers(6)) if v != 3 else [1, 2][len(done) % 2]), K)
        done.append((x, z, rad))
    spots += done
    print("village", v, len(done))

# Forêts : versants moyens, clairsemées près des villages.
n = tries = 0
goal = int(12500 * min(1, .35 + SCALE))
while n < goal and tries < 30:
    tries += 1
    X = (rng.random(6000) * 2 - 1) * 520
    Z = 560 - 1350 * rng.random(6000)
    H = height(X, Z)
    gx, gz_ = height(X + 4, Z) - height(X - 4, Z), height(X, Z + 4) - height(X, Z - 4)
    ny = 8 / np.sqrt(gx ** 2 + gz_ ** 2 + 64)
    dens = fbm(X / 85, Z / 85, 31, 4)
    ok = (ny > .62) & (H < 250 + 40 * rng.random(6000)) & (dens > .44 + .12 * rng.random(6000)) & (near(X, Z, roads) > 9) & (near(X, Z, river) > 11)
    ok &= np.hypot((X - LAKE[0]) / LAKE[2], (Z - LAKE[1]) / LAKE[3]) > 1.2
    for x, z, h_ in zip(X[ok], Z[ok], H[ok]):
        if any(math.hypot(x - q[0], z - q[1]) < q[2] * .62 for q in spots):
            continue
        put("epicea_c", x, h_ - .6, z, rng.random() * 360, None, 1.5 + 1.1 * rng.random())
        n += 1
        if n >= goal:
            break
print("sapins", n)

# La rivière : ruban d'eau dans le fond de vallée.
L = river[(river[:, 0] > -165) | (river[:, 0] < -370)]
d_ = np.gradient(river, axis=0)
d_ /= np.linalg.norm(d_, axis=1)[:, None]
nn = np.column_stack([-d_[:, 1], d_[:, 0]])
hy = np.minimum.accumulate(np.array([float(height(*q)) for q in river])[::1]) + 1.1
me = bpy.data.meshes.new("riviere")
vs, fs = [], []
for i, q in enumerate(river):
    y = float(height(*q)) + .9
    for sg in (-1, 1):
        vs.append(B(q[0] + sg * nn[i, 0] * 4.2, y, q[1] + sg * nn[i, 1] * 4.2))
for i in range(len(river) - 1):
    if -330 < river[i, 0] < -122:
        continue
    fs.append((2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2))
me.from_pydata(vs, [], fs)
me.materials.append(bpy.data.materials["lac"])
FG.objects.link(bpy.data.objects.new("riviere", me))

sc.render.engine = "CYCLES"
sc.cycles.samples = SAMPLES
sc.cycles.use_denoising = True
sc.cycles.max_bounces = 5
sc.cycles.transparent_max_bounces = 40
sc.render.resolution_x, sc.render.resolution_y = W, HH
sc.render.resolution_percentage = int(SCALE * 100)
sc.view_settings.view_transform = "AgX"
sc.view_settings.look = "AgX - Medium High Contrast"
sc.view_settings.exposure = .1
sc.render.filepath = os.path.abspath(OUT)
bpy.context.view_layer.update()


def shot(x, y, z):
    c = world_to_camera_view(sc, cam, Vector(B(x, y, z)))
    return [round(c.x, 4), round(1 - c.y, 4)]


js = {"pins": [shot(x, float(height(x, z)) + 34, z) for x, z, _ in V.values()], "routes": {}}
for k in ROUTES:
    a, b = (int(q) for q in k.split("-"))
    if k in PATHS and ROUTES[k]:
        js["routes"][k] = [shot(q[0], float(height(q[0], q[1])) + 1, q[1]) for q in PATHS[k][::4]] + [shot(V[b][0], float(height(*V[b][:2])) + 1, V[b][1])]
    else:
        A, C = (V[q] for q in (a, b))
        js["routes"][k] = [shot(A[0] + (C[0] - A[0]) * f, float(height(*A[:2])) * (1 - f) + float(height(*C[:2])) * f + 30 + 60 * f * (1 - f), A[1] + (C[1] - A[1]) * f) for f in np.linspace(0, 1, 14)]
json.dump(js, open(OUT.rsplit(".", 1)[0] + ".json", "w"))
bpy.ops.render.render(write_still=True)
