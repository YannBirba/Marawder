import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/previews.dart';
import 'app.dart';
import 'ink.dart';
import 'prints.dart';
import 'paper.dart';
import 'penned.dart';
import 'sign.dart';

const starColors = {
  PhotoColor.red: Color(0xFFD9503F),
  PhotoColor.yellow: Color(0xFFE2B93B),
  PhotoColor.green: Color(0xFF5E9E4A),
  PhotoColor.blue: Color(0xFF4A7FC1),
  PhotoColor.purple: Color(0xFF8E63B5),
};

/// Width over height, a usual one until the photo was read.
double ratioOf(Photo p) =>
    p.width > 0 && p.height > 0 ? p.width / p.height : 1.5;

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
        // It develops, unless it was ready.
        frameBuilder: (context, child, frame, ready) => ready || still(context)
            ? child
            : TweenAnimationBuilder(
                tween: Tween(end: frame == null ? 0.0 : 1.0),
                duration: const Duration(milliseconds: 620),
                curve: Curves.easeOut,
                child: child,
                builder: (_, t, child) => t >= 1
                    ? child!
                    : Opacity(
                        opacity: (t * 2).clamp(0, 1),
                        child: ColorFiltered(
                          colorFilter: developed((t * 2 - 1).clamp(0, 1)),
                          child: child,
                        ),
                      ),
              ),
        errorBuilder: (_, _, _) =>
            Center(child: Sign(Signs.broken, color: soft)),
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
    await showNote<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Penned(title),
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
  return showNote<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Penned(title),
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
  if (error is! ApiException) return tr('That did not work. Try again.');
  return tr(switch (error.code) {
    'unreachable' => 'The server cannot be reached. Check your connection.',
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
    _ => 'That did not work. Try again.',
  });
}
