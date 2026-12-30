import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import '../core/source.dart';

/// What the hand feels. Each gesture has its own answer, played by the motor of
/// the phone: see `feel` in MainActivity.kt.
enum Feel {
  /// A finger lands on something.
  tick,

  /// A list, a slider or a wheel passes a notch.
  notch,

  /// A list goes no further.
  edge,

  /// A photo resists, more and more.
  pull,

  /// Letting go now would decide.
  armed,

  /// Letting go would decide nothing any more.
  eased,

  /// Wax gives way under the stamp.
  stamp,

  /// Two strokes of a pen.
  strike,

  /// As many taps as stars.
  stars,
  undo,

  /// The three panels of the map.
  unfold,

  /// The end of the trail.
  arrive,
}

/// Turned off in the settings.
bool vibrates = true, sounds = true;

/// Two taps never sound the same.
final _chance = math.Random();

void feel(Feel what, [double force = 1]) {
  if (!Platform.isAndroid) return;
  if (vibrates) _ask('feel', {'what': what.name, 'force': force});
  final (String? name, double pitch) = switch (what) {
    Feel.tick => ('tick', 1),
    Feel.stamp => ('stamp', 1),
    Feel.strike => ('strike', 1),
    Feel.stars => ('star', 0.8 + 0.1 * force),
    Feel.undo => ('undo', 1),
    Feel.unfold => ('unfold', 1),
    Feel.arrive => ('arrive', 1),
    // A list that ticks at each notch would soon be too much.
    _ => (null, 1),
  };
  if (name != null) hear(name, pitch);
}

/// A small sound of paper, wax or pen: see tool/sounds.py.
void hear(String name, [double pitch = 1]) {
  if (!sounds || !Platform.isAndroid) return;
  _ask('sound', {
    'name': name,
    'rate': pitch * (0.95 + 0.1 * _chance.nextDouble()),
  });
}

void _ask(String method, Map<String, Object> what) => unawaited(
  platformChannel.invokeMethod<void>(method, what).catchError((_) {}),
);
