import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// How things move here: they leave quickly, and weigh something when they
/// arrive. One place, so that the whole app moves the same way.
abstract final class Ease {
  /// Something let go: fast, then a long glide.
  static const Curve out = Cubic(0.16, 1, 0.3, 1);

  /// Something that goes away on its own.
  static const Curve away = Cubic(0.5, 0, 0.9, 0.35);

  /// From one place to another, the hand slowing down before it puts it there.
  static const Curve move = Cubic(0.62, 0.02, 0.12, 1);

  /// Lands, gives a little, and stays.
  static const Curve settle = Spring(damping: 0.62, turns: 1.05);

  /// Soft wax, or a card held by one corner.
  static const Curve wobble = Spring(damping: 0.3, turns: 2.4);
}

/// A spring let go at 0 that comes to rest at 1.
class Spring extends Curve {
  const Spring({required this.damping, required this.turns});

  /// 0 never stops, 1 does not go past the end.
  final double damping, turns;

  @override
  double transformInternal(double t) {
    final w = turns * 2 * math.pi,
        d = damping * w / math.sqrt(1 - damping * damping);
    double at(double t) =>
        1 - math.exp(-d * t) * (math.cos(w * t) + d / w * math.sin(w * t));
    // What is left at the end is spread over the way.
    return at(t) + (1 - at(1)) * t;
  }
}
