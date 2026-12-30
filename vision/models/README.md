# Models

| File | Source | License | Used for |
|---|---|---|---|
| `face_detection_yunet_2023mar.onnx` | [OpenCV Zoo, YuNet](https://github.com/opencv/opencv_zoo/tree/main/models/face_detection_yunet) | MIT | Finding faces, eyes and mouths |
| `open_closed_eye.onnx` | [Open Model Zoo, open-closed-eye-0001](https://github.com/openvinotoolkit/open_model_zoo/tree/master/models/public/open-closed-eye-0001) | Apache 2.0 | Telling open eyes from closed ones |

The eye model was trained on the [MRL Eye Dataset](http://mrl.cs.vsb.cz/eyedataset), made of infrared close-ups. Its authors report 95.84% accuracy on that dataset. Its accuracy on ordinary photos has not been measured yet.

`blur.json` was trained here, by `tools/train_blur.py`: 19 measures of the picture and 505 numbers. The photos come from the [CERTH Image Blur Dataset](https://mklab.iti.gr/results/certh-image-blur-dataset/) (E. Mavridaki, V. Mezaris, ICIP 2014) and are not part of this repository. On its 1,000 natural photos kept for evaluation, never seen in training:

| | Blurry photos found | Sharp photos called so |
|---|---|---|
| Before: one measure, threshold guessed | 19% | 0% |
| The same measure, threshold adjusted | 55% | 2.2% |
| This model, "blurry" | 58% | 2.7% |
| This model, "blurry" or "maybe blurry" | 72% | 5.3% |

These photos come mostly from compact cameras, where everything is sharp at once. A model trained on them alone finds more there (59% and 76%), but takes a sharp bird before soft water for a blurry photo. So many of the training photos are sharp subjects put before a soft background. Of the 24 photos of the app's demo, only the one blurred on purpose is called blurry, and one aurora may be.

What it misses is mostly blur one hardly sees at this size, and pictures of the dataset with a sharp date printed over them. Tried without doing better: measures at 2,048 pixels, larger networks, and the inner layers of MobileNetV3 (900,000 numbers).

The app has the same numbers in `app/lib/core/blur.dart`; a test on each side checks that both answer the same.
