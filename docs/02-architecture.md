# Architecture

## Overview

```
 Flutter app (Android, Windows, Linux; iOS and macOS later)
   local SQLite database, previews, LibRaw
        │ HTTPS
        ▼
 Laravel server ────────── PostgreSQL
   API, administration,      data + job queue
   shared galleries
        │
        ├── Laravel worker: metadata, previews, XMP, editing, exports
        │
        ├── Vision (Python, optional): preview analysis
        │
        └── Disk: originals, XMP, previews
```

Everything installs from a single Docker Compose file. Without the Vision container, the rest works normally.

**Target load:** 1 to 10 users, shoots of 500 to 3,000 photos, or 12 to 180 GB per shoot. The bottleneck is disk and network throughput, not the number of requests.

## Technical choices

| Part | Choice | Reason |
|---|---|---|
| App | Flutter | One codebase for all 5 platforms, smooth gestures and images |
| Server | Laravel | Project owner's choice: API, job queues and accounts are built in |
| Database | PostgreSQL | Strong constraints and concurrent writes from workers |
| Job queue | Laravel's database driver | Avoids Redis; more than enough for this load |
| RAW reading | LibRaw | Embedded previews and decoding, under LGPL 2.1 or CDDL 1.0 |
| JPEG in the app | Flutter's decoder, stb_image_write to encode | Nothing more to build on each platform |
| Metadata and XMP | ExifTool | Updates an existing XMP file without losing the other fields |
| Image analysis | Python and OpenCV, which also runs the models | Mature tools; isolated container with no database access |

## Features and hardware

The goal is to run on the smallest hardware possible: 2 64-bit cores (x86-64 or ARM64) and 2 GB of memory. Light features work everywhere. Each heavy feature has its own test and its own switch.

**Always on:** upload, sorting, bursts, comparison, XMP, trash, galleries, Immich, in-app AI.

**Tested one by one** (the thresholds are first estimates):

| Feature | What the test measures | Recommended if |
|---|---|---|
| Editing and JPEG export | Developing a reference RAW file | Under 20 s, with enough memory |
| Face analysis | Analyzing one preview | Under 2 s |
| Closed eyes, best photo in a burst | Analyzing one face | Under 1 s, and face analysis is on |
| Parallel jobs | Free cores and memory | Computed number, at least 1 |

For an external library, the test blocks nothing: it estimates how long the first indexing will take.

Each switch has three positions:

| Position | Effect |
|---|---|
| Automatic (default) | Follows the test result |
| On | Forced, with the measured time shown |
| Off | Disabled, even if the machine is fast enough |

- The test runs on first start, and on demand after a hardware change.
- A disabled feature stays visible in the app, with the reason.
- Forcing a feature must not bring down the rest: heavy jobs have a memory limit and run after upload and sorting.

A small server is realistic because the app prepares the previews itself. The server only computes them for external libraries.

## Web pages

Pages served by Laravel. None of them offers sorting.

**My account**, for every user: password, connected devices, QR code to add a device.

**Administration**, for administrators only:

- First installation and creation of the administrator account
- Accounts and invitations
- Libraries and their write permissions
- Feature switches and performance test
- Server status: disk space, pending jobs, last backup, failures with a "Retry" button

## Connecting a device

- **Phone:** scan the QR code shown on the "My account" page. It is read on the device, without Google Play services. It holds the server address and a code that works once and expires after 5 minutes. The app trades it for its own token.
- **Computer:** enter the server address, email and password.
- An invitation is a link that opens "My account": the person picks a password, then connects their devices.
- Repeated failed attempts are slowed down, for passwords and codes alike.

## Uploading photos

1. The app reads the files, extracts their previews and computes their SHA-256 hash. **Sorting can start.**
2. It announces the photos to the server, which answers with the ones it already has.
3. It sends the lightweight previews first. Other devices can then sort too.
4. It then sends the RAW files, each in **a single request**, several in parallel.
5. The server checks the hash, then moves the file to its final location in one step.

**What should be sent?** This is a setting that can be changed for each import:

| Mode | Behavior |
|---|---|
| Send everything (default) | RAW files leave right away, rejected ones included |
| Kept photos only | A RAW file leaves once the photo is kept; rejected ones stay on the card |

In the second mode, a rejected or undecided photo **exists only on the card**. The app therefore shows how many there are at the end, and warns against formatting the card too early. Marawder never deletes anything from a card.

**Why not chunked upload (tus)?** A RAW file is 25 to 60 MB: a dropped connection loses at worst one file per upload in progress, not the whole shoot. Later, on iOS, a chunked upload could also pause when the app goes to the background ([one developer's report](https://github.com/tus/TUSKit/issues/193)). Resuming therefore happens at batch level.

**Background upload:** the app sends the files itself, reading them straight from the card. On Android, a permanent notification lets it go on with the screen off; Android 15 limits this to six hours a day, and closing the app stops it. Every step is written to the local database, so the app resumes where it stopped. The [background_downloader](https://pub.dev/documentation/background_downloader/latest/) package first considered would have needed a copy of each file.

**SD card on a phone:** once unplugged, a card can no longer be read. The app therefore offers two modes and shows the space needed:
- **Direct:** the card stays plugged in until the end.
- **Copy first:** copy to the phone, then upload in the background.

## Photo formats

The app accepts everything LibRaw can read. Five formats are **guaranteed**, meaning tested on every release with real files: CR2, CR3, NEF, ARW and phone DNG. Other brands work without a guarantee, and join the list once someone provides test files.

- A phone DNG may contain a preview that is too small, or none at all. The app must then decode the RAW file, which is slower.
- "High efficiency" NEF files from recent Nikon cameras need checking: the preview may be readable even if the RAW data is not.

**Photos without a RAW file** (JPEG or HEIC) follow the same path: sorting, bursts, upload, editing and sharing. A JPEG recorded together with a RAW file is not sorted separately. HEIC support varies between Android, Windows and Linux and is to be checked in step 0.

## Previews

| Size | Use |
|---|---|
| About 400 px | Grid |
| About 2,048 px | Full-screen sorting |
| Full size | 100% zoom, loaded on demand |

The app, or the server for an external library, uses the JPEG embedded in the RAW file. If it is missing or too small, LibRaw decodes the file. The app loads the next 20 photos ahead of time.

## Offline sorting and sync

- Each decision is saved on the device, then sent as soon as possible.
- The app asks the server for "everything that changed since my last version".
- If two devices decided on the same photo, the most recent decision wins. A time set in the future is brought back to the server's time.

This simple rule is acceptable because no decision ever deletes a file.

## AI

| Where | What | When |
|---|---|---|
| App | Blur, with a very small neural network; exposure, by simple computation | As soon as the card is read |
| Server, if the feature is on | Faces, face sharpness, closed eyes, best photo in a burst | When previews arrive, in the background |

- If both results exist, the server's is shown.
- A suggestion never changes a decision.
- Each result keeps the model version, so the analysis can be run again after an update.
- Blur: 19 measures of the preview and a network of 505 numbers, trained for this project. It says "blurry" when it is sure, and "maybe blurry" when a second look is worth it. What it finds and misses is [measured](../vision/models/README.md). The app and the server have the same one.
- Face detection: [YuNet](https://huggingface.co/opencv/face_detection_yunet), a small MIT-licensed model that runs on the CPU.
- Closed eyes: [open-closed-eye-0001](https://github.com/openvinotoolkit/open_model_zoo/tree/master/models/public/open-closed-eye-0001), a very small Apache 2.0 model. It has only been checked on three faces so far.

Photos never leave the user's own server to be analyzed.

## Editing

Three settings: exposure, white balance, crop (with straightening).

- The RAW file is never modified. Settings are stored separately and can be reverted.
- The app shows an approximate, immediate rendering on the preview.
- The server develops the RAW file with LibRaw for JPEG export, one photo at a time. The RAW file must therefore have been uploaded.
- The final result may differ slightly from the approximate rendering. Galleries show the preview with the edits applied; the exported JPEG can be saved on the device.
- Settings are not written to XMP: each program interprets them in its own way.

## Storage

The four options requested come down to two kinds of library and one output. A server can have several libraries, so "both" needs nothing extra.

| Option | In Marawder |
|---|---|
| Organized folders | **Managed** library: `2026/2026-12-29 Wedding/IMG_1234.CR3` |
| Existing folders | **External** library: indexed in place, never reorganized |
| Both | One library of each kind |
| Immich | An **output**: kept photos are sent to Immich |

An external library is read-only by default. Writing XMP files and deleting files are two separate permissions.

## Outputs

**XMP.** Writes stars, color and rejection next to the RAW file. Programs do not all follow the same rules:
- The file name varies: `IMG_1234.xmp` (Adobe) or `IMG_1234.CR3.xmp` (darktable). This is a library setting.
- Many programs read a rating of `-1` as a rejection, but [not Capture One or DxO](https://forum.dxo.com/t/like-unlike-flags-in-dxo-pl-are-they-written-to-xmp-files/35353).
- Lightroom Classic has flag fields in XMP [since version 13.2](https://exiftool.org/forum/index.php?msg=85176).
- Color is stored as text ("Red", "Rouge") that depends on the program's language. The text written is a library setting. darktable only knows the English names, so it always gets those.
- A DNG file, ProRAW included, often holds its own metadata. Whether a separate XMP file is taken into account needs testing.

An existing XMP file is completed, never replaced.

**Clean-up.** Rejected photos go to the trash, then are deleted after an adjustable delay. The app shows the number of files and the space freed before confirming.

**Shared gallery.** A read-only web page with a secret link, an expiry date and an optional password. It shows JPEG files, never the RAW files.

**Immich.** Sent through the API along with the XMP file. This API has already changed between versions. Tested with Immich 4.0.1.

## Notifications

| Notification | Sent when | Detected by |
|---|---|---|
| Card safe to format | Every RAW file on the card is on the server and its hash has been checked | The app |
| Upload stuck | No network, server disk full, or card unplugged for a while | The app |
| AI analysis finished | Suggestions are ready for the whole shoot | The server |
| Export or share ready | The JPEG files, the transfer to Immich or the gallery are done | The server |

- **"Card safe to format" is a promise.** In "kept photos only" mode, the app never says it while photos exist only on the card. It says instead: "120 photos are safe, 80 exist only on the card".
- Each notification can be turned off, per device.
- **No Google service.** Instant push on Android would require going through an outside relay. The app asks the server for news instead, about once a minute while it is open or sending. Closed, it says nothing: the two notifications detected by the server then wait for the next opening, without a system notification.

## Backups

- Every night, the server saves a copy of its database in a `backups/` folder next to the photos. The last 14 copies are kept.
- The user backs up the photos and this folder with their usual tool. The documentation gives examples and the full restore procedure.
- A failed or missing backup shows on the "Server status" page.
- Restoring is tested automatically: a backup nobody has ever restored proves nothing. The procedure is in the [installation guide](07-installation.md#restore).
- XMP files are a second safety net: once exported, the sorting survives even without the database.

## Outbound connections

The server contacts the outside world in two cases only:

- **Updates:** once a day, it asks GitHub for the latest version number. It sends no information about the installation, though GitHub sees the server's IP address, as with any visit. This check can be turned off. Nothing installs by itself: a message appears in the administration.
- **Immich:** only if the user has set it up.

There are no statistics, not even anonymous ones.

## Access and security

- The first account created is an administrator. They invite the others; there is no public sign-up.
- Each device has its own revocable token (Laravel Sanctum). Web pages use a regular session.
- Roles per library: **owner** (settings, deletion), **sorter** (upload, decisions), **viewer**.
- Every access to a photo, preview or export checks library membership.
- File paths are always computed by the server, never taken from the app.
- A RAW file is untrusted input: decoders run without elevated rights, with time and memory limits.
- HTTPS is required outside the local network: the app refuses anything else.
- A pairing link opened from another app always asks for confirmation, showing the server's address.
- The device's token is kept in the app's local database. On a computer, its folder can only be read by its user.

## When things go wrong

| Situation | Behavior |
|---|---|
| Connection lost during upload | The incomplete file is discarded, then sent again |
| Same file sent twice | Same identifier and same hash: the server answers "already received" |
| Corrupted file | Refused with a clear message; the app reports it and carries on |
| File deleted by hand on the server | Asked for again if another device imports the card |
| Unrecognized RAW file | Kept and marked "no preview available", never lost |
| Disk almost full | Uploads are refused before the disk fills up |
| Job run twice | Same result; only one job per photo and per type |
| Export interrupted | Resumes photo by photo |
| File changed outside Marawder | Detected on the next scan; a missing file is reported and its decision kept |
| Vision stopped | Sorting works normally, without server suggestions |

## Monitoring

- "Server status" page in the administration.
- JSON logs, with an identifier linking a request to its jobs.
- `/health` checks the database, disk writes, the age of the oldest pending job and the date of the last backup.
