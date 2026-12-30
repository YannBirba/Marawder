# Marawder app

Flutter app for Android, Windows and Linux. License: MIT.

```
flutter pub get
flutter run
flutter test
```

On Linux, building needs clang, CMake, Ninja and the GTK 3 development files.

| Folder | Content |
|---|---|
| `lib/core/store.dart` | Local database: every decision is written here first |
| `lib/core/engine.dart` | Reads the card, then exchanges with the server |
| `lib/core/fr.dart` | French interface; a test checks that nothing is missing |
| `lib/ui/` | Screens |
| `packages/raw_preview/` | Reads RAW previews with LibRaw, writes JPEG files |
| `assets/wax/`, `assets/sounds/` | Seals and sounds, made by `tool/seals.py` (with Blender) and `tool/sounds.py` |
| `assets/demo/` | Example photos of the demo, see below |
| `integration_test/` | The whole journey against a real server, and the demo without one |

The demo photos come from [NASA](https://images.nasa.gov), which generally claims no copyright on its images and does not endorse this project. They were made smaller, their dates and camera were changed, and `DEMO_05` was blurred on purpose. In order: KSC-07pd0769, KSC-2014-2923, KSC-2009-2846, KSC-2009-2847 (twice), KSC-2009-2850, KSC-2009-2851, KSC-2009-1988, KSC-04pd1258, KSC-20160325-PH-SWW01_0041, KSC-20220516-PH-JBS01_0081, iss030e102292, iss030e061267, iss030e114095, iss030e185321, iss030e177670, KSC-06pp2759, KSC-06pd2745, KSC-06pp2756, KSC-06pp2753, KSC-04pd1214, KSC-04pd1212, KSC-04pd1215, KSC-04pd1216.

Release builds for Android are signed with the key described in `android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`). Without this file they are signed with a debug key, which is fine for testing only: Android refuses to update an app signed with another key.
