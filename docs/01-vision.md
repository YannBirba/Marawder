# Vision

## The problem

A photo shoot produces hundreds, sometimes thousands, of RAW files of 25 to 60 MB each. Sorting them today takes a computer, heavy software and time. On a phone it is close to impossible.

## The promise

Plug in your card, start sorting with your thumb right away, finish with the keyboard on a large screen. The upload runs in the meantime. Your sorting is the same everywhere.

## Who it is for

Amateur and professional photographers who host their own tools (NAS, mini PC, rented server). The project is open source and everyone installs their own server.

## Principles

1. **One photo, one gesture.** Keeping or rejecting a photo moves straight to the next one.
2. **Everything can be undone.** Rejecting never deletes a file. Deletion is a separate step, with a trash.
3. **AI suggests, people decide.** Every suggestion gives its reason: "blurry face", "eyes closed".
4. **Photos stay yours.** Readable folders and standard XMP files: everything remains usable without Revelio.
5. **You sort previews, not RAW files.** The app never waits for a 60 MB file to load.

## What v1 contains

| Area | Included |
|---|---|
| Platforms | Android, Windows, Linux |
| RAW formats | Everything LibRaw can read; Canon, Nikon, Sony and phone DNG tested on every release |
| Sources | SD card or camera over USB-C, phone RAW files, a folder on a computer |
| Sorting | Before, during or after upload. Swipe, keyboard, stars, colors, undo, grouped bursts, comparison of 2 to 4 photos |
| Editing | Exposure, white balance and crop, then JPEG export |
| AI | Quick check in the app, finer analysis on the server (optional) |
| Storage | Folders organized by Revelio, existing folders, or both |
| Outputs | XMP for Lightroom and others, clean-up, shared gallery, sending to Immich |
| Server | From a small server to a mini PC, with each heavy feature enabled according to performance |
| Web | Server administration and shared galleries; sorting stays in the apps |

## Not in v1

- **iOS and macOS.** They follow as soon as testers or hardware are available. The code stays compatible.
- Transfer over the camera's Wi-Fi: every brand has its own protocol.
- Replacing Lightroom or Immich. Editing is limited to three settings, for quick sharing.
- Sorting in the browser.
- Video.

## The sorting screen

| Action | Touch | Keyboard |
|---|---|---|
| Keep | Swipe right | `P` |
| Reject | Swipe left | `X` |
| Skip without deciding | Swipe up | `→` |
| Go back | Swipe down | `←` |
| Stars | Bar at the bottom of the screen | `0` to `5` |
| Color | Bar at the bottom of the screen | `6` to `9` |
| 100% zoom | Double tap | `Z` |
| Compare | Button inside a burst | `C` |
| Undo | Always-visible button | `Ctrl` or `Cmd` + `Z` |

`P`, `X` and the digits follow Lightroom habits.

Every kind of judgment is available at all times, with no mode to switch:

- **Keep and reject move to the next photo.** Stars and colors do not, so they can be combined before the final gesture.
- **Giving a star to an undecided photo keeps it.** Undo reverts both.
- On a phone, stars and colors fit on a single bar that can be hidden.

In a burst, picking the best photo offers to reject all the others at once.

**Target to measure:** the next photo appears in under 100 ms when its preview is already on the device.
