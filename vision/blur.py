"""Tells blurry photos from sharp ones: the same measures and the same very small
network as app/lib/core/blur.dart. Trained by tools/train_blur.py."""

import json
from pathlib import Path

import numpy as np

MODEL = json.loads((Path(__file__).parent / "models" / "blur.json").read_text())
HIDDEN, OUT = np.array(MODEL["hidden"]), np.array(MODEL["out"])
# Surely blurry, and worth a second look.
ABOVE, MAYBE = MODEL["above"], MODEL["maybe"]
TILE = 64


def half(g):
    h, w = g.shape[0] // 2 * 2, g.shape[1] // 2 * 2
    g = g[:h, :w]
    return (g[::2, ::2] + g[1::2, ::2] + g[::2, 1::2] + g[1::2, 1::2]) / 4


def details(g):
    out = np.zeros_like(g)
    out[1:-1, 1:-1] = g[1:-1, :-2] + g[1:-1, 2:] + g[:-2, 1:-1] + g[2:, 1:-1] - 4 * g[1:-1, 1:-1]
    return out ** 2


def measures(gray):
    """Of a picture of about 1024 on its long side. None when it is too small to judge."""
    g = gray.astype(np.float32)
    ny, nx = g.shape[0] // TILE, g.shape[1] // TILE
    if ny * nx == 0:
        return None

    def tiles(a, t=TILE):
        return a[:ny * t, :nx * t].reshape(ny, t, nx, t).mean((1, 3)).ravel()

    # Fine details, at full size, at half and at a quarter. What blur takes away first is what
    # only shows at full size.
    second = half(g)
    detail = [tiles(details(g)), tiles(details(second), TILE // 2), tiles(details(half(second)), TILE // 4)]
    logs = [np.log(d + 0.5) for d in detail]
    r0, r1 = logs[0] - logs[1], logs[1] - logs[2]
    # Slopes: when they all go the same way, the camera moved.
    gx, gy = np.zeros_like(g), np.zeros_like(g)
    gx[:, 1:-1] = (g[:, 2:] - g[:, :-2]) / 2
    gy[1:-1] = (g[2:] - g[:-2]) / 2
    xx, yy, xy = tiles(gx * gx), tiles(gy * gy), tiles(gx * gy)
    along = np.hypot(xx - yy, 2 * xy) / (xx + yy + 1)
    # A blurred background is normal: the sharpest tiles count apart.
    top = np.argsort(detail[0])[-max(1, nx * ny // 20):]
    mid = np.argsort(detail[1])[-max(1, nx * ny // 5):]
    a, b, c = xx[mid].sum(), yy[mid].sum(), xy[mid].sum()
    return np.array([
        logs[0][top].mean(), logs[1][top].mean(), logs[2][top].mean(),
        r0[top].mean(), r1[top].mean(), r0[mid].mean(), r1[mid].mean(),
        np.quantile(r0[mid], 0.9), np.quantile(r1[mid], 0.9),
        np.quantile(logs[0], 0.5), np.quantile(logs[1], 0.5), np.quantile(logs[0], 0.05), np.quantile(logs[2], 0.5),
        along[top].mean(), along[mid].mean(), np.hypot(a - b, 2 * c) / (a + b + 1),
        (logs[0] > np.log(60)).mean(), g.mean() / 255, g.std() / 64,
    ])


def blurriness(gray):
    """From 0, sharp, to 1, blurry."""
    x = measures(gray)
    if x is None:
        return 0.0
    seen = np.maximum(0, HIDDEN[:, 0] + HIDDEN[:, 1:] @ x)
    return float(1 / (1 + np.exp(-(OUT[0] + OUT[1:] @ seen))))
