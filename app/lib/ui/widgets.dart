import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/previews.dart';
import 'app.dart';
import 'theme.dart';

const starColors = {
  PhotoColor.red: Color(0xFFD9503F),
  PhotoColor.yellow: Color(0xFFE2B93B),
  PhotoColor.green: Color(0xFF5E9E4A),
  PhotoColor.blue: Color(0xFF4A7FC1),
  PhotoColor.purple: Color(0xFF8E63B5),
};

/// A preview that shows up as soon as the device has it.
class PreviewImage extends StatefulWidget {
  const PreviewImage(
    this.photo, {
    super.key,
    this.size = PreviewSize.thumb,
    this.fit = BoxFit.cover,
  });

  final Photo photo;
  final PreviewSize size;
  final BoxFit fit;

  @override
  State<PreviewImage> createState() => _PreviewImageState();
}

class _PreviewImageState extends State<PreviewImage> {
  File? _file;
  bool _failed = false;
  int _load = 0;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(PreviewImage old) {
    super.didUpdateWidget(old);
    final changed = old.photo.id != widget.photo.id || old.size != widget.size;
    if (changed ||
        (_file == null &&
            (old.photo.localPreview != widget.photo.localPreview ||
                old.photo.hasRemotePreview != widget.photo.hasRemotePreview))) {
      _start();
    }
  }

  Future<void> _start() async {
    final load = ++_load;
    final previews = App.read(context).previews;
    _failed = false;
    // At once when it is on disk, so that the next photo never flickers.
    final ready = previews.file(widget.photo.id, widget.size);
    if (ready.existsSync()) {
      _file = ready;
      return;
    }
    final small = previews.file(widget.photo.id, PreviewSize.thumb);
    _file = small.existsSync() ? small : null;
    try {
      final file = widget.size == PreviewSize.thumb
          ? await previews.thumb(widget.photo)
          : await previews.screen(widget.photo);
      if (mounted && load == _load) setState(() => _file = file);
    } catch (_) {
      if (mounted && load == _load) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final soft = Theme.of(context).colorScheme.onSurfaceVariant;
    if (_file != null) {
      return Image.file(
        _file!,
        fit: widget.fit,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        semanticLabel: widget.photo.name,
        errorBuilder: (_, _, _) =>
            Center(child: Icon(Icons.broken_image_outlined, color: soft)),
      );
    }
    final waiting =
        widget.photo.sourceUri != null &&
        widget.photo.localPreview == LocalPreview.pending;
    if (!_failed) return const SizedBox.expand();
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Text(
          '${widget.photo.name}\n'
          '${waiting ? tr('Reading the card') : tr('No preview available')}',
          textAlign: TextAlign.center,
          style: TextStyle(color: soft),
        ),
      ),
    );
  }
}

/// Contour lines of an imaginary map. They draw themselves once, on opening.
class MapBackground extends StatefulWidget {
  const MapBackground({super.key, required this.child, this.seed = 3});

  final Widget child;
  final int seed;

  @override
  State<MapBackground> createState() => _MapBackgroundState();
}

class _MapBackgroundState extends State<MapBackground>
    with SingleTickerProviderStateMixin {
  late final _drawing = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_drawing.isAnimating || _drawing.isCompleted) return;
    MediaQuery.disableAnimationsOf(context)
        ? _drawing.value = 1
        : _drawing.forward();
  }

  @override
  void dispose() {
    _drawing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(
        child: CustomPaint(
          painter: _ContourPainter(
            CurvedAnimation(parent: _drawing, curve: Curves.easeOutCubic),
            widget.seed,
          ),
        ),
      ),
      widget.child,
    ],
  );
}

class _ContourPainter extends CustomPainter {
  _ContourPainter(this.progress, this.seed) : super(repaint: progress);

  final Animation<double> progress;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(seed);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Hue.line.withValues(alpha: 0.55);
    for (final (cx, cy, rings) in [
      (0.92, 0.12, 9),
      (0.02, 0.55, 8),
      (0.78, 0.92, 10),
    ]) {
      final phase = random.nextDouble() * 6;
      final bumps = 3 + random.nextInt(3);
      for (var ring = 1; ring <= rings; ring++) {
        final radius = 26.0 * ring + 5 * math.sin(ring + phase);
        final path = Path();
        for (var i = 0; i <= 90; i++) {
          final a = i / 90 * 2 * math.pi;
          final r =
              radius *
              (1 +
                  0.13 * math.sin(a * bumps + phase + ring * 0.22) +
                  0.06 * math.sin(a * 7 + phase * 2));
          final p = Offset(
            size.width * cx + r * 1.25 * math.cos(a),
            size.height * cy + r * math.sin(a),
          );
          i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
        final metric = path.computeMetrics().first;
        canvas.drawPath(
          metric.extractPath(0, metric.length * progress.value),
          line,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_ContourPainter old) => old.seed != seed;
}

/// Kept, rejected and undecided photos on one line.
class ProgressLine extends StatelessWidget {
  const ProgressLine(this.shoot, {super.key, this.height = 6});

  final Shoot shoot;
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    label: tr('{k} kept, {r} rejected, {u} undecided', {
      'k': shoot.kept,
      'r': shoot.rejected,
      'u': shoot.undecided,
    }),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (n, color) in [
              (shoot.kept, Hue.moss),
              (shoot.rejected, Hue.oxblood),
              (shoot.undecided, Hue.line),
            ])
              if (n > 0)
                Expanded(
                  flex: n,
                  child: ColoredBox(color: color),
                ),
          ],
        ),
      ),
    ),
  );
}

/// Width of a comfortable column on a large screen.
class Column720 extends StatelessWidget {
  const Column720({
    super.key,
    required this.child,
    this.width = 720,
    this.asBar = false,
  });

  final Widget child;
  final double width;

  /// As high as its content instead of all the room available.
  final bool asBar;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    heightFactor: asBar ? 1 : null,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: child,
    ),
  );
}

void say(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..clearSnackBars()
  ..showSnackBar(SnackBar(content: Text(text)));

Future<bool> confirm(
  BuildContext context,
  String title,
  String text,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

Future<String?> askText(
  BuildContext context,
  String title,
  String initial,
  String action,
) {
  final field = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: field,
        autofocus: true,
        maxLength: 200,
        onSubmitted: (v) => Navigator.pop(context, v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, field.text.trim()),
          child: Text(action),
        ),
      ],
    ),
  );
}

String errorText(Object error) {
  if (error is! ApiException) return tr('Something went wrong.');
  return tr(switch (error.code) {
    'unreachable' => 'The server cannot be reached.',
    'wrong_credentials' => 'Wrong email or password.',
    'code_invalid_or_expired' =>
      'This code was already used or has expired. Show a new one.',
    'https_needed' =>
      'Outside your home network, the address must start with https://',
    'not_marawder' ||
    'http_404' => 'There is no Marawder server at this address.',
    'not_a_marawder_code' => 'This is not a Marawder code.',
    'http_429' => 'Too many attempts. Wait a minute.',
    'role_too_low' => 'Your role in this library does not allow it.',
    'no_received_photo' => 'These photos have not reached the server yet.',
    'no_photo_to_share' => 'These photos have not reached the server yet.',
    'feature_disabled' => 'This feature is turned off on the server.',
    _ => 'Something went wrong.',
  });
}
