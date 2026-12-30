import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../core/previews.dart';
import 'app.dart';
import 'widgets.dart';

/// A photo at 100%. The large version replaces the preview once loaded.
class ZoomView extends StatefulWidget {
  const ZoomView(
    this.photo, {
    super.key,
    required this.controller,
    this.startZoomed = false,
  });

  final Photo photo;

  /// Shared between panes, comparison zooms them all together.
  final TransformationController controller;
  final bool startZoomed;

  @override
  State<ZoomView> createState() => _ZoomViewState();
}

class _ZoomViewState extends State<ZoomView> {
  ui.Image? _full;
  Size _area = Size.zero;
  bool _placed = false;

  @override
  void initState() {
    super.initState();
    if (widget.startZoomed) {
      unawaited(_load());
    } else {
      widget.controller.addListener(_onZoom);
    }
  }

  // Reading a full-size image is slow: wait until someone zooms.
  void _onZoom() {
    if (widget.controller.value.getMaxScaleOnAxis() < 1.3) return;
    widget.controller.removeListener(_onZoom);
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final image = await App.read(context).previews.full(widget.photo);
      mounted ? setState(() => _full = image) : image.dispose();
    } catch (_) {
      // The preview stays: better than nothing when offline.
    }
  }

  void _place(BuildContext context) {
    if (_placed || !widget.startZoomed || _area.isEmpty) return;
    _placed = true;
    // One image pixel per screen pixel, centered.
    final photo = widget.photo;
    final long = [
      photo.width,
      photo.height,
      2048,
    ].reduce((a, b) => a > b ? a : b);
    final shown = _area.longestSide * MediaQuery.devicePixelRatioOf(context);
    final scale = (long / shown).clamp(1.5, 8.0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.controller.value = Matrix4.identity()
        ..translateByDouble(
          -_area.width * (scale - 1) / 2,
          -_area.height * (scale - 1) / 2,
          0,
          1,
        )
        ..scaleByDouble(scale, scale, 1, 1);
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onZoom);
    _full?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _area = box.biggest;
      _place(context);
      return InteractiveViewer(
        transformationController: widget.controller,
        maxScale: 10,
        child: SizedBox.fromSize(
          size: _area,
          child: _full == null
              ? PreviewImage(
                  widget.photo,
                  size: PreviewSize.screen,
                  fit: BoxFit.contain,
                )
              : RawImage(
                  image: _full,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                ),
        ),
      );
    },
  );
}
