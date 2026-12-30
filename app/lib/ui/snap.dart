import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'touch.dart';

/// Where a list may come to rest, from the first to the last.
typedef Stops = List<double> Function(ScrollMetrics page);

double nearest(List<double> stops, double at) =>
    stops.reduce((a, b) => (a - at).abs() <= (b - at).abs() ? a : b);

/// A list that always comes to rest on something, never between two things.
class Snap extends ScrollPhysics {
  const Snap(this.stops, {super.parent});

  final Stops stops;

  @override
  Snap applyTo(ScrollPhysics? ancestor) =>
      Snap(stops, parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final free = super.createBallisticSimulation(position, velocity);
    final all = stops(position);
    if (position.outOfRange || all.isEmpty) return free;
    // Where the throw would have ended decides, and a throw always leaves.
    final thrown = velocity.abs() > 300;
    final rest = free == null || !thrown
        ? position.pixels
        : free.x(double.infinity);
    var to = nearest(all, rest);
    if (thrown && (to - position.pixels) * velocity <= 0) {
      to = velocity > 0
          ? all.firstWhere(
              (s) => s > position.pixels + 1,
              orElse: () => all.last,
            )
          : all.lastWhere(
              (s) => s < position.pixels - 1,
              orElse: () => all.first,
            );
    }
    final tolerance = toleranceFor(position);
    if ((to - position.pixels).abs() < tolerance.distance) return null;
    return ScrollSpringSimulation(
      SpringDescription.withDampingRatio(mass: 1, stiffness: 95),
      position.pixels,
      to,
      velocity,
      tolerance: tolerance,
    );
  }

  @override
  bool get allowImplicitScrolling => false;
}

/// A stronger notch each time another of the [stops] is nearer.
class Notches extends StatefulWidget {
  const Notches({super.key, required this.stops, required this.child});

  final Stops stops;
  final Widget child;

  @override
  State<Notches> createState() => _NotchesState();
}

class _NotchesState extends State<Notches> {
  double? _at;

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) {
          final stops = widget.stops(n.metrics);
          if (stops.isEmpty) return false;
          final at = nearest(stops, n.metrics.pixels);
          if (_at != null && _at != at) feel(Feel.armed);
          _at = at;
          return false;
        },
        child: widget.child,
      );
}

/// The whole app answers the finger: buttons that have no answer of their own,
/// notches along the lists, and their ends.
class Hand extends StatefulWidget {
  const Hand({super.key, required this.child});

  final Widget child;

  /// On what already answers by itself.
  static const answers = 'answers';

  @override
  State<Hand> createState() => _HandState();
}

class _HandState extends State<Hand> {
  static const _step = 88.0;

  final _clock = Stopwatch()..start();
  double? _notch;
  Offset? _down;
  bool _ended = false;

  bool _isButton(PointerEvent e) {
    final hit = HitTestResult();
    WidgetsBinding.instance.hitTestInView(hit, e.position, e.viewId);
    for (final entry in hit.path) {
      final target = entry.target;
      if (target is RenderMetaData && target.metaData == Hand.answers) {
        return false;
      }
      if (target is RenderSemanticsAnnotations &&
          target.properties.onTap != null) {
        return true;
      }
    }
    return false;
  }

  bool _scrolled(ScrollNotification n) {
    switch (n) {
      case ScrollStartNotification():
        _notch = null;
        _ended = false;
      case ScrollUpdateNotification():
        final notch = (n.metrics.pixels / _step).floorToDouble();
        // Fast, they would become a buzz.
        if (_notch != null &&
            notch != _notch &&
            _clock.elapsedMilliseconds > 45) {
          _clock.reset();
          feel(Feel.notch);
        }
        _notch = notch;
      case OverscrollNotification() when !_ended:
        _ended = true;
        feel(Feel.edge, math.min(n.velocity.abs() / 2000 + 0.5, 1));
      default:
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (e) => _down = _isButton(e) ? e.position : null,
    onPointerUp: (e) {
      if (_down case final down?
          when (e.position - down).distance < kTouchSlop) {
        feel(Feel.tick);
      }
      _down = null;
    },
    onPointerCancel: (_) => _down = null,
    child: NotificationListener<ScrollNotification>(
      onNotification: _scrolled,
      child: widget.child,
    ),
  );
}
