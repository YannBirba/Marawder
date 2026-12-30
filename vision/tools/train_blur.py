"""Trains models/blur.json and says how well it does on photos it never saw.

    pip install opencv-python-headless numpy scipy scikit-learn openpyxl pillow
    python tools/train_blur.py path/to/CERTH_ImageBlurDataset

The dataset (4 GB): https://mklab.iti.gr/files/imageblur/CERTH_ImageBlurDataset.zip
Copy the numbers to app/lib/core/blur.dart afterwards.
"""

import json
import os
import sys
from multiprocessing import Pool
from pathlib import Path

import cv2
import numpy as np
import openpyxl
from PIL import Image, ImageOps
from scipy.ndimage import gaussian_filter
from scipy.signal import fftconvolve
from sklearn.neural_network import MLPClassifier
from sklearn.model_selection import GroupKFold, cross_val_predict
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler

sys.path.insert(0, str(Path(__file__).parents[1]))
import blur  # noqa: E402

# How many sharp training photos in 100 may be called blurry, or maybe blurry.
SURE, MAYBE = 0.04, 0.08


def read(path):
    """As the app and the container do: at 2,048 first, then the mean of what each pixel covers."""
    image = Image.open(path)
    image.draft("RGB", (2048, 2048))
    image = ImageOps.exif_transpose(image).convert("RGB")
    image.thumbnail((2048, 2048), Image.BILINEAR)
    gray = np.asarray(image).astype(np.float32) @ np.array([77, 150, 29], np.float32) / 256
    scale = min(1.0, 1024 / max(gray.shape))
    size = round(gray.shape[1] * scale), round(gray.shape[0] * scale)
    return np.floor(cv2.resize(gray, size, interpolation=cv2.INTER_AREA) + 1e-3)


def spoil(g, rng):
    """Out of focus, shaken, or simply soft."""
    kind = rng.integers(3)
    if kind == 0:
        r = rng.uniform(1.6, 9)
        n = int(np.ceil(r))
        y, x = np.mgrid[-n:n + 1, -n:n + 1]
        k = np.clip(r + 0.5 - np.hypot(x, y), 0, 1)
    elif kind == 1:
        k = np.zeros((41, 41))
        angle, bend = rng.uniform(0, 6.3), rng.uniform(-0.06, 0.06)
        steps = angle + np.arange(int(rng.uniform(4, 26) * 4)) * bend / 4
        path = np.cumsum(np.stack([np.sin(steps), np.cos(steps)], 1) / 4, 0)
        for v, u in path - path.mean(0):
            if abs(u) < 19 and abs(v) < 19:
                i, j, fy, fx = int(np.floor(v)) + 20, int(np.floor(u)) + 20, v % 1, u % 1
                k[i:i + 2, j:j + 2] += np.outer([1 - fy, fy], [1 - fx, fx])
    else:
        s = rng.uniform(1.4, 6)
        n = int(3 * s) + 1
        y, x = np.mgrid[-n:n + 1, -n:n + 1]
        k = np.exp(-(x * x + y * y) / 2 / s / s)
    p = k.shape[0] // 2
    g = fftconvolve(np.pad(g, p, mode="edge"), k / k.sum(), mode="same")[p:-p, p:-p]
    # The noise of the sensor is not blurred.
    return np.clip(g + rng.normal(0, rng.uniform(0, 3.5), g.shape), 0, 255).round()


def subject(g, rng):
    """A sharp subject before a soft background, as a real camera draws it. The dataset, made
    with small sensors, has almost none: without these, sharp birds were called blurry."""
    h, w = g.shape
    rows, columns = np.mgrid[:h, :w]
    fine = np.sqrt(gaussian_filter(blur.details(g), 8))
    for _ in range(20):
        a = rng.uniform(0.05, 0.24) * max(h, w)
        b, turn = a * rng.uniform(0.45, 1), rng.uniform(0, np.pi)
        x, y = columns - rng.uniform(0.25, 0.75) * w, rows - rng.uniform(0.25, 0.75) * h
        u, v = x * np.cos(turn) + y * np.sin(turn), y * np.cos(turn) - x * np.sin(turn)
        mask = np.clip((1.15 - np.hypot(u / a, v / b)) / 0.3, 0, 1)
        # A piece of sky is no subject.
        if fine[mask == 1].mean() > np.quantile(fine, 0.6):
            break
    back = gaussian_filter(g, rng.uniform(2.5, 14))
    if rng.random() < 0.4:  # Sky, night or a plain wall.
        back = back * rng.uniform(0.05, 0.5) + rng.uniform(0, 150)
    noise = rng.normal(0, rng.uniform(0, 2), g.shape)
    return np.clip(g * mask + back * (1 - mask) + noise, 0, 255).round()


def soften(g, rng):
    """Each program makes pictures smaller in its own way, some more softly than others."""
    return gaussian_filter(g, rng.uniform(0, 0.4)).round()


def measure(job):
    path, blurry, train = job
    g = read(path)
    rows = [(path.name, blurry, blur.measures(g))]
    if train and not blurry:
        rng = np.random.default_rng(sum(map(ord, path.name)))
        rows.append((path.name, 1, blur.measures(spoil(g, rng))))
        noisy = np.clip(g + rng.normal(0, rng.uniform(1, 5), g.shape), 0, 255).round()
        rows.append((path.name, 0, blur.measures(soften(noisy, rng))))
        portrait = subject(g, rng)
        rows.append((path.name, 0, blur.measures(soften(portrait, rng))))
        rows.append((path.name, 1, blur.measures(spoil(portrait, rng))))
        rows.append((path.name, 0, blur.measures(soften(subject(g, rng), rng))))
    return rows


def collect(jobs):
    with Pool(max(1, (os.cpu_count() or 2) - 1)) as pool:
        rows = sum(pool.map(measure, jobs, chunksize=8), [])
    names, blurry, x = zip(*rows)
    return np.array(names), np.array(blurry), np.array(x)


def main(root):
    train = [(p, int("Blurred" in d), True) for d in ("Undistorted", "Naturally-Blurred")
             for p in sorted((root / "TrainingSet" / d).glob("*.*"))]
    sheet = openpyxl.load_workbook(root / "EvaluationSet" / "NaturalBlurSet.xlsx").active
    labels = {str(a).strip(): int(b == 1) for a, b in list(sheet.iter_rows(values_only=True))[1:]}
    test = [(p, labels[p.stem], False) for p in sorted((root / "EvaluationSet" / "NaturalBlurSet").glob("*.*"))]

    names, y, x = collect(train)
    net = make_pipeline(StandardScaler(), MLPClassifier((24,), alpha=5.0, max_iter=1500, random_state=1))
    # The thresholds come from the training photos only.
    guess = cross_val_predict(net, x, y, cv=GroupKFold(5), groups=names, method="predict_proba")[:, 1]
    sharp = guess[y == 0]
    above = {k: round(float(np.quantile(sharp, 1 - v)), 3) for k, v in {"above": SURE, "maybe": MAYBE}.items()}
    net.fit(x, y)

    _, y, x = collect(test)
    found = net.predict_proba(x)[:, 1]
    for name, limit in above.items():
        p = found > limit
        print(f"{name}: blurry photos found {p[y == 1].mean():.1%}, sharp ones called so {p[y == 0].mean():.1%}")

    scale, mlp = net[0], net[1]
    w = mlp.coefs_[0].T / scale.scale_
    first = mlp.intercepts_[0] - w @ scale.mean_

    def short(values):
        return [float(f"{v:.5g}") for v in values]

    blur_json = Path(__file__).parents[1] / "models" / "blur.json"
    blur_json.write_text(json.dumps({
        "hidden": [short(np.r_[b, r]) for b, r in zip(first, w)],
        "out": short(np.r_[mlp.intercepts_[1], mlp.coefs_[1][:, 0]]),
        **above,
    }, indent=1))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
