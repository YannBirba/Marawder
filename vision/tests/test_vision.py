import json
import sys
import threading
import unittest
import urllib.error
import urllib.request
from http.server import ThreadingHTTPServer
from pathlib import Path

import cv2
import numpy as np

sys.path.insert(0, str(Path(__file__).parents[1]))
import blur  # noqa: E402
import marawder_vision as vision  # noqa: E402

PORTRAIT = cv2.imread(str(Path(__file__).parent / "astronaut.jpg"))


class VisionTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        vision.Handler.analyzer = cls.analyzer = vision.Analyzer()
        vision.Handler.log_message = lambda *a: None
        cls.server = ThreadingHTTPServer(("127.0.0.1", 0), vision.Handler)
        threading.Thread(target=cls.server.serve_forever, daemon=True).start()
        cls.url = f"http://127.0.0.1:{cls.server.server_port}"

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown()

    def post(self, body):
        try:
            with urllib.request.urlopen(urllib.request.Request(self.url + "/analyze?eyes=1", body), timeout=20) as r:
                return r.status, json.load(r)
        except urllib.error.HTTPError as e:
            return e.code, json.load(e)

    def test_a_good_portrait_has_no_reproach(self):
        r = self.analyzer.analyze(PORTRAIT, True)
        self.assertEqual((1, []), (len(r["faces"]), r["reasons"]))
        self.assertLess(r["faces"][0]["closed"], 0.2)

    def test_a_blurred_portrait_is_reported_and_ranked_lower(self):
        blurred = self.analyzer.analyze(cv2.GaussianBlur(PORTRAIT, (0, 0), 4), True)
        self.assertIn("blurry_face", blurred["reasons"])
        self.assertLess(blurred["best_score"], self.analyzer.analyze(PORTRAIT, True)["best_score"])

    def test_a_blurred_background_is_not_a_blurry_photo(self):
        image = np.full((1000, 1500, 3), 120, np.uint8)
        noise = np.random.default_rng(1).integers(0, 255, (300, 300, 3), np.uint8)
        image[300:600, 500:800] = noise
        self.assertNotIn("blurry", self.analyzer.analyze(image, False)["reasons"])
        self.assertIn("blurry", self.analyzer.analyze(cv2.GaussianBlur(image, (0, 0), 25), False)["reasons"])

    def test_the_blur_model_answers_as_the_one_of_the_app(self):
        # The same numbers are checked in app/test/core_test.dart.
        y, x = np.mgrid[0:768, 0:1024]
        for p, expected in (12, 0.74211), (48, 0.5909), (64, 0.96789):
            stripes = (np.abs((x + y * y // 200) % p - p // 2) * 240 // p + x // 16).astype(np.uint8)
            self.assertAlmostEqual(expected, blur.blurriness(stripes), 3)

    def test_the_server_answers_and_refuses_anything_but_jpeg(self):
        status, r = self.post(cv2.imencode(".jpg", PORTRAIT)[1].tobytes())
        self.assertEqual((200, 1), (status, len(r["faces"])))
        for bad in (b"hello", b"\xff\xd8garbage", cv2.imencode(".png", PORTRAIT)[1].tobytes()):
            self.assertEqual(422, self.post(bad)[0])
        with urllib.request.urlopen(self.url + "/bench", timeout=30) as r:
            self.assertEqual({"faces", "eyes"}, set(json.load(r)))


if __name__ == "__main__":
    unittest.main()
