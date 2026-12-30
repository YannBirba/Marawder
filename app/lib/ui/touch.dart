import 'dart:async';
import 'dart:io';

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
bool vibrates = true;

void feel(Feel what, [double force = 1]) {
  if (!vibrates || !Platform.isAndroid) return;
  unawaited(
    platformChannel
        .invokeMethod<void>('feel', {'what': what.name, 'force': force})
        .catchError((_) {}),
  );
}
