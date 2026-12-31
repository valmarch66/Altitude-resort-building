"""Neige de piste raccordable (assets/street/piste.webp), entièrement calculée : velours de dameuse, centaines de virages
taillés qui se recoupent, bourrelets poussés par les carres, neige brassée.
R, G : pente (travers, long) ; B : creux et bosses ; A : neige travaillée. Un carreau = 26 m de large x 52 m de long."""
import numpy as np
from PIL import Image

W, H = 1024, 2048                      # travers, long
MW, ML = 26.0, 52.0
rng = np.random.default_rng(7)
x = (np.arange(W) + 0.5) / W * MW
y = (np.arange(H) + 0.5) / H * ML


def noise(cx: int, cy: int, seed: int) -> np.ndarray:
    g = np.random.default_rng(seed).random((cy, cx))
    fx = np.arange(W) / W * cx
    fy = np.arange(H) / H * cy
    ix, iy = fx.astype(int), fy.astype(int)
    tx, ty = fx - ix, fy - iy
    tx, ty = tx * tx * (3 - 2 * tx), (ty * ty * (3 - 2 * ty))[:, None]
    a = g[np.ix_(iy, ix)] * (1 - tx) + g[np.ix_(iy, (ix + 1) % cx)] * tx
    b = g[np.ix_((iy + 1) % cy, ix)] * (1 - tx) + g[np.ix_((iy + 1) % cy, (ix + 1) % cx)] * tx
    return a * (1 - ty) + b * ty


# Velours : sillons de 0,2 m, passages de 5,2 m avec une arête, usure par plaques.
n_c = 130
cord = 0.5 + 0.5 * np.sin(2 * np.pi * n_c * x / MW)
lane = (x / 5.2) % 1.0
edge = np.exp(-((np.minimum(lane, 1 - lane) * 5.2) / 0.10) ** 2)
worn = np.clip((noise(6, 9, 1) * 0.6 + noise(17, 31, 2) * 0.4 - 0.50) * 4.0, 0, 1)
h = 0.0125 * cord[None, :] * (1 - 0.75 * worn) + 0.032 * edge[None, :] * (1 - 0.7 * worn)
h += worn * (0.030 * noise(60, 120, 3) + 0.022 * noise(150, 300, 4))
h += 0.10 * noise(7, 12, 5) + 0.05 * noise(19, 34, 6)
work = worn * 0.35

# Virages : chaque trace descend tout le carreau et se raccorde ; la carre mord au milieu du virage et lâche entre deux.
for k in range(26):
    per = ML / rng.integers(1, 4)
    amp = per * rng.uniform(0.04, 0.12)
    ph = rng.uniform(0, 2 * np.pi)
    c0 = rng.uniform(0, MW)
    drift = 0.7 * np.sin(2 * np.pi * y / ML + rng.uniform(0, 6.28))
    a = 2 * np.pi * y / per + ph
    c = c0 + amp * np.sin(a) + drift
    bite = np.abs(np.sin(a)) ** 1.5
    side = np.sign(np.sin(a))
    life = 0.12 + 0.88 * np.clip(np.sin(2 * np.pi * y / ML * rng.integers(1, 4) + rng.uniform(0, 6.28)) * 2 + 0.6, 0, 1)
    deep = (0.18 + 0.82 * rng.random() ** 2.2) * life
    slope = np.sqrt(1 + (amp * 2 * np.pi / per * np.cos(a)) ** 2)
    skis = [0.0] if rng.random() < 0.22 else [-0.20, 0.20]
    for s in skis:
        d = (x[None, :] - (c + s)[:, None] + MW / 2) % MW - MW / 2
        d = d / slope[:, None]
        wd = (0.060 + (0.16 if len(skis) == 1 else 0.10) * bite)[:, None]
        cut = np.exp(-(d / wd) ** 2)
        out = d * side[:, None]
        push = np.exp(-((out - wd * 2.1) / (wd * 1.1)) ** 2)
        g = (deep * (0.35 + 0.65 * bite))[:, None]
        h = h * (1 - 0.45 * cut * g) - 0.030 * cut * g + 0.022 * push * g * bite[:, None]
        work = np.maximum(work, np.clip(cut * 0.9 + push * 0.5 * bite[:, None], 0, 1) * g)
        # Neige dérapée, en éventail à l'extérieur du virage.
        fan = np.clip(out / 0.9, 0, 1) * np.exp(-np.clip(out, 0, None) / 0.55) * (bite ** 2)[:, None] * g
        h += fan * 0.022 * (noise(240, 150, 100 + k % 5) - 0.3)

gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * MW / W)
gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / (2 * ML / H)


def blur(a: np.ndarray, r: float) -> np.ndarray:
    fy = np.fft.fftfreq(H)[:, None]
    fx = np.fft.fftfreq(W)[None, :]
    return np.real(np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * (np.pi * r) ** 2 * (fx ** 2 + fy ** 2))))


cav = (h - blur(h, 14)) / 0.055
out = np.stack([np.clip(0.5 + gx * 0.62, 0, 1), np.clip(0.5 + gy * 0.62, 0, 1), np.clip(0.5 + cav * 0.5, 0, 1), np.clip(work, 0.02, 1)], -1)
im = Image.fromarray((out * 255).round().astype("uint8"), "RGBA")
im.save("assets/street/piste.webp", quality=82, alpha_quality=70, exact=True, method=6)
Image.fromarray((out[:, :, 2] * 255).astype("uint8")).resize((512, 1024)).save("/tmp/st/piste_b.png")
