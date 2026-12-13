# On-device OCR models

KH Go ships the PP-OCRv4 mobile detector and recognizer, converted to ONNX by
RapidOCR. They live in `app/android/app/src/main/assets/ocr/` and are loaded by
`PaddleOcrSession` through the ONNX Runtime already bundled for speech.

| File | Source | SHA-256 |
|---|---|---|
| `ch_PP-OCRv4_det_mobile.onnx` | [RapidOCR PP-OCRv4 det](https://www.modelscope.cn/models/RapidAI/RapidOCR/resolve/v3.10.0/onnx/PP-OCRv4/det/ch_PP-OCRv4_det_mobile.onnx) | `d2a7720d45a54257208b1e13e36a8479894cb74155a5efe29462512d42f49da9` |
| `ch_PP-OCRv4_rec_mobile.onnx` | [RapidOCR PP-OCRv4 rec](https://www.modelscope.cn/models/RapidAI/RapidOCR/resolve/v3.10.0/onnx/PP-OCRv4/rec/ch_PP-OCRv4_rec_mobile.onnx) | `48fc40f24f6d2a207a2b1091d3437eb3cc3eb6b676dc3ef9c37384005483683b` |
| `ppocr_keys_v1.txt` | [PaddleOCR dictionary](https://www.modelscope.cn/models/RapidAI/RapidOCR/resolve/v3.10.0/paddle/PP-OCRv4/rec/ch_PP-OCRv4_rec_mobile/ppocr_keys_v1.txt) | `28b2362ad4ab2dc38769aa72feb535e3a9ddb3fd2a7585a05920e6393b1dc7f7` |

The detector uses dynamic input dimensions (`1×3×H×W`, H/W multiples of 32)
and the recognizer uses a dynamic width after resizing to 48 pixels high. The
dictionary has 6,625 entries including the CTC blank, the characters and the
trailing space.

## Licence

The upstream PP-OCRv4 weights are distributed by PaddleOCR under the Apache
License 2.0; RapidOCR's converted ONNX artifacts are redistributed under the
same terms. Copyright in the weights remains with Baidu and/or the respective
PaddleOCR rights holders. See `THIRD_PARTY_NOTICES.md` and the in-app open
source licences page.

No model is downloaded at runtime. The files are part of the APK and are
verified by `runtime/tests/test_khgo_ocr_assets.py`.
