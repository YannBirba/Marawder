# Roadmap

Every chosen feature is in v1. The order follows two rules: first remove whatever could sink the project, then keep a usable product at every step.

**Where it stands on 2026-12-30:** a ticked item is written and passes automated tests. A test goes through the whole app, from import to summary, on Linux and on emulated Android 10 and 15 phones. The "Done when" criteria ask for more, real devices and real use: none is validated yet.

### To try on real devices

- The whole app on an Android phone: card over USB-C, QR code, uploading with the screen off, smooth swiping
- The Windows app, which has only been compiled so far
- RAW files straight from the memory card of a recent camera, and HEIC files. Previews of 29 sample files are read on every change, among them Canon EOS R3 and R8 (CR3), Sony A7 IV (ARW) and a phone (DNG)
- The XMP files in Lightroom Classic and Capture One. darktable 4.6 and Immich 4.0.1 were tried and work
- A real 2-core, 2 GB machine, and an external library of real photos
- AI suggestions on more photos of recent cameras: blur was measured on 1,000 photos, most of them from compact cameras

### Measured with 50,000 photos

On 2026-12-30, with containers limited to 2 cores and 2 GB in total, and an external library of 50,001 small JPEG files (1200 × 800) on a read-only disk:

| Step | Result |
|---|---|
| First scan | 11 minutes |
| Scan with nothing new | Under 1 second |
| Previews and face analysis | About 2 photos per second, so one night, in the background |
| List of photos sent to a new device | 10 seconds |
| Memory of the server container | Under 300 MB |

Large files take longer: reducing a 24-megapixel JPEG takes about 0.8 seconds, against 0.2 for these.

## Step 0: remove the risks

Small throwaway prototypes, tested on real Android, Windows and Linux devices.

- [ ] Upload 200 RAW files in the background, screen off, on Android
- [ ] Read an SD card over USB-C on Android
- [ ] Gather CR2, CR3, NEF, ARW and phone DNG test files, with the right to publish them, starting with Canon
- [ ] Extract previews from 500 RAW files in the app with LibRaw, on Android, Windows and Linux, straight from a card. **Most important item:** sorting before upload and small servers depend on it
- [ ] Measure the server on several machines to set the thresholds: idle memory, developing a RAW file, analyzing a preview
- [ ] Swipe through 500 previews without stutter on a mid-range phone
- [ ] Read our XMP files back in Lightroom Classic, Capture One and darktable, including for a DNG
- [ ] Read a HEIC file on Android, Windows and Linux
- [x] Find a "closed eyes" model under a compatible license

**Done when:** each item is validated, or a fallback is recorded in the [decisions](05-decisions.md).

## Step 1: the core loop

- [x] Docker Compose, minimal web administration, first account, connecting a device by QR code or password
- [x] Reading a card, a folder and the phone's photo library, with previews in the app
- [x] Shoots suggested at import, with rename, merge and split
- [x] Managed library, uploading previews then RAW files
- [x] Choice between "send everything" and "kept photos only"
- [x] Sorting by swipe and keyboard, stars, colors, undo
- [x] Interface in English and French
- [x] Offline sorting and sync
- [x] "Card safe to format" and "Upload stuck" notifications
- [x] Nightly database backup, with a tested restore

**Done when:** a 500-photo shoot is sorted from the card, half on a phone and half on a computer, and reaches a 2-core, 2 GB server without loss.

## Step 2: the first outputs

- [x] Summary screen at the end of a shoot
- [x] XMP export
- [x] Trash, restore, deletion

**Done when:** the sorting shows up in Lightroom and darktable, and a photo moved to the trash is restored intact.

## Step 3: fast sorting

- [x] Grouped bursts
- [x] Comparison of 2 to 4 photos with synchronized zoom

**Done when:** a 20-photo burst is settled in a few gestures.

## Step 4: AI

- [x] Sharpness and exposure in the app
- [x] Vision container: faces, closed eyes, best photo in a burst
- [x] Performance test and one switch per feature
- [x] Reasons shown, and suggestions that can be turned off
- [x] "AI analysis finished" notification
- [x] Blur measured on annotated photos
- [ ] Annotated portraits, to measure closed eyes

**Done when:** the error rate is measured and published, and sorting works just as well without Vision.

## Step 5: the other storage options

- [x] External library, scanning, and files changed elsewhere
- [x] Sending to Immich

**Done when:** a library of 50,000 photos is indexed without a single file being modified.

## Step 6: editing

- [x] Exposure, white balance, crop
- [x] Immediate rendering in the app, development on the server, JPEG export
- [x] "Export ready" notification

**Done when:** the final JPEG is close enough to the in-app rendering not to surprise anyone, on a set of photos from several brands.

## Step 7: sharing and accounts

- [x] Shared gallery
- [x] Invitations and roles

**Done when:** a friend opens a gallery without an account and cannot reach anything else.

## Step 8: release

- [x] Installation, updates and backups documented
- [ ] Security review by someone who did not write the code. A first reading found no hole
- [x] Daily check for new versions, which can be turned off
- [ ] Windows and Linux packages, Google Play, Android APK
- [x] Documentation in English and French
- [ ] Testing by a few outside people

**Done when:** someone new to the project installs it alone from the documentation.

## After v1: iOS and macOS

- [ ] Build the app for iOS and macOS on every change, as soon as continuous integration allows it
- [ ] Redo the step 0 prototypes on iPhone and Mac
- [ ] macOS package and App Store

**Starts when:** an equipped tester or hardware is available, along with an Apple developer account.
