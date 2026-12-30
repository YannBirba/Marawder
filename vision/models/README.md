# Models

| File | Source | License | Used for |
|---|---|---|---|
| `face_detection_yunet_2023mar.onnx` | [OpenCV Zoo, YuNet](https://github.com/opencv/opencv_zoo/tree/main/models/face_detection_yunet) | MIT | Finding faces, eyes and mouths |
| `open_closed_eye.onnx` | [Open Model Zoo, open-closed-eye-0001](https://github.com/openvinotoolkit/open_model_zoo/tree/master/models/public/open-closed-eye-0001) | Apache 2.0 | Telling open eyes from closed ones |

The eye model was trained on the [MRL Eye Dataset](http://mrl.cs.vsb.cz/eyedataset), made of infrared close-ups. Its authors report 95.84% accuracy on that dataset. Its accuracy on ordinary photos has not been measured yet.
