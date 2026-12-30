import 'dart:math' as math;
import 'dart:typed_data';

/// Tells blurry photos from sharp ones: nineteen measures of the picture, and
/// a very small neural network trained on real photos. It runs on the device,
/// without a server. The same one runs in the Vision container; how it was
/// trained, and how well it does: vision/tools/train_blur.py.

/// From 0, sharp, to 1, blurry. [gray] is a picture of about 1024 on its long
/// side.
double blurriness(Uint8List gray, int width, int height) {
  final x = blurMeasures(gray, width, height);
  if (x == null) return 0;
  double sum(List<double> w, List<double> x) {
    var s = w[0];
    for (var i = 0; i < x.length; i++) {
      s += w[i + 1] * x[i];
    }
    return s;
  }

  final seen = [for (final w in _hidden) math.max(0.0, sum(w, x))];
  return 1 / (1 + math.exp(-sum(_out, seen)));
}

/// Surely blurry, and worth a second look.
const blurryAbove = 0.568;
const maybeBlurryAbove = 0.407;

const _tile = 64;

/// Null when the picture is too small to judge.
List<double>? blurMeasures(Uint8List gray, int width, int height) {
  final nx = width ~/ _tile, ny = height ~/ _tile, n = nx * ny;
  if (n == 0) return null;
  final full = Float32List(width * height);
  var total = 0.0, squares = 0.0;
  for (var i = 0; i < full.length; i++) {
    final v = gray[i].toDouble();
    full[i] = v;
    total += v;
    squares += v * v;
  }
  final mean = total / full.length;
  final spread = math.sqrt(math.max(0, squares / full.length - mean * mean));

  // Fine details, at full size, at half and at a quarter. What blur takes away
  // first is what only shows at full size.
  final detail = <Float64List>[];
  var (image, w, h, tile) = (full, width, height, _tile);
  for (var level = 0; level < 3; level++) {
    if (level > 0) (image, w, h, tile) = _half(image, w, h, tile);
    detail.add(_details(image, w, h, tile, nx, ny));
  }
  final logs = [
    for (final d in detail) [for (final v in d) math.log(v + 0.5)],
  ];
  final r0 = [for (var i = 0; i < n; i++) logs[0][i] - logs[1][i]];
  final r1 = [for (var i = 0; i < n; i++) logs[1][i] - logs[2][i]];

  // Slopes: when they all go the same way, the camera moved.
  final xx = Float64List(n), yy = Float64List(n), xy = Float64List(n);
  for (var y = 0; y < ny * _tile; y++) {
    for (var x = 0; x < nx * _tile; x++) {
      final i = y * width + x, t = (y ~/ _tile) * nx + x ~/ _tile;
      final gx = x == 0 || x == width - 1
          ? 0.0
          : (full[i + 1] - full[i - 1]) / 2;
      final gy = y == 0 || y == height - 1
          ? 0.0
          : (full[i + width] - full[i - width]) / 2;
      xx[t] += gx * gx;
      yy[t] += gy * gy;
      xy[t] += gx * gy;
    }
  }
  const area = _tile * _tile;
  final along = Float64List(n);
  for (var t = 0; t < n; t++) {
    xx[t] /= area;
    yy[t] /= area;
    xy[t] /= area;
    final d = xx[t] - yy[t];
    along[t] = math.sqrt(d * d + 4 * xy[t] * xy[t]) / (xx[t] + yy[t] + 1);
  }

  // A blurred background is normal: the sharpest tiles count apart.
  List<int> best(Float64List of, int count) => ([
    for (var i = 0; i < n; i++) i,
  ]..sort((a, b) => of[b].compareTo(of[a]))).take(math.max(1, count)).toList();
  final top = best(detail[0], n ~/ 20), mid = best(detail[1], n ~/ 5);
  double over(List<double> v, List<int> tiles) =>
      tiles.fold(0.0, (s, i) => s + v[i]) / tiles.length;
  double sum(Float64List v) => mid.fold(0.0, (s, i) => s + v[i]);
  final (a, b, c) = (sum(xx), sum(yy), sum(xy));
  List<double> of(List<double> v, List<int> tiles) => [
    for (final i in tiles) v[i],
  ];
  return [
    over(logs[0], top),
    over(logs[1], top),
    over(logs[2], top),
    over(r0, top),
    over(r1, top),
    over(r0, mid),
    over(r1, mid),
    _share(of(r0, mid), 0.9),
    _share(of(r1, mid), 0.9),
    _share(logs[0], 0.5),
    _share(logs[1], 0.5),
    _share(logs[0], 0.05),
    _share(logs[2], 0.5),
    over(along, top),
    over(along, mid),
    math.sqrt((a - b) * (a - b) + 4 * c * c) / (a + b + 1),
    logs[0].where((v) => v > math.log(60)).length / n,
    mean / 255,
    spread / 64,
  ];
}

(Float32List, int, int, int) _half(Float32List a, int w, int h, int tile) {
  final hw = w ~/ 2, hh = h ~/ 2, out = Float32List(hw * hh);
  for (var y = 0; y < hh; y++) {
    for (var x = 0; x < hw; x++) {
      final i = y * 2 * w + x * 2;
      out[y * hw + x] = (a[i] + a[i + 1] + a[i + w] + a[i + w + 1]) / 4;
    }
  }
  return (out, hw, hh, tile ~/ 2);
}

/// The mean square of the Laplacian in each tile.
Float64List _details(Float32List a, int w, int h, int tile, int nx, int ny) {
  final out = Float64List(nx * ny);
  for (var y = 1; y < math.min(ny * tile, h - 1); y++) {
    for (var x = 1; x < math.min(nx * tile, w - 1); x++) {
      final i = y * w + x;
      final l = a[i - 1] + a[i + 1] + a[i - w] + a[i + w] - 4 * a[i];
      out[(y ~/ tile) * nx + x ~/ tile] += l * l;
    }
  }
  for (var i = 0; i < out.length; i++) {
    out[i] /= tile * tile;
  }
  return out;
}

/// The value under which a share of the others lies.
double _share(List<double> values, double part) {
  final v = [...values]..sort();
  final at = part * (v.length - 1), i = at.floor();
  return i + 1 < v.length ? v[i] + (v[i + 1] - v[i]) * (at - i) : v[i];
}

/// For each neuron, what it adds, then the weight of each measure.
const _hidden = [
  [
    -0.43238,
    0.13194,
    0.11126,
    0.084997,
    -0.034863,
    0.22999,
    0.078111,
    0.089034,
    0.04667,
    0.020314,
    -0.02826,
    -0.031253,
    -0.038794,
    -0.011098,
    -0.10849,
    0.1853,
    -0.876,
    -0.19098,
    0.48321,
    -0.10939,
  ],
  [
    0.52623,
    -0.043539,
    -0.066343,
    -0.064058,
    0.20515,
    -0.042864,
    0.095076,
    -0.033069,
    0.07681,
    0.026296,
    0.048422,
    0.018823,
    0.064809,
    0.004503,
    -0.21195,
    -0.16743,
    -0.15712,
    0.19466,
    0.1638,
    0.016676,
  ],
  [
    0.99747,
    -0.097428,
    -0.091639,
    -0.074307,
    0.088965,
    -0.1598,
    0.04584,
    -0.039002,
    0.073777,
    0.013953,
    0.048881,
    0.01904,
    0.0605,
    -0.00019297,
    0.063897,
    -0.16933,
    0.29782,
    0.15263,
    0.4381,
    0.031555,
  ],
  [
    0.81865,
    -0.088154,
    -0.089797,
    -0.073705,
    0.12615,
    -0.14942,
    0.079479,
    -0.045427,
    0.10312,
    0.021124,
    0.056693,
    0.019098,
    0.073914,
    -0.001183,
    0.079758,
    -0.17097,
    0.23612,
    0.19797,
    0.39325,
    0.029977,
  ],
  [
    0.04795,
    -0.010837,
    -0.0041578,
    0.0016302,
    -0.029842,
    -0.043398,
    -0.016909,
    -0.0039113,
    -0.0072022,
    -0.0033556,
    0.0011672,
    0.002197,
    0.00070123,
    0.00060051,
    0.051034,
    -0.03179,
    0.095982,
    -0.0028304,
    -0.026627,
    -0.0023468,
  ],
  [
    0.45905,
    -0.084394,
    -0.036064,
    0.0067151,
    -0.20848,
    -0.32195,
    -0.12625,
    -0.036149,
    -0.059429,
    -0.031942,
    0.0049314,
    0.014912,
    -0.0001039,
    0.0030377,
    0.445,
    -0.15959,
    0.74924,
    -0.025539,
    -0.21506,
    0.016611,
  ],
  [
    0.69188,
    0.026826,
    0.022105,
    0.013972,
    -0.0028961,
    0.064624,
    0.090062,
    -0.022258,
    0.071785,
    -0.019637,
    -0.072061,
    -0.064255,
    -0.046026,
    -0.039135,
    0.016708,
    0.14153,
    0.0076871,
    -0.18089,
    0.07702,
    -0.084139,
  ],
  [
    0.838,
    0.030963,
    0.025703,
    0.014985,
    -0.0023575,
    0.077548,
    0.11074,
    -0.026964,
    0.087673,
    -0.023389,
    -0.086121,
    -0.076899,
    -0.055868,
    -0.046549,
    0.03424,
    0.16144,
    0.027248,
    -0.21734,
    0.059073,
    -0.094846,
  ],
  [
    -0.06535,
    0.049222,
    0.040588,
    0.030045,
    -0.008845,
    0.092752,
    0.027517,
    0.031106,
    0.013995,
    0.0076188,
    -0.011049,
    -0.01126,
    -0.014771,
    -0.0041343,
    -0.0095159,
    0.12399,
    -0.22343,
    -0.050106,
    0.17225,
    -0.016118,
  ],
  [
    -1.0003,
    0.11161,
    0.093061,
    0.070115,
    -0.024115,
    0.19865,
    0.05787,
    0.11914,
    0.040471,
    0.038888,
    0.0058654,
    -0.0081443,
    -0.0014191,
    -0.0025661,
    -0.0023289,
    0.2589,
    -0.65325,
    -0.12765,
    0.71109,
    -0.06273,
  ],
  [
    0.69499,
    -0.067568,
    -0.063607,
    -0.051566,
    0.062223,
    -0.1108,
    0.032917,
    -0.027222,
    0.053018,
    0.0099831,
    0.033738,
    0.012741,
    0.042138,
    -0.0005634,
    0.042174,
    -0.12432,
    0.20192,
    0.10444,
    0.31022,
    0.021005,
  ],
  [
    0.59391,
    -0.048921,
    -0.082294,
    -0.082918,
    0.27912,
    -0.022647,
    0.12234,
    -0.041248,
    0.091779,
    0.031743,
    0.061408,
    0.025527,
    0.082216,
    0.0095798,
    -0.31951,
    -0.20647,
    -0.22504,
    0.23565,
    0.24808,
    0.027288,
  ],
  [
    -0.02192,
    -3.6209e-15,
    -3.9606e-39,
    -1.1941e-13,
    8.435e-41,
    1.0251e-40,
    -6.8526e-42,
    -1.4261e-18,
    2.4064e-42,
    -1.1792e-34,
    -6.3383e-35,
    -6.9406e-42,
    -1.5161e-34,
    -3.5919e-36,
    -5.6462e-41,
    -9.5757e-27,
    -8.5667e-37,
    -5.0624e-41,
    5.5351e-27,
    4.2066e-15,
  ],
  [
    -2.0913,
    0.06956,
    0.056571,
    0.048258,
    -0.0045283,
    0.081574,
    -0.036979,
    0.04424,
    -0.044286,
    -0.0041624,
    0.073687,
    0.050281,
    0.055769,
    0.037544,
    -0.028086,
    0.3954,
    -0.44745,
    0.075931,
    0.51738,
    0.07076,
  ],
  [
    -0.055607,
    0.064926,
    0.053689,
    0.040032,
    -0.011612,
    0.1238,
    0.035802,
    0.043014,
    0.01859,
    0.011931,
    -0.013221,
    -0.013993,
    -0.01811,
    -0.0050263,
    -0.019032,
    0.15478,
    -0.29591,
    -0.061769,
    0.22498,
    -0.021459,
  ],
  [
    0.092354,
    -0.083161,
    -0.028863,
    0.015662,
    -0.24827,
    -0.33326,
    -0.1292,
    -0.0095255,
    -0.055125,
    -0.0083071,
    0.011396,
    0.017338,
    0.0066426,
    0.0027744,
    0.57818,
    -0.19271,
    0.8679,
    -0.0041421,
    -0.099153,
    0.0058657,
  ],
  [
    1.1011,
    -0.087405,
    -0.12003,
    -0.12271,
    0.36738,
    -0.081812,
    0.17767,
    -0.05057,
    0.14977,
    0.057635,
    0.086559,
    0.032779,
    0.11556,
    0.0052674,
    -0.34204,
    -0.35922,
    -0.23477,
    0.35125,
    0.26195,
    0.070006,
  ],
  [
    0.69157,
    -0.053713,
    -0.076065,
    -0.072177,
    0.21637,
    -0.057603,
    0.10698,
    -0.022432,
    0.093126,
    0.042227,
    0.052322,
    0.019763,
    0.069399,
    0.0020428,
    -0.17852,
    -0.23612,
    -0.11288,
    0.22278,
    0.13935,
    0.046227,
  ],
  [
    0.81352,
    -0.17533,
    -0.075208,
    0.014859,
    -0.43107,
    -0.67195,
    -0.24443,
    -0.068762,
    -0.11692,
    -0.061046,
    0.017778,
    0.031815,
    0.0080929,
    0.0050522,
    0.90997,
    -0.32863,
    1.5419,
    -0.035602,
    -0.46219,
    0.045883,
  ],
  [
    0.67499,
    0.024622,
    0.019861,
    0.012281,
    -0.0012666,
    0.062397,
    0.088555,
    -0.020995,
    0.070267,
    -0.018047,
    -0.068917,
    -0.061473,
    -0.044767,
    -0.037322,
    0.026609,
    0.13,
    0.023017,
    -0.17488,
    0.051639,
    -0.076138,
  ],
  [
    1.4384,
    0.082521,
    0.06324,
    0.048488,
    -0.016591,
    0.16855,
    0.20728,
    -0.037449,
    0.16683,
    -0.050513,
    -0.16373,
    -0.14644,
    -0.11869,
    -0.091746,
    -0.004757,
    0.34207,
    -0.01191,
    -0.43594,
    0.24931,
    -0.18771,
  ],
  [
    -1.3706,
    0.15572,
    0.1291,
    0.098028,
    -0.033395,
    0.27708,
    0.079562,
    0.16351,
    0.05745,
    0.056146,
    0.0075661,
    -0.01176,
    -0.0031602,
    -0.0036643,
    -0.023848,
    0.3372,
    -0.89874,
    -0.1742,
    0.98571,
    -0.086562,
  ],
  [
    -0.22596,
    1.0625e-09,
    2.8119e-15,
    -2.8281e-23,
    2.0013e-20,
    1.2993e-13,
    -8.1995e-11,
    -7.2073e-08,
    3.9745e-19,
    -5.3925e-09,
    4.5937e-15,
    -7.1135e-24,
    -2.9833e-30,
    3.1185e-20,
    7.2217e-12,
    4.3727e-13,
    5.351e-07,
    -3.419e-13,
    -3.9519e-39,
    -2.8831e-33,
  ],
  [
    -2.1498,
    0.073786,
    0.060056,
    0.050807,
    -0.0041669,
    0.087997,
    -0.033917,
    0.045654,
    -0.04058,
    -0.0030438,
    0.074271,
    0.050533,
    0.055356,
    0.037808,
    -0.0096492,
    0.43334,
    -0.44048,
    0.069664,
    0.52431,
    0.064016,
  ],
];
const _out = [
  -0.24007,
  -0.48951,
  0.3153,
  0.35038,
  0.3687,
  0.050263,
  0.37354,
  -0.26097,
  -0.31268,
  -0.17096,
  -0.40492,
  0.24502,
  0.40189,
  -1.5275e-08,
  -0.32521,
  -0.22516,
  0.40424,
  0.57856,
  0.35128,
  0.77791,
  -0.24952,
  -0.60614,
  -0.55905,
  -0.00037686,
  -0.32484,
];
