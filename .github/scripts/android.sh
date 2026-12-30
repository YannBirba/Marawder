#!/bin/sh
# Runs journey_test.dart on a connected Android device, with photos "taken" by
# it. usage: android.sh SCREENSHOTS_FOLDER, from the folder of the app
set -eu
flags="--dart-define=SERVER=http://10.0.2.2:8080 --dart-define=EMAIL=test@example.com
  --dart-define=PASSWORD=journey-pass-1 --dart-define=SHOTS=pictures"
integration_test/make_card.sh /tmp/phone/Camera
adb push /tmp/phone/Camera /sdcard/DCIM/
adb shell content call --uri content://media --method scan_volume --arg external_primary
# Installed first, to grant what a person would accept on the screen.
# shellcheck disable=SC2086
flutter build apk --debug --target-platform android-x64 -t integration_test/journey_test.dart $flags
adb install -g build/app/outputs/flutter-apk/app-debug.apk
adb logcat -c
status=0
# shellcheck disable=SC2086
flutter test integration_test/journey_test.dart -d emulator-5554 $flags || status=$?
adb logcat -d -t 400 '*:W' > "$1/logcat.txt" || true
adb pull /sdcard/Pictures/Marawder "$1" || true
exit $status
