import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'extract.dart';
import 'measure.dart';

/// Full-screen swiping through the previews, measuring as it goes. Popping
/// returns the measurements as text.
class Viewer extends StatefulWidget {
  const Viewer(this.photos, {super.key});

  final List<Extracted> photos;

  @override
  State<Viewer> createState() => _ViewerState();
}

class _ViewerState extends State<Viewer> {
  final _pages = PageController();
  final _frames = <int>[];
  final _waits = <int>[];
  final _shown = <int>{0};
  Timer? _auto;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addTimingsCallback(_record);
    WidgetsBinding.instance.addPostFrameCallback((_) => _warmUp(0));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeTimingsCallback(_record);
    _auto?.cancel();
    _pages.dispose();
    super.dispose();
  }

  void _record(List<FrameTiming> timings) {
    // Build and raster run in parallel: the slower one sets the frame rate.
    for (final t in timings) {
      final build = t.buildDuration.inMicroseconds;
      final raster = t.rasterDuration.inMicroseconds;
      _frames.add(build > raster ? build : raster);
    }
  }

  /// The size the app would sort with.
  ImageProvider _image(int i) => ResizeImage(
    FileImage(File(widget.photos[i].path!)),
    width: 2048,
    height: 2048,
    policy: ResizeImagePolicy.fit,
  );

  void _warmUp(int i) {
    for (
      var next = i + 1;
      next <= i + 3 && next < widget.photos.length;
      next++
    ) {
      precacheImage(_image(next), context);
    }
  }

  void _onPage(int i) {
    setState(() => _index = i);
    _warmUp(i);
    if (!_shown.add(i)) return;
    // How long until the new photo can be drawn.
    final watch = Stopwatch()..start();
    final stream = _image(i).resolve(createLocalImageConfiguration(context));
    late final ImageStreamListener listener;
    listener = ImageStreamListener((image, _) {
      _waits.add(watch.elapsedMilliseconds);
      image.dispose();
      stream.removeListener(listener);
    }, onError: (_, _) => stream.removeListener(listener));
    stream.addListener(listener);
  }

  void _toggleAuto() {
    if (_auto != null) {
      _auto!.cancel();
      setState(() => _auto = null);
      return;
    }
    setState(() {
      _auto = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (_index >= widget.photos.length - 1) return _toggleAuto();
        _pages.nextPage(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      });
    });
  }

  String _report() {
    final refresh = View.of(context).display.refreshRate;
    final budget = 1000000 / (refresh > 0 ? refresh : 60);
    final slow = _frames.where((f) => f > budget).length;
    return 'Défilement : ${_shown.length} photos, écran ${refresh.round()} Hz\n'
        '  images lentes : $slow sur ${_frames.length} '
        '(${(100 * slow / (_frames.isEmpty ? 1 : _frames.length)).toStringAsFixed(1)} %)\n'
        '  attente de la photo suivante : médiane ${percentile(_waits, .5)} ms, '
        '95 % sous ${percentile(_waits, .95)} ms';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_report());
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF111111),
        appBar: AppBar(
          title: Text('${_index + 1} / ${widget.photos.length}'),
          actions: [
            IconButton(
              tooltip: 'Défilement automatique',
              icon: Icon(_auto == null ? Icons.play_arrow : Icons.pause),
              onPressed: _toggleAuto,
            ),
          ],
        ),
        body: PageView.builder(
          controller: _pages,
          onPageChanged: _onPage,
          itemCount: widget.photos.length,
          itemBuilder: (context, i) => RotatedBox(
            quarterTurns: widget.photos[i].rotation ~/ 90,
            child: Image(
              image: _image(i),
              fit: BoxFit.contain,
              gaplessPlayback: true,
              errorBuilder: (_, error, _) => Center(child: Text('$error')),
            ),
          ),
        ),
      ),
    );
  }
}
