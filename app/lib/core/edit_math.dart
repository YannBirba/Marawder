import 'dart:math' as math;

/// The three settings of a photo. The computation is described once, in
/// server/app/Services/Developer.php; keep the shader, this file and it in step.
class EditSettings {
  const EditSettings({
    this.exposure = 0,
    this.temperature = 0,
    this.tint = 0,
    this.cropX = 0,
    this.cropY = 0,
    this.cropW = 1,
    this.cropH = 1,
    this.angle = 0,
  });

  factory EditSettings.fromJson(Map<String, dynamic> json) {
    double read(String key, double other) =>
        (json[key] as num?)?.toDouble() ?? other;
    return EditSettings(
      exposure: read('exposure', 0),
      temperature: read('temperature', 0),
      tint: read('tint', 0),
      cropX: read('crop_x', 0),
      cropY: read('crop_y', 0),
      cropW: read('crop_w', 1),
      cropH: read('crop_h', 1),
      angle: read('angle', 0),
    );
  }

  static const none = EditSettings();

  /// Stops, from -5 to 5.
  final double exposure;

  /// From -100 to 100, relative to the camera's own white balance.
  final double temperature, tint;

  /// Fractions of the image, after straightening.
  final double cropX, cropY, cropW, cropH;

  /// Degrees, clockwise, from -45 to 45.
  final double angle;

  /// Rounded like the server's columns, so that every device agrees.
  Map<String, dynamic> toJson() => {
    'exposure': _round(exposure, 2),
    'temperature': temperature.round(),
    'tint': tint.round(),
    'crop_x': _round(cropX, 5),
    'crop_y': _round(cropY, 5),
    'crop_w': _round(cropW, 5),
    'crop_h': _round(cropH, 5),
    'angle': _round(angle, 2),
  };

  static double _round(double v, int digits) =>
      double.parse(v.toStringAsFixed(digits));

  EditSettings copyWith({
    double? exposure,
    double? temperature,
    double? tint,
    double? cropX,
    double? cropY,
    double? cropW,
    double? cropH,
    double? angle,
  }) => EditSettings(
    exposure: exposure ?? this.exposure,
    temperature: temperature ?? this.temperature,
    tint: tint ?? this.tint,
    cropX: cropX ?? this.cropX,
    cropY: cropY ?? this.cropY,
    cropW: cropW ?? this.cropW,
    cropH: cropH ?? this.cropH,
    angle: angle ?? this.angle,
  );

  bool get isNone => toJson().toString() == none.toJson().toString();

  /// Multipliers in linear light for red, green and blue.
  (double, double, double) get gains {
    final e = math.pow(2, exposure).toDouble();
    return (
      e * math.pow(2, temperature / 200),
      e * math.pow(2, -tint / 300),
      e * math.pow(2, -temperature / 200),
    );
  }

  /// Enlargement that hides the corners left empty by the rotation.
  double fillScale(double width, double height) {
    final a = angle.abs() * math.pi / 180;
    return math.cos(a) + math.max(width / height, height / width) * math.sin(a);
  }
}
