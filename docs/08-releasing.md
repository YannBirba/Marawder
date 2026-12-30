# Releasing a version

1. Set the version in `app/pubspec.yaml` (`0.1.0+1`: the number after `+` must grow each time) and in `server/config/marawder.php`, and merge.
2. Push a tag: `git tag v0.1.0 && git push origin v0.1.0`.
3. GitHub builds the server images for amd64 and arm64, the apps for Android, Windows and Linux, then prepares a **draft** release. Read it, then publish it.

## Once, before the first version

**The Android signing key.** Android only accepts an update signed with the same key. Losing it means everyone has to uninstall the app: keep two copies, away from the repository.

```
keytool -genkeypair -keystore marawder.jks -alias marawder -keyalg RSA -keysize 4096 -validity 10000
base64 -w0 marawder.jks
```

In the repository's settings, under "Secrets and variables", then "Actions", add `ANDROID_KEYSTORE_BASE64` with the text of the last command, and `ANDROID_KEYSTORE_PASSWORD`. Without them, the release stops.

**The images.** After the first tag, make the two packages `marawder-server` and `marawder-vision` public on GitHub.
