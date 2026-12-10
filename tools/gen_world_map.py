#!/usr/bin/env python3
"""Génère l'illustration de la « Carte du monde » (étape 13, lot U) en SVG statique.

Sortie : ui/group_map/world.svg, lue par ui/group_map.gd (vue « Monde »). Style affiche, même famille que
tools/gen_massif_map.py : hémisphère nord vu du pôle (projection azimutale équidistante), mer bleu-gris,
terres crème à facettes, chaînes de montagnes stylisées, papier crème et cerclage laiton. Aucun texte :
pastilles et noms sont posés par le jeu (même projection : GroupMap.world_pt).

Repère : viewBox 0 0 1000 1300 ; centre du globe (500, 600), rayon 470 pour la latitude 20° N.
Europe en bas à droite, l'Amérique à gauche, le Japon en haut. Usage : python3 tools/gen_world_map.py
"""
import math
import pathlib
import random

R = random.Random(1313)
W, H = 1000, 1300
CX, CY, RAD, LAT_MIN, LON0 = 500.0, 600.0, 470.0, 20.0, -30.0
OUT = pathlib.Path(__file__).resolve().parent.parent / "ui" / "group_map" / "world.svg"

parts: list[str] = []
defs: list[str] = []


def proj(lon, lat):
    r = RAD * (90.0 - max(lat, LAT_MIN - 2)) / (90.0 - LAT_MIN)
    t = math.radians(lon - LON0)
    return CX + r * math.sin(t), CY + r * math.cos(t)


def f(v):
    return f"{v:.1f}".rstrip("0").rstrip(".")


def poly_geo(pts, fill, extra=""):
    xy = [proj(lo, la) for lo, la in pts]
    parts.append(f'<path d="M{" L".join(f"{f(x)} {f(y)}" for x, y in xy)}Z" fill="{fill}"{extra}/>')
    return xy


def poly(xy, fill, extra=""):
    parts.append(f'<path d="M{" L".join(f"{f(x)} {f(y)}" for x, y in xy)}Z" fill="{fill}"{extra}/>')


# Terres (lon, lat), tracés volontairement simplifiés (style low-poly). La coupe à 20° N ferme les polygones.
NA = [(-168, 65.5), (-165, 68.5), (-156, 71.3), (-141, 69.7), (-128, 70.2), (-110, 68), (-95, 71.5), (-85, 69.5),
      (-82, 66), (-90, 63), (-94, 59), (-92, 57), (-82, 55), (-79, 52), (-77, 60), (-78, 62.5), (-71, 61), (-65, 60),
      (-61, 55.5), (-56, 52), (-60, 47), (-66, 44.5), (-70, 42), (-74, 40.5), (-76, 37), (-75.5, 35), (-81, 31.5),
      (-80, 27), (-80.5, 25.2), (-82, 26.5), (-83, 29.5), (-89, 30.2), (-94, 29.5), (-97, 26), (-97.5, 21.5),
      (-97, 19), (-105.5, 19), (-109, 25), (-112.5, 29.5), (-114.8, 31.8), (-117, 32.5), (-120.6, 34.6),
      (-124, 40.3), (-124.5, 46), (-123, 49), (-127.5, 50.5), (-131, 54), (-135, 57.5), (-140, 59.8), (-146, 60.6),
      (-152, 59), (-157, 57), (-162, 55), (-158, 58.5), (-162, 60), (-166, 61.5), (-164.5, 63.2)]
GREENLAND = [(-73, 78), (-60, 82), (-40, 83.5), (-22, 82), (-18, 77), (-20, 70), (-25, 68), (-35, 65.5), (-43, 60),
             (-48, 61), (-53, 66), (-55, 70.5), (-60, 76)]
EURASIA = [(-10, 36), (-9, 39), (-9.5, 43), (-2, 43.5), (-1.5, 46.5), (-4.7, 48.4), (-1.5, 49.7), (2, 51), (4.5, 53),
           (8.5, 53.8), (8.5, 57), (10.5, 57.7), (12.5, 55.5), (14, 54), (19, 54.5), (21, 57), (23.5, 59.5), (30, 60),
           (23, 60.5), (21.5, 62.5), (25, 65), (22, 65.8), (17.5, 62.5), (18.7, 60), (16.5, 57), (14.2, 55.4),
           (12.6, 56.2), (11, 59), (8, 58), (5.5, 59), (5, 62), (8, 63.5), (12.5, 66), (15, 68.5), (19, 70),
           (25, 71.1), (31, 70), (40, 67.5), (33, 66.3), (41, 64.5), (44, 68), (53, 68.5), (60, 69.8), (68, 72.5),
           (73, 71), (80, 72.5), (87, 74.5), (98, 76), (105, 77.6), (113, 73.5), (128, 73), (140, 72.5), (150, 71.5),
           (160, 69.7), (170, 70), (180, 68.8), (187, 66), (180, 65), (178, 64.5), (172, 64.8), (178, 62.5),
           (170, 60), (163, 59.8), (162, 56), (156, 51), (155.5, 57.5), (160, 61.5), (152, 59), (143, 59.5),
           (137, 54), (141, 52), (140, 48.5), (135, 43.5), (131, 42.8), (129.5, 40.5), (129.4, 36), (126.5, 34.5),
           (126, 37.7), (124.7, 39.8), (121.5, 39), (118, 39), (121, 37), (119.5, 35), (121.8, 31), (122, 29),
           (119.5, 25.5), (116, 22.8), (110.5, 21), (108, 21.5), (106, 19), (72, 19), (67, 24.5), (61, 25.2),
           (57, 25.6), (56.3, 26.8), (52, 27.5), (48.5, 29.8), (50.5, 25.5), (51.5, 24.2), (56, 24.5), (58.5, 23.5),
           (59.8, 22.4), (58, 19), (-17, 19), (-17, 21), (-16, 24), (-13, 27.5), (-9.8, 30), (-9.5, 33), (-6, 35.8)]
SEAS = [
    [(-5.5, 36), (-2, 35.2), (3, 36.8), (10, 37.3), (11, 33.5), (20, 30.5), (30, 31.2), (35, 32), (36, 36.5), (30, 36.5),
     (27, 37.5), (26, 40.5), (23, 40.5), (23.5, 37.5), (21, 38), (19.5, 40.5), (18.5, 40.2), (13, 45.6), (12.3, 44.3),
     (16, 41.5), (15.6, 38), (12.5, 38), (15, 40.5), (11, 42.5), (8.8, 44.4), (3, 43.3), (3.2, 41.9), (0, 39),
     (-0.5, 38.3), (-2, 36.7)],
    [(28, 41.3), (28.5, 43.5), (30, 45.5), (33, 46), (36.5, 45.3), (39.5, 47), (38, 44.5), (41.5, 41.5), (36, 41.7), (31, 41.1)],
    [(47, 44.5), (50, 46.6), (53, 45.5), (51, 42), (54, 40), (53.9, 37.3), (50, 37.4), (49, 40), (47.5, 43)],
    [(32.5, 29.8), (34, 27), (38, 20), (42, 15), (43, 13), (39, 19), (35, 25)],
    [(-84, 46), (-82, 42), (-79, 43.5), (-76, 44), (-80, 45.5), (-84, 46.5), (-88, 48.5), (-90, 47), (-87, 45)],
]
ISLANDS = [
    [(-5.7, 50), (1.4, 51.2), (1.7, 52.7), (-0.3, 54), (-2, 55.9), (-1.8, 57.6), (-3.3, 58.6), (-5, 58.6), (-6.2, 56.6),
     (-5, 54.8), (-3, 53.4), (-4.6, 52.8), (-4, 51.5)],
    [(-6, 52.1), (-6.2, 54.6), (-7.5, 55.3), (-10, 54.2), (-10.2, 51.6), (-8, 51.6)],
    [(-24, 65.5), (-22, 66.4), (-15, 66.5), (-13.5, 65), (-18, 63.4), (-22.5, 63.8)],
    [(130.9, 34), (132.5, 35.4), (135.8, 35.6), (137, 37), (140, 40), (141.5, 41.4), (142, 39), (140.9, 37.5),
     (140.8, 35.7), (139.8, 35), (137, 34.6), (135.1, 33.8), (132, 33.9)],
    [(140, 42), (141.3, 45.4), (145.2, 44.3), (145.8, 43.3), (143.3, 42), (141, 41.8)],
    [(129.8, 33.3), (131.9, 33.9), (131.4, 31.4), (130.2, 31.3)],
    [(142, 46), (143.5, 49), (144.5, 53.5), (142.5, 54.3), (142, 51)],
    [(11, 78.5), (16, 80), (27, 80.2), (24, 77.2), (16, 76.5)],
    [(52, 71.5), (57, 75.5), (68, 77), (60, 72), (55, 70.6)],
    [(-80, 73), (-68, 70.5), (-62, 66.5), (-65, 63), (-72, 62.5), (-74, 65), (-80, 64), (-86, 70)],
    [(-90, 77), (-78, 83), (-62, 82.5), (-70, 79), (-78, 76.5)],
    [(-118, 70), (-105, 73), (-100, 70), (-110, 68.5)],
    [(-85, 21.8), (-74.2, 20.2), (-77.5, 21.8), (-81, 23.1)],
    [(9.5, 41.2), (9.6, 43), (8.6, 42.5), (8.6, 41.6)],
    [(8.4, 39), (9.8, 39.2), (9.7, 41), (8.2, 40.9)],
    [(12.5, 38), (15.6, 38.3), (15.1, 36.7)],
]
# Chaînes de montagnes (lon, lat, longueur°, orientation°, nombre de sommets).
RANGES = [(6.5, 45.8, 9, 60, 9), (0.5, 42.7, 6, 5, 6), (-108, 42, 22, 70, 11), (-121, 47, 10, 85, 5),
          (138.2, 36.4, 4, 80, 4), (142.8, 43.4, 3, 30, 3), (14, 63, 12, 40, 8), (43, 42.8, 8, 0, 5),
          (85, 43, 18, 0, 8), (60, 58, 14, 88, 5), (-150, 62, 12, 10, 6)]


def shade(xy, base, dark):
    """Facettes : triangles depuis le barycentre, éclairés de la gauche (ombres bleutées)."""
    cx = sum(p[0] for p in xy) / len(xy)
    cy = sum(p[1] for p in xy) / len(xy)
    for a, b in zip(xy, xy[1:] + xy[:1]):
        nx, ny = b[1] - a[1], -(b[0] - a[0])
        L = math.hypot(nx, ny) or 1.0
        light = (-(nx / L) * 0.7 - (ny / L) * 0.7)
        if light < -0.25:
            poly([a, b, (cx, cy)], dark, ' fill-opacity="0.22"')


# --- Papier, cerclage et mer ----------------------------------------------------------------------------
defs.append('<radialGradient id="sea" cx="500" cy="600" r="480" gradientUnits="userSpaceOnUse">'
            '<stop offset="0" stop-color="#d7e0e7"/><stop offset="0.75" stop-color="#bfcdd8"/>'
            '<stop offset="1" stop-color="#a9bccb"/></radialGradient>')
defs.append('<linearGradient id="paper" x1="0" y1="0" x2="0" y2="1300" gradientUnits="userSpaceOnUse">'
            '<stop offset="0" stop-color="#efe7d6"/><stop offset="1" stop-color="#e6dcc6"/></linearGradient>')
defs.append(f'<clipPath id="globe"><circle cx="{CX}" cy="{CY}" r="{RAD}"/></clipPath>')
parts.append(f'<rect width="{W}" height="{H}" fill="url(#paper)"/>')
# Étoiles discrètes dans les coins (affiche nocturne).
for _ in range(70):
    x, y = R.uniform(0, W), R.uniform(0, H)
    if math.hypot(x - CX, y - CY) > RAD + 40:
        parts.append(f'<circle cx="{f(x)}" cy="{f(y)}" r="{f(R.uniform(0.8, 2.0))}" fill="#c8a15a" fill-opacity="0.45"/>')
parts.append(f'<circle cx="{CX}" cy="{CY + 8}" r="{RAD + 22}" fill="#3b2618" fill-opacity="0.18"/>')
parts.append(f'<circle cx="{CX}" cy="{CY}" r="{RAD + 18}" fill="#9c7a3c"/>')
parts.append(f'<circle cx="{CX}" cy="{CY}" r="{RAD + 12}" fill="#e9d3a1"/>')
parts.append(f'<circle cx="{CX}" cy="{CY}" r="{RAD + 4}" fill="#c8a15a"/>')
parts.append(f'<circle cx="{CX}" cy="{CY}" r="{RAD}" fill="url(#sea)"/>')
parts.append('<g clip-path="url(#globe)">')
# Graticule : parallèles et méridiens très légers.
for lat in (30, 40, 50, 60, 70, 80):
    r = RAD * (90 - lat) / (90 - LAT_MIN)
    parts.append(f'<circle cx="{CX}" cy="{CY}" r="{f(r)}" fill="none" stroke="#f4eee2" stroke-opacity="0.45" stroke-width="1.2"/>')
for lon in range(-180, 180, 30):
    x, y = proj(lon, LAT_MIN - 2)
    parts.append(f'<path d="M{CX} {CY} L{f(x)} {f(y)}" stroke="#f4eee2" stroke-opacity="0.35" stroke-width="1.2"/>')

LAND, LAND_DARK, COAST = "#f6f1e6", "#5b7891", "#8aa1b4"
for shape in [NA, GREENLAND, EURASIA] + ISLANDS:
    xy = [proj(lo, la) for lo, la in shape]
    poly([(x + 3, y + 5) for x, y in xy], COAST, ' fill-opacity="0.55"')
for shape in [NA, GREENLAND, EURASIA] + ISLANDS:
    xy = poly_geo(shape, LAND)
    shade(xy, LAND, LAND_DARK)
for sea in SEAS:
    poly_geo(sea, "#c3d0db")
# Banquise : calotte crème autour du pôle.
ice = []
for i in range(36):
    lon = i * 10
    ice.append((lon, 84.5 + R.uniform(-1.5, 1.5)))
poly_geo(ice, "#fbfaf7", ' fill-opacity="0.9"')

# Chaînes : petits sommets à facettes (côté gauche éclairé, côté droit ombre bleutée).
for lon, lat, length, ang, n in RANGES:
    for i in range(n):
        t = (i / max(1, n - 1) - 0.5) * length
        lo = lon + t * math.cos(math.radians(ang)) / max(0.3, math.cos(math.radians(lat)))
        la = lat + t * math.sin(math.radians(ang)) * 0.5 + R.uniform(-0.6, 0.6)
        x, y = proj(lo, la)
        s = R.uniform(7, 12)
        poly([(x - s, y + s * 0.5), (x, y - s), (x, y + s * 0.5)], "#fbfaf7")
        poly([(x, y - s), (x + s, y + s * 0.5), (x, y + s * 0.5)], "#7d93a8")
        poly([(x - s * 0.35, y - s * 0.3), (x, y - s), (x + s * 0.35, y - s * 0.3), (x, y - s * 0.15)], "#ffffff")
parts.append('</g>')
# Rose des vents (en bas à droite) et ornement du cartouche (le titre est posé par le jeu).
rx, ry = 860, 1180
for k in range(8):
    a = math.radians(k * 45)
    L = 54 if k % 2 == 0 else 30
    tip = (rx + math.sin(a) * L, ry - math.cos(a) * L)
    l = (rx + math.sin(a - 0.35) * 10, ry - math.cos(a - 0.35) * 10)
    r = (rx + math.sin(a + 0.35) * 10, ry - math.cos(a + 0.35) * 10)
    poly([tip, l, (rx, ry)], "#9c7a3c")
    poly([tip, (rx, ry), r], "#c8a15a" if k else "#a8232c")
parts.append(f'<circle cx="{rx}" cy="{ry}" r="5" fill="#f4eee2"/>')

OUT.write_text(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}"><defs>{"".join(defs)}</defs>'
               + "".join(parts) + "</svg>\n", encoding="utf-8")
print("écrit", OUT, f"{OUT.stat().st_size // 1024} Ko")
for name, (lo, la) in {"alps": (6.5, 45.9), "pyr": (0.5, 42.7), "rock": (-106.8, 39.6), "jap": (138.5, 36.7),
                       "scan": (13, 61.5)}.items():
    x, y = proj(lo, la)
    print(name, round(x / W, 3), round(y / H, 3))
