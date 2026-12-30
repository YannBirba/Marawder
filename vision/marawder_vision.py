"""Analyzes preview images. No database, no disk writes, no outbound requests.

POST /analyze?eyes=1   body: JPEG   -> scores and reasons
GET  /bench                         -> milliseconds per feature
GET  /health
"""

import json
import os
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Lock
from urllib.parse import parse_qs, urlparse

import cv2
import numpy as np

import blur

MODELS = Path(__file__).parent / "models"
MODEL_VERSION = "yunet-2023mar+eyes-0001+blur-1+rules-2"
MAX_BYTES = 10 * 1024 * 1024
MAX_EDGE = 4096
DETECT_EDGE = 1280

# First guesses, to be adjusted with annotated photos (docs/04-roadmap.md, step 4).
BLURRY_FACE = 25.0
CLOSED = 0.85


class Analyzer:
    def __init__(self):
        self.faces = cv2.FaceDetectorYN.create(
            str(MODELS / "face_detection_yunet_2023mar.onnx"), "", (320, 320), 0.8, 0.3, 200)
        self.eyes = cv2.dnn.readNetFromONNX(str(MODELS / "open_closed_eye.onnx"))
        # Neither model may be used by two threads at once.
        self.lock = Lock()

    def detect(self, image):
        scale = min(1.0, DETECT_EDGE / max(image.shape[:2]))
        small = cv2.resize(image, None, fx=scale, fy=scale, interpolation=cv2.INTER_AREA) if scale < 1 else image
        with self.lock:
            self.faces.setInputSize((small.shape[1], small.shape[0]))
            _, found = self.faces.detect(small)
        return [] if found is None else [f / scale for f in found[:, :14]]

    def closed_probability(self, image, face):
        """Lowest value of both eyes: a wink is not a failed photo."""
        right, left = face[4:6], face[6:8]
        distance = float(np.linalg.norm(left - right))
        if distance < 24:
            return None  # Too small, or seen from the side.
        # Levels the eyes, then cuts a square around each one.
        angle = float(np.degrees(np.arctan2(left[1] - right[1], left[0] - right[0])))
        half = distance * 0.3
        values = []
        for eye in (right, left):
            matrix = cv2.getRotationMatrix2D((float(eye[0]), float(eye[1])), angle, 16 / half)
            matrix[:, 2] += 16 - eye
            crop = cv2.warpAffine(image, matrix, (32, 32), flags=cv2.INTER_AREA, borderMode=cv2.BORDER_REPLICATE)
            blob = cv2.dnn.blobFromImage(crop, 1 / 255.0, (32, 32), (127, 127, 127), swapRB=False)
            with self.lock:
                self.eyes.setInput(blob)
                out = self.eyes.forward().reshape(-1)
            values.append(float(out[0]))
        return min(values)

    def analyze(self, image, eyes):
        gray = cv2.cvtColor(image, cv2.COLOR_BGR2GRAY)
        faces, reasons = [], set()
        for found in self.detect(image):
            x, y, w, h = found[:4]
            x0, y0 = max(0, int(x)), max(0, int(y))
            crop = gray[y0:max(y0 + 1, int(y + h)), x0:max(x0 + 1, int(x + w))]
            if min(crop.shape) < 40:
                continue
            faces.append({
                "box": [round(float(v), 1) for v in (x, y, w, h)],
                "sharpness": round(sharpness(cv2.resize(crop, (160, 160), interpolation=cv2.INTER_AREA)), 2),
                "closed": self.closed_probability(image, found) if eyes else None,
                "area": float(w * h),
            })
        # Background faces do not count: keep those at least a fifth of the largest.
        largest = max((f["area"] for f in faces), default=0)
        main = [f for f in faces if f["area"] >= largest / 5]
        whole = sharpest_area(gray)
        if main:
            if max(f["sharpness"] for f in main) < BLURRY_FACE:
                reasons.add("blurry_face")
            if any(f["closed"] is not None and f["closed"] > CLOSED for f in main):
                reasons.add("eyes_closed")
        dark, bright = float((gray < 8).mean()), float((gray > 250).mean())
        if dark > 0.6:
            reasons.add("too_dark")
        if bright > 0.4:
            reasons.add("too_bright")
        # Where nothing shows, nothing is sharp.
        if not main and not reasons:
            soft = blur.blurriness(shrink(gray))
            if soft > blur.MAYBE:
                reasons.add("blurry" if soft > blur.ABOVE else "maybe_blurry")
        return {
            "model_version": MODEL_VERSION,
            "sharpness": round(whole, 2),
            "exposure": round(float(gray.mean()) / 255, 4),
            "faces": [{k: v for k, v in f.items() if k != "area"} for f in main],
            "reasons": sorted(reasons),
            # What burst photos are ranked by: faces first, else the whole photo.
            "best_score": round(float(np.mean([f["sharpness"] for f in main])) if main else whole, 2),
        }


def sharpness(gray):
    return float(cv2.Laplacian(cv2.GaussianBlur(gray, (3, 3), 0), cv2.CV_64F).var())


def shrink(gray):
    scale = min(1.0, 1024 / max(gray.shape))
    return cv2.resize(gray, None, fx=scale, fy=scale, interpolation=cv2.INTER_AREA)


def sharpest_area(gray):
    """A blurred background is normal, so only the sharpest tiles count."""
    small = shrink(gray)
    h, w = small.shape
    tiles = [sharpness(small[y:y + 64, x:x + 64]) for y in range(0, max(1, h - 63), 64) for x in range(0, max(1, w - 63), 64)]
    return float(np.mean(sorted(tiles)[-max(1, len(tiles) // 20):]))


def decode(body):
    if not body.startswith(b"\xff\xd8"):
        return None
    image = cv2.imdecode(np.frombuffer(body, np.uint8), cv2.IMREAD_COLOR)
    return None if image is None or max(image.shape[:2]) > MAX_EDGE else image


def bench(analyzer):
    image = np.random.default_rng(1).integers(0, 255, (1365, 2048, 3), np.uint8)
    face = np.array([800, 400, 300, 380, 880, 550, 1020, 550, 950, 620, 890, 690, 1010, 690], np.float32)

    def milliseconds(task):
        task()
        start = time.perf_counter()
        for _ in range(3):
            task()
        return round((time.perf_counter() - start) * 1000 / 3, 1)

    return {"faces": milliseconds(lambda: analyzer.analyze(image, False)),
            "eyes": milliseconds(lambda: analyzer.closed_probability(image, face))}


class Handler(BaseHTTPRequestHandler):
    analyzer = None
    timeout = 60

    def answer(self, status, value):
        body = json.dumps(value).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/health":
            self.answer(200, {"ok": True})
        elif self.path == "/bench":
            self.answer(200, bench(self.analyzer))
        else:
            self.answer(404, {"error": "not_found"})

    def do_POST(self):
        url = urlparse(self.path)
        try:
            length = int(self.headers.get("Content-Length", ""))
        except ValueError:
            length = 0
        if url.path != "/analyze" or not 0 < length <= MAX_BYTES:
            self.close_connection = True
            return self.answer(404 if url.path != "/analyze" else 413, {"error": "refused"})
        try:
            image = decode(self.rfile.read(length))
        except cv2.error:
            image = None
        if image is None:
            return self.answer(422, {"error": "not_a_jpeg"})
        start = time.perf_counter()
        result = self.analyzer.analyze(image, parse_qs(url.query).get("eyes") == ["1"])
        result["took_ms"] = round((time.perf_counter() - start) * 1000, 1)
        self.answer(200, result)

    def log_message(self, form, *args):
        print(json.dumps({"time": time.time(), "message": form % args}), file=sys.stderr, flush=True)


def main():
    cv2.setNumThreads(int(os.environ.get("MARAWDER_VISION_THREADS", "1")))
    Handler.analyzer = Analyzer()
    ThreadingHTTPServer((os.environ.get("MARAWDER_VISION_HOST", "0.0.0.0"), 8900), Handler).serve_forever()


if __name__ == "__main__":
    main()
