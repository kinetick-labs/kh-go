"""The OCR assets are local, pinned, and not silently replaced by a download."""

from __future__ import annotations

import hashlib
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "app" / "android" / "app" / "src" / "main" / "assets" / "ocr"
EXPECTED = {
    "ch_PP-OCRv4_det_mobile.onnx": "d2a7720d45a54257208b1e13e36a8479894cb74155a5efe29462512d42f49da9",
    "ch_PP-OCRv4_rec_mobile.onnx": "48fc40f24f6d2a207a2b1091d3437eb3cc3eb6b676dc3ef9c37384005483683b",
    "ppocr_keys_v1.txt": "28b2362ad4ab2dc38769aa72feb535e3a9ddb3fd2a7585a05920e6393b1dc7f7",
}


class OcrAssetsTest(unittest.TestCase):
    def test_models_are_pinned(self) -> None:
        for name, expected in EXPECTED.items():
            path = ASSETS / name
            self.assertTrue(path.is_file(), name)
            self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(), expected, name)

    def test_no_ml_kit_dependency_remains(self) -> None:
        gradle = (ROOT / "app" / "android" / "app" / "build.gradle.kts").read_text()
        self.assertNotIn("com.google.mlkit", gradle)
        self.assertNotIn("mlkitinitprovider", (ROOT / "app" / "android" / "app" / "src" / "main" / "AndroidManifest.xml").read_text())


if __name__ == "__main__":
    unittest.main()
