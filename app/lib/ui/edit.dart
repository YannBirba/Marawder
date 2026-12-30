import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/edit_math.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'app.dart';
import 'theme.dart';
import 'touch.dart';
import 'widgets.dart';

/// Exposure, white balance and crop, shown at once on the preview.
class EditScreen extends StatefulWidget {
  const EditScreen(this.photo, {super.key});

  final Photo photo;

  @override
  State<EditScreen> createState() => _EditScreenState();
}

class _EditScreenState extends State<EditScreen> {
  static final Future<ui.FragmentProgram> _program =
      ui.FragmentProgram.fromAsset('shaders/edit.frag');
  ui.FragmentShader? _shader;
  ui.Image? _image;
  bool _failed = false, _cropping = false;
  late EditSettings _edit = widget.photo.edit;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final file = await App.read(context).previews.screen(widget.photo);
      final codec = await ui.instantiateImageCodec(await file.readAsBytes());
      final image = (await codec.getNextFrame()).image;
      final shader = (await _program).fragmentShader();
      if (!mounted) return image.dispose();
      setState(() {
        _image = image;
        _shader = shader;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    _shader?.dispose();
    super.dispose();
  }

  void _save() {
    final app = App.read(context);
    app.store.setEdit(widget.photo.id, _edit);
    app.engine.wake();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: nightTheme(),
    child: Builder(
      builder: (context) => Scaffold(
        appBar: AppBar(
          title: Text(tr('Edit')),
          actions: [
            TextButton(
              onPressed: _edit.isNone
                  ? null
                  : () => setState(() => _edit = EditSettings.none),
              child: Text(tr('Reset')),
            ),
            TextButton(
              onPressed: _image == null ? null : _save,
              child: Text(tr('Save')),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Center(child: _view()),
                ),
              ),
              Column720(width: 620, child: _controls(context)),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _view() {
    if (_failed) return Text(tr('No preview available'));
    final image = _image, shader = _shader;
    if (image == null || shader == null) return const SizedBox();
    final shown = _cropping
        ? _edit.copyWith(cropX: 0, cropY: 0, cropW: 1, cropH: 1)
        : _edit;
    return AspectRatio(
      aspectRatio: image.width * shown.cropW / (image.height * shown.cropH),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(painter: _EditPainter(shader, image, shown)),
          if (_cropping)
            _CropFrame(_edit, onChanged: (e) => setState(() => _edit = e)),
        ],
      ),
    );
  }

  Widget _controls(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: false, label: Text(tr('Light and color'))),
            ButtonSegment(value: true, label: Text(tr('Crop'))),
          ],
          selected: {_cropping},
          onSelectionChanged: (s) => setState(() => _cropping = s.first),
        ),
        const SizedBox(height: 6),
        if (_cropping) ...[
          _slider(tr('Straighten'), _edit.angle, 15, '°', (v) {
            _edit = _edit.copyWith(angle: v);
          }),
          FittedBox(
            child: Row(
              children: [
                for (final (label, ratio) in [
                  (tr('Original'), null),
                  ('1:1', 1.0),
                  ('4:5', 0.8),
                  ('3:2', 1.5),
                  ('16:9', 16 / 9),
                ])
                  TextButton(
                    onPressed: () => setState(() => _setRatio(ratio)),
                    child: Text(label),
                  ),
              ],
            ),
          ),
        ] else ...[
          _slider(tr('Exposure'), _edit.exposure, 3, '', (v) {
            _edit = _edit.copyWith(exposure: v);
          }),
          _slider(tr('Temperature'), _edit.temperature, 100, '', (v) {
            _edit = _edit.copyWith(temperature: v);
          }),
          _slider(tr('Tint'), _edit.tint, 100, '', (v) {
            _edit = _edit.copyWith(tint: v);
          }),
        ],
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            tr(
              'Your RAW file stays untouched. The exported JPEG may differ slightly.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Hue.nightSoft),
          ),
        ),
      ],
    ),
  );

  void _setRatio(double? ratio) {
    if (ratio == null) {
      _edit = _edit.copyWith(cropX: 0, cropY: 0, cropW: 1, cropH: 1);
      return;
    }
    final own = _image!.width / _image!.height;
    // Portrait photos get the portrait version of a ratio.
    final wanted = own < 1 && ratio > 1 ? 1 / ratio : ratio;
    final w = math.min(1.0, wanted / own), h = math.min(1.0, own / wanted);
    _edit = _edit.copyWith(
      cropX: (1 - w) / 2,
      cropY: (1 - h) / 2,
      cropW: w,
      cropH: h,
    );
  }

  Widget _slider(
    String label,
    double value,
    double range,
    String unit,
    void Function(double) set,
  ) {
    final digits = range <= 15 ? 1 : 0;
    return Row(
      children: [
        SizedBox(width: 104, child: Text(label)),
        Expanded(
          child: GestureDetector(
            onDoubleTap: () => setState(() => set(0)),
            child: Slider(
              value: value.clamp(-range, range),
              min: -range,
              max: range,
              semanticFormatterCallback: (v) => v.toStringAsFixed(digits),
              onChanged: (v) {
                // Twenty notches, and a stronger one in the middle.
                final before = (value / range * 10).round();
                final now = (v / range * 10).round();
                if (now != before) feel(now == 0 ? Feel.armed : Feel.notch);
                setState(
                  () => set(double.parse(v.toStringAsFixed(digits + 1))),
                );
              },
            ),
          ),
        ),
        SizedBox(
          width: 52,
          child: Text(
            '${value > 0 ? '+' : ''}${value.toStringAsFixed(digits)}$unit',
            textAlign: TextAlign.end,
            style: const TextStyle(
              fontFeatures: [ui.FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _EditPainter extends CustomPainter {
  _EditPainter(this.shader, this.image, this.edit);

  final ui.FragmentShader shader;
  final ui.Image image;
  final EditSettings edit;

  @override
  void paint(Canvas canvas, Size size) =>
      paintEdited(canvas, size, shader, image, edit);

  @override
  bool shouldRepaint(_EditPainter old) =>
      old.edit != edit || old.image != image;
}

void paintEdited(
  Canvas canvas,
  Size size,
  ui.FragmentShader shader,
  ui.Image image,
  EditSettings edit,
) {
  final w = image.width.toDouble(), h = image.height.toDouble();
  final (r, g, b) = edit.gains;
  final values = [
    size.width, size.height, //
    r, g, b,
    edit.angle * math.pi / 180,
    edit.fillScale(w, h),
    edit.cropX, edit.cropY, edit.cropW, edit.cropH,
    w, h,
  ];
  for (final (i, v) in values.indexed) {
    shader.setFloat(i, v);
  }
  shader.setImageSampler(0, image, filterQuality: FilterQuality.medium);
  canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
}

/// Drag the corners to resize, the middle to move.
class _CropFrame extends StatelessWidget {
  const _CropFrame(this.edit, {required this.onChanged});

  final EditSettings edit;
  final ValueChanged<EditSettings> onChanged;

  static const _min = 0.08;

  void _corner(Offset delta, bool left, bool top) {
    var x0 = edit.cropX, y0 = edit.cropY;
    var x1 = x0 + edit.cropW, y1 = y0 + edit.cropH;
    left
        ? x0 = (x0 + delta.dx).clamp(0.0, x1 - _min)
        : x1 = (x1 + delta.dx).clamp(x0 + _min, 1.0);
    top
        ? y0 = (y0 + delta.dy).clamp(0.0, y1 - _min)
        : y1 = (y1 + delta.dy).clamp(y0 + _min, 1.0);
    onChanged(
      edit.copyWith(cropX: x0, cropY: y0, cropW: x1 - x0, cropH: y1 - y0),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = box.maxWidth, h = box.maxHeight;
      Offset part(DragUpdateDetails d) =>
          Offset(d.delta.dx / w, d.delta.dy / h);
      final rect = Rect.fromLTWH(
        edit.cropX * w,
        edit.cropY * h,
        edit.cropW * w,
        edit.cropH * h,
      );
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: CustomPaint(painter: _FramePainter(rect))),
          Positioned.fromRect(
            rect: rect,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (d) => onChanged(
                edit.copyWith(
                  cropX: (edit.cropX + part(d).dx).clamp(0.0, 1 - edit.cropW),
                  cropY: (edit.cropY + part(d).dy).clamp(0.0, 1 - edit.cropH),
                ),
              ),
            ),
          ),
          for (final left in [true, false])
            for (final top in [true, false])
              Positioned(
                left: (left ? rect.left : rect.right) - 24,
                top: (top ? rect.top : rect.bottom) - 24,
                width: 48,
                height: 48,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (d) => _corner(part(d), left, top),
                  child: Center(
                    child: Container(
                      width: 14,
                      height: 14,
                      color: Hue.nightText,
                    ),
                  ),
                ),
              ),
        ],
      );
    },
  );
}

class _FramePainter extends CustomPainter {
  const _FramePainter(this.rect);

  final Rect rect;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRect(rect),
      Paint()..color = const Color(0x99000000),
    );
    final line = Paint()
      ..color = Hue.nightText
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRect(rect, line);
    line
      ..strokeWidth = 0.6
      ..color = Hue.nightText.withValues(alpha: 0.6);
    for (var i = 1; i < 3; i++) {
      final x = rect.left + rect.width * i / 3;
      final y = rect.top + rect.height * i / 3;
      canvas
        ..drawLine(Offset(x, rect.top), Offset(x, rect.bottom), line)
        ..drawLine(Offset(rect.left, y), Offset(rect.right, y), line);
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.rect != rect;
}
