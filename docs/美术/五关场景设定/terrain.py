"""Bake original pigment maps. Run from the project root with numpy, scipy and Pillow."""

import numpy as np
from PIL import Image
from scipy.ndimage import zoom, gaussian_filter
from scipy.spatial import cKDTree
from pathlib import Path

out = Path("game/world/landscapes")
rng = np.random.default_rng(59)


def noise(scale):
    h, w = round(H / scale), round(W / scale)
    return zoom(rng.normal(size=(h, w)).astype("f"), (H / h, W / w), order=1)


def clamp(a):
    return np.clip(a, 0, 1)


def blend(a, b, t):
    return a + (np.array(b) - a) * clamp(t)[..., None]


def pool(x, z, w, h):
    return np.exp(-(((X - x) / w) ** 2) - ((Z - z) / h) ** 2)


def paving(step, aspect, variation):
    i, j = np.meshgrid(
        np.arange(-w / step - 4, w / step + 4), np.arange(-h * aspect / step - 4, h * aspect / step + 4)
    )
    seeds = np.stack([i + 0.46 * (np.arange(len(i))[:, None] % 2), j], -1).reshape(-1, 2)
    seeds += rng.uniform(-variation, variation, seeds.shape)
    flow = 0.038 * grain + 0.012 * fine + 0.003 * grit
    d, ix = cKDTree(seeds).query(np.stack([(X + flow) / step, (Z * aspect + flow) / step], -1), k=3)
    edge = (
        (d[:, :, 1] - d[:, :, 0]) * 0.55 - (0.05 - clamp((d[:, :, 2] - d[:, :, 1]) * 3.7) * 0.05)
    ).astype("f")
    val = rng.normal(size=len(seeds)).astype("f")[ix[:, :, 0]]
    return edge, val


def finish(a, name):
    im = Image.fromarray(np.clip(a, 0, 255).astype("uint8"))
    im.save(out / (name + ".webp"), quality=92, method=5)


for name, w, h, bg in [
    ("moor", 12.8, 7.8, [111, 77, 72]),
    ("ferry", 8.65, 5.35, [85, 74, 95]),
    ("mine", 11.2, 7.2, [72, 61, 75]),
    ("salt", 11.2, 7.2, [169, 146, 161]),
    ("city", 10.4, 7.2, [55, 56, 87]),
]:
    W, H = round(128 * w), round(128 * h)
    Z, X = np.mgrid[-h : h : H * 1j, -w : w : W * 1j].astype("f")
    grain, fine, grit = noise(16), noise(4), noise(1)
    cloud = noise(70) + noise(29) * 0.57
    grain += cloud * 0.4
    edge, v = paving(0.72, 1.33, 0.215)
    relief = clamp(edge * 18) ** 0.62 + fine * 0.04
    dy, dx = np.gradient(gaussian_filter(relief, 0.79))
    marks = grain * 5 + fine * 4 + grit * 4 + cloud * 4
    a = np.array(bg) + (marks + v * 6 + (dy + dx) * 80 - 26 * (1 - relief))[..., None]
    a += clamp(grain + v * 0.45 - 1.3)[..., None] * [9, 9, 16]
    if name == "moor":
        radius = np.hypot(X * 0.68, Z + 0.1)
        track = abs(abs(radius + 0.045 * grain - 5.04) - 0.39)
        earth = (
            np.array([104, 68, 66])
            + (marks + 5 * cloud - 22 * clamp(1 - track * 11) + 6 * clamp(1 - abs(track - 0.14) * 11))[
                ..., None
            ]
        )
        a = blend(earth, a, clamp(cloud + grain * 0.3 + v * 0.5 + radius * 0.2 - 1) * 0.85)
        a = blend(a, [83, 58, 94], clamp(0.4 - 0.2 * cloud + 0.031 * X) * 0.73)
        a += pool(-1, -7, 3, 2)[..., None] * [88, 41, 4]
        a += clamp((radius - 5) * 0.3 + grain * 0.42)[..., None] * [17, 10, -7]
    if name == "ferry":
        a += np.exp(-abs(abs(X) - 1.5) * 2)[..., None] * [2, 48, 58]
        a += pool(7.9, 0.8, 2.4, 2.4)[..., None] * [100, 44, 5]
        a += pool(-1.85, -2.7, 2, 1.5)[..., None] * [65, 33, 8]
        a += clamp(cloud + fine * 0.44 - 1)[..., None] * [10, 12, 24]
    if name == "mine":
        a += pool(-7, -1.6, 2.7, 1.6)[..., None] * [24, 34, 58]
        a -= clamp(abs(Z) - 0.52)[..., None] * clamp(-X - 1.2)[..., None] * [31, 31, 34]
        for x, z in [(0, -5.6), (0, 5.6), (5.3, 3.9), (-2.3, -2)]:
            a += pool(x, z, 1.5, 1.7)[..., None] * [0, 45, 47]
        for x, z in [(-3, 1.5), (3.4, -1.5), (9, -7), (9, 6.6)]:
            a += pool(x, z, 2, 1.3)[..., None] * [69, 26, 2]
    if name == "salt":
        e, t = paving(1.54, 1.13, 0.46)
        crust = np.array([166, 138, 165]) + (marks + t * 10)[..., None]
        crust = blend(crust, [90, 123, 168], clamp(grain * 0.3 + cloud * 0.41 - 0.14) * 0.71)
        crust += clamp(1 - e * 19)[..., None] * [68, 67, 58]
        crust -= clamp(1 - abs(e - 0.066) * 20)[..., None] * [28, 30, 34]
        a = blend(a, crust, clamp(np.minimum(abs(Z) - 1.45, 5.2 - X) * 80))
        a += clamp(1.1 - grain * 1.4 - cloud * 0.64)[..., None] * [8, 9, 22]
    if name == "city":
        for i, c in enumerate([[19, 69, 124], [134, 49, 6], [126, 70, 4], [95, 27, 111]]):
            s, t = 2 * (i % 2) - 1, 2 * (i // 2) - 1
            a += (pool(s * 6, t * 3.6, 2.5, 2) + pool(s * 9, t * 5, 2.5, 2.4))[..., None] * c
        a += pool(0, -6, 2.6, 3.6)[..., None] * [17, 19, 56]
        a += clamp(cloud + 0.4 * grain - 1.3)[..., None] * [7, 11, 22]
    edgefade = clamp(np.minimum(w - abs(X), h - abs(Z)) * 0.62 + 0.085 * grain)
    a *= 0.62 + 0.38 * edgefade[..., None]
    finish(a, name)
    print(name, flush=True)
# Shared noise for refracted currents, mist, moving caustics and fine surface wear.
W = H = 512
from scipy.ndimage import map_coordinates


def periodic(n):
    return map_coordinates(
        rng.normal(size=(n, n)), np.mgrid[0:n:512j, 0:n:512j], mode="grid-wrap", order=3
    )


finish(
    np.stack(
        [
            127 + 42 * periodic(6) + 24 * periodic(15) + 10 * periodic(32) + 7 * periodic(81)
            for i in range(3)
        ],
        -1,
    ),
    "swirl",
)
