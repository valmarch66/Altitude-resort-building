"""Planche des signaux de piste : disques numérotés des jalons, bandeau « Ralentir », toile du plan des pistes. Dessin original.
Usage : python3 tools/make_signs.py (depuis magnat/) -> assets/street/signaux.webp"""
from PIL import Image, ImageDraw, ImageFont, ImageFilter
S = 2
W, H = 1024 * S, 1024 * S
COL = [(28, 138, 72), (28, 92, 190), (196, 32, 36), (24, 24, 30)]
im = Image.new("RGBA", (W, H), (255, 255, 255, 0))
d = ImageDraw.Draw(im)
bold = "ui/theme/fonts/OpenSans-Bold.woff2"
F = lambda n: ImageFont.truetype(bold, n * S)
c = 64 * S
for k in range(4):                       # 32 disques par couleur : deux rangées de seize
    for n in range(32):
        x, y = (n % 16) * c, (k * 2 + n // 16) * c
        d.ellipse([x + 3 * S, y + 3 * S, x + c - 3 * S, y + c - 3 * S], fill=(250, 250, 248, 255))
        d.ellipse([x + 6 * S, y + 6 * S, x + c - 6 * S, y + c - 6 * S], fill=COL[k] + (255,))
        d.text((x + c / 2, y + c / 2), str(n + 1), font=F(28 if n > 8 else 33), fill=(255, 255, 255, 255), anchor="mm")
# Bandeau « Ralentir » : 1024 x 128, rang 512.
y = 512 * S
d.rectangle([0, y, W, y + 128 * S], fill=(243, 122, 24, 255))
for i in range(-2, 40):
    d.polygon([(i * 30 * S, y), (i * 30 * S + 14 * S, y), (i * 30 * S + 2 * S, y + 14 * S), (i * 30 * S - 12 * S, y + 14 * S)], fill=(20, 28, 48, 255))
    d.polygon([(i * 30 * S, y + 114 * S), (i * 30 * S + 14 * S, y + 114 * S), (i * 30 * S + 2 * S, y + 128 * S), (i * 30 * S - 12 * S, y + 128 * S)], fill=(20, 28, 48, 255))
for j, t in enumerate(("RALENTIR", "SLOW")):
    d.text((W * (.30 + .46 * j), y + 65 * S), t, font=F(74), fill=(255, 255, 255, 255), anchor="mm")
# Plan des pistes : 512 x 384 en (0, 640).
p = Image.new("RGB", (512 * S, 384 * S), (196, 220, 240))
q = ImageDraw.Draw(p)
for i in range(384 * S):
    t = i / (384 * S)
    q.line([(0, i), (512 * S, i)], fill=(int(150 + 80 * t), int(190 + 45 * t), int(228 + 18 * t)))
mt = [(0, 250), (60, 150), (110, 190), (190, 60), (250, 130), (320, 40), (390, 150), (440, 110), (512, 230), (512, 384), (0, 384)]
q.polygon([(a * S, b * S) for a, b in mt], fill=(246, 249, 253))
for a, b, e in ((190, 60, 250), (320, 40, 390), (60, 150, 110), (440, 110, 490)):
    q.polygon([(a * S, b * S), (e * S, (b + 130) * S), ((a + 22) * S, (b + 150) * S)], fill=(206, 220, 238))
import random
random.seed(4)
for _ in range(260):
    a, b = random.random() * 512, 230 + random.random() * 130
    q.polygon([(a * S, (b - 11) * S), ((a - 4) * S, b * S), ((a + 4) * S, b * S)], fill=(52, 92, 76))
for k, pts in ((3, [(320, 46), (300, 110), (330, 170), (290, 250), (260, 340)]), (2, [(190, 66), (215, 140), (180, 210), (215, 280), (240, 345)]), (1, [(320, 46), (370, 130), (350, 210), (390, 280), (330, 345)]), (0, [(190, 66), (140, 160), (165, 240), (110, 300), (190, 348)])):
    q.line([(a * S, b * S) for a, b in pts], fill=COL[k], width=7 * S, joint="curve")
for a, b in (((250, 350), (320, 46)), ((205, 350), (190, 66))):
    q.line([(a[0] * S, a[1] * S), (b[0] * S, b[1] * S)], fill=(30, 34, 46), width=3 * S)
q.rectangle([0, 0, 512 * S, 44 * S], fill=(20, 34, 62))
q.text((256 * S, 22 * S), "PLAN DES PISTES", font=F(26), fill=(238, 214, 160), anchor="mm")
im.paste(p, (0, 640 * S))
# Couleur étendue sous le transparent, pour des contours nets à toute distance.
im = im.resize((1024, 1024), Image.LANCZOS)
im.save("assets/street/signaux.webp", quality=92, method=6)
print(im.size)
