"""Matière de neige raccordable (assets/street/neige.webp), entièrement calculée : dunes soufflées par le vent, croûte, grain, traces.
R, G : pente (128 = plat) ; B : hauteur ; A : traces de pas, de lièvre et de skis (128 = rien, plus bas = creux, plus haut = bourrelet).
Usage : python3 tools/make_snow.py"""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

N = 1024
rng = np.random.default_rng(11)
fx = np.fft.fftfreq(N) * N
FX, FY = np.meshgrid(fx, fx)


def field(lo, hi, stretch=1., ang=0., slope=1.6):
    """Bruit filtré, étiré dans le sens du vent ; lo et hi en motifs par tuile."""
    c, s = np.cos(ang), np.sin(ang)
    u, v = (FX * c + FY * s) * stretch, (-FX * s + FY * c)
    k = np.sqrt(u * u + v * v) + 1e-6
    amp = k ** -slope * np.exp(-(lo / k) ** 4) * np.exp(-(k / hi) ** 4)
    f = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * amp).real
    return (f - f.mean()) / f.std()


def warp(f, a, k):
    y, x = np.mgrid[0:N, 0:N]
    xi, yi = (x + a * k) % N, (y + a * .5 * k) % N
    x0, y0 = xi.astype(int), yi.astype(int)
    tx, ty = xi - x0, yi - y0
    g = lambda yy, xx: f[yy % N, xx % N]
    return (g(y0, x0) * (1 - tx) + g(y0, x0 + 1) * tx) * (1 - ty) + (g(y0 + 1, x0) * (1 - tx) + g(y0 + 1, x0 + 1) * tx) * ty


# Vagues de vent : crêtes nettes d'un côté, douces de l'autre (le champ est décalé sur lui-même selon sa hauteur).
w = field(5, 26, stretch=2.6, ang=.35)
w = warp(w, w, 9.)
crest = 1. - np.abs(np.tanh(w * 1.1))
fine = field(24, 110, stretch=1.9, ang=.35, slope=1.2)
fine = warp(fine, fine, 2.4)
grain = field(110, 420, slope=.4)
soft = field(2, 7)
h = soft * 1.0 + w * .50 + crest * .42 + fine * .10 * (0.4 + .6 * (w > 0)) + grain * .016
h = (h - h.min()) / (h.max() - h.min())
gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * N / 2
gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * N / 2
sc = np.percentile(np.hypot(gx, gy), 99.3)
print("pente au 99e centile", sc)

# Traces, dessinées sur une grande image répétée puis repliée pour raccorder.
S = 2
im = Image.new("L", (N * S, N * S), 0)
lip = Image.new("L", (N * S, N * S), 0)
d, dl = ImageDraw.Draw(im), ImageDraw.Draw(lip)


def dot(x, y, a, b, ang, v):
    for ox in (-N * S, 0, N * S):
        for oy in (-N * S, 0, N * S):
            for dr, e, val in ((dl, 1.55, int(v * .55)), (d, 1., v)):
                p = [(x + ox + np.cos(t) * a * e * np.cos(ang) - np.sin(t) * b * e * np.sin(ang), y + oy + np.cos(t) * a * e * np.sin(ang) + np.sin(t) * b * e * np.cos(ang)) for t in np.linspace(0, 6.283, 14)]
                dr.polygon(p, fill=val)


PX = N * S / 24.                 # une tuile couvre 24 m
def walk(x, y, a, n, kind):
    for i in range(n):
        a += rng.normal(0, .05)
        nx, ny = np.cos(a), np.sin(a)
        if kind == "pas":
            x, y = x + nx * .66 * PX, y + ny * .66 * PX
            sd = (1 if i % 2 else -1) * .13 * PX
            dot(x - ny * sd, y + nx * sd, .15 * PX, .065 * PX, a + sd * .004, 235)
        elif kind == "lièvre":
            x, y = x + nx * .95 * PX, y + ny * .95 * PX
            for u, v, l in ((0, .10, .09), (0, -.10, .09), (-.28, .02, .045), (-.42, -.02, .045)):
                dot(x + (nx * u - ny * v) * PX, y + (ny * u + nx * v) * PX, l * PX, .035 * PX, a, 200)
        else:
            x, y = x + nx * .16 * PX, y + ny * .16 * PX
            a += np.sin(i * .045) * .028
            for sd in (-.12, .12):
                dot(x - ny * sd * PX, y + nx * sd * PX, .12 * PX, .038 * PX, a, 190)


walk(100, 300, .35, 34, "pas")
walk(1500, 1900, -1.9, 30, "pas")
walk(400, 1500, -.6, 26, "lièvre")
walk(1300, 200, 1.9, 24, "lièvre")
walk(1900, 900, 2.6, 150, "ski")
im = im.filter(ImageFilter.GaussianBlur(2.2)).resize((N, N), Image.LANCZOS)
lip = lip.filter(ImageFilter.GaussianBlur(4)).resize((N, N), Image.LANCZOS)
t = np.asarray(im, float) / 255
l = np.clip(np.asarray(lip, float) / 255 - t * 1.4, 0, 1)
tr = 128 - t * 118 + l * 70
out = np.stack([128 + np.clip(gx / sc, -1, 1) * 127, 128 + np.clip(gy / sc, -1, 1) * 127, h * 255, np.clip(tr, 0, 255)], -1)
Image.fromarray(out.round().astype("uint8"), "RGBA").save("assets/street/neige.webp", quality=90, alpha_quality=92, exact=True, method=6)
# Aperçu éclairé.
L = np.array([.62, .30, .55]); L /= np.linalg.norm(L)
gx2 = gx / sc * .55 + (np.roll(tr, -1, 1) - np.roll(tr, 1, 1)) / 90
gy2 = gy / sc * .55 + (np.roll(tr, -1, 0) - np.roll(tr, 1, 0)) / 90
nz = 1 / np.sqrt(1 + gx2 ** 2 + gy2 ** 2)
lum = np.clip((-gx2 * L[0] - gy2 * L[1] + L[2]) * nz, 0, 1)
c = np.array([.42, .52, .74]) * (.55 + .35 * h[..., None]) + lum[..., None] * np.array([.80, .72, .60])
Image.fromarray((np.clip(c * .8, 0, 1) ** (1 / 2.2) * 255).astype("uint8")).save("/tmp/neige_apercu.png")
