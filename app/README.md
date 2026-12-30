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
| `integration_test/` | The whole journey, against a real server |

Release builds for Android are signed with the key described in `android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`). Without this file they are signed with a debug key, which is fine for testing only: Android refuses to update an app signed with another key.
