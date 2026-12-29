# Step 0 test app

A throwaway Android app for the first prototypes of the
[roadmap](../../docs/04-roadmap.md). It measures, on a real phone:

1. reading a card plugged in over USB-C;
2. extracting previews with [`raw_preview`](../../app/packages/raw_preview);
3. swiping through them without stutter.

Its interface is in French, for the person testing it.

```sh
flutter build apk --release --target-platform android-arm64
```

Run it in release mode: debug builds are far slower and measure nothing useful.
