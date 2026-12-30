#!/bin/sh
# Runs journey_test.dart and demo_test.dart on a connected Android device, with photos "taken" by
# it. usage: android.sh SCREENSHOTS_FOLDER, from the folder of the app
set -eu
flags="--dart-define=SERVER=http://10.0.2.2:8080 --dart-define=EMAIL=test@example.com
  --dart-define=PASSWORD=journey-pass-1 --dart-define=SHOTS=pictures"
integration_test/make_card.sh /tmp/phone/Camera
adb push /tmp/phone/Camera /sdcard/DCIM/
# Android 10 has no command to index a whole volume, only one file at a time.
if [ "$(adb shell getprop ro.build.version.sdk | tr -d '\r')" -lt 30 ]; then
  for file in /tmp/phone/Camera/*; do
    adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE \
      -d "file:///sdcard/DCIM/Camera/$(basename "$file")" < /dev/null > /dev/null
  done
else
  adb shell content call --uri content://media --method scan_volume --arg external_primary
fi
want=$(find /tmp/phone/Camera -type f | wc -l)
tries=0
while :; do
  found=$(adb shell content query --uri content://media/external/images/media --projection _display_name | grep -c IMG_0 || true)
  [ "$found" -eq "$want" ] && break
  tries=$((tries + 1))
  [ "$tries" -lt 60 ] || { echo "Android indexed $found photos out of $want"; exit 1; }
  sleep 1
done
# Installed first, to grant what a person would accept on the screen.
# shellcheck disable=SC2086
flutter build apk --debug --target-platform android-x64 -t integration_test/journey_test.dart $flags
adb install -g build/app/outputs/flutter-apk/app-debug.apk
adb logcat -c
# Written as it comes: nothing can be read from an emulator that has died.
adb logcat '*:W' flutter:I > "$1/logcat.txt" &
status=0
# Drawn by Skia. Impeller, which real phones use, kills the emulator: its software renderer
# reads outside of its memory, on a different screen for each version of Android.
# shellcheck disable=SC2086
flutter test --no-enable-impeller integration_test/journey_test.dart -d emulator-5554 $flags || status=$?
flutter test --no-enable-impeller integration_test/demo_test.dart -d emulator-5554 --dart-define=SHOTS=pictures || status=$?
# adb waits forever for a device that is gone.
timeout 60 adb pull /sdcard/Pictures/Marawder "$1" || true
timeout 10 adb kill-server || true
if [ "$status" -ne 0 ]; then
  echo '--- Last words of the phone'
  tail -n 80 "$1/logcat.txt"
  echo '--- Last words of the emulator'
  tail -n 30 "$1/emulator.txt"
fi
exit $status
