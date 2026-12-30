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
4. **Photos stay yours.** Readable folders and standard XMP files: everything remains usable without Marawder.
5. **You sort previews, not RAW files.** The app never waits for a 60 MB file to load.

## What v1 contains

| Area | Included |
|---|---|
| Platforms | Android, Windows, Linux |
| RAW formats | Everything LibRaw can read; Canon, Nikon, Sony and phone DNG tested on every release |
| Photos without RAW | JPEG and HEIC are sorted in the same way |
| Sources | SD card or camera over USB-C, phone RAW files, a folder on a computer |
| Sorting | Before, during or after upload. Swipe, keyboard, stars, colors, undo, grouped bursts, comparison of 2 to 4 photos |
| Editing | Exposure, white balance and crop, then JPEG export |
| AI | Quick check in the app, finer analysis on the server (optional) |
| Storage | Folders organized by Marawder, existing folders, or both |
| Outputs | XMP for Lightroom and others, clean-up, shared gallery, sending to Immich |
| Server | From a small server to a mini PC, with each heavy feature enabled according to performance |
| Web | Account, server administration and shared galleries; sorting stays in the apps |
| Notifications | Card safe to format, upload stuck, AI finished, export ready |
| Backups | Automatic nightly copy of the database; photos through the user's own tool |

## Not in v1

- **iOS and macOS.** They follow as soon as testers or hardware are available. The code stays compatible.
- Transfer over the camera's Wi-Fi: every brand has its own protocol.
- Replacing Lightroom or Immich. Editing is limited to three settings, for quick sharing.
- Sorting in the browser.
- Video.

## Importing: shoots suggested by the app

When a card is plugged in, the app splits the photos into shoots wherever there is a long pause between two shots. The user can rename, merge or split them before importing. The pause that starts a new shoot is adjustable, 3 hours by default.

## The sorting screen

| Action | Touch | Keyboard |
|---|---|---|
| Keep | Swipe right | `P` |
| Reject | Swipe left | `X` |
| Skip without deciding | Swipe up | `→` |
| Go back | Swipe down | `←` |
| Stars | Always there, between the two verdicts: tap, or slide over them | `0` to `5` |
| Color | Always there, under the stars | `6` to `9` |
| 100% zoom | Double tap | `Z` |
| Compare | Button inside a burst | `C` |
| Undo | Always-visible button | `Ctrl` or `Cmd` + `Z` |

`P`, `X` and the digits follow Lightroom habits.

Every kind of judgment is available at all times, with no mode to switch:

- **Keep and reject move to the next photo.** Stars and colors do not, so they can be combined before the final gesture.
- **Giving a star to an undecided photo keeps it.** Undo reverts both.
- **Everything lies under the thumb:** reject, stars, colors, keep, on one strip that never moves and never hides. A tap on the text above it shows the name and time of the photo.

In a burst, picking the best photo offers to reject all the others at once.

## Look and feel

A magical world: parchment, ink, and animations inspired by an old map that draws itself.

- **Home is a map.** Shoots are places joined by a trail; footprints show how far each one is sorted, and a wax seal closes the finished ones.
- **Every shoot has its own palette.** Two inks and a landscape (sea, stars, mountains, dunes, forest) are picked from the colors of its cover photo. Each one is a keepsake: a pile of prints in paper corners, a dated instant photo, a postcard with its stamp and envelope, or a print clipped to its negatives. The map comes to rest on a place, which spreads its pile.
- **Thumbnails are real prints.** Torn paper edge, lifted corners, light that follows the finger. Relief carries the decision: kept photos rise, rejected ones sink and fade to brown, a ribbon ties a burst together.
- **Judging is physical.** A drop of wax grows as the photo is dragged and takes the stamp when it has gone far enough; rejecting strikes the photo out in ink and turns it brown. A photo that is not thrown far enough springs back.
- **The hand feels it too.** Each gesture has its own vibration: the photo resists, the wax gives way, the pen strikes twice, a tap for each star, a notch at each place of a list. A setting turns them off.
- **One light for everything.** Wax, prints, negatives and buttons catch the same candle, and its reflections move when the phone is tilted. Each print has its own scratches and its own torn, folded or creased corner. The photo being judged has none of this.
- **Small sounds of paper, wax and pen,** made for the app. They follow the phone's silent mode, and a setting turns them off.
- **Everything is made of the same things.** Buttons are scraps of paper, menus unroll like scrolls, switches are wax, sliders are rulers. Titles are written by hand: no two letters stand quite alike.
- **One main action per screen,** always the one with the wax seal. The rest waits behind "details" or a menu.

- **Photos come first.** On the sorting screen, the area around the photo is plain dark ink, because a colored background distorts how exposure and tones are judged. Parchment is used for bars, home, import and summary screens.
- **Animations never slow sorting down.** The next photo is there at once and can be judged while the previous one flies away. They follow the device's "reduce motion" setting.
- **An original world.** Apart from the wink in the project's name, nothing is taken from the Harry Potter films or books: no images, characters, fonts or quotes.
- Text on parchment keeps a readable contrast (WCAG AA). A high contrast setting, on by itself when the device asks for it, goes further: plain background, larger and darker text, straight letters, no ornaments.

## The summary screen

At the end of a shoot, the app shows how many photos are kept, rejected and undecided, then offers the possible next steps: XMP, clean-up, editing, sharing, Immich. Nothing starts without confirmation.

The screen can also be opened before the end, for example to share the photos already kept.

## Speed

**Target to measure:** the next photo appears in under 100 ms when its preview is already on the device.
