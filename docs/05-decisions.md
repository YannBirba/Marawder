# Decisions

## Made

| Date | Decision | Reason |
|---|---|---|
| 2026-12-29 | Open source and self-hosted | Project choice |
| 2026-12-29 | Sorting on every platform | Project choice |
| 2026-12-29 | Laravel server | Project choice |
| 2026-12-29 | Flutter app | One codebase for all 5 platforms |
| 2026-12-29 | No Blood for now | See below |
| 2026-12-29 | Every feature in v1 | Project choice; delivered in steps |
| 2026-12-29 | AI in the app and on the server | Quick check on one side, fine analysis on the other |
| 2026-12-29 | Basic editing in v1 | Exposure, white balance, crop, JPEG export |
| 2026-12-29 | Sorting possible before upload | Saves time; sending kept photos only is an option |
| 2026-12-29 | Server under AGPL-3.0, app under MIT | Server protected from closed reuse, app easy to publish on stores |
| 2026-12-29 | Aim for the smallest server possible | Reach as many self-hosters as possible |
| 2026-12-29 | Heavy features enabled one by one | Each feature has its own test and switch |
| 2026-12-29 | Web limited to administration and galleries | Sorting stays in the apps |
| 2026-12-29 | v1 on Android, Windows and Linux | The only platforms that can be tested today; iOS and macOS later |
| 2026-12-29 | All RAW formats, five guaranteed | CR2, CR3, NEF, ARW and phone DNG tested on every release |
| 2026-12-29 | Verdict, stars and colors always available | Project choice, as in Lightroom |
| 2026-12-29 | Repository in English | Interface and documentation also in French |
| 2026-12-29 | A star keeps an undecided photo | Nobody rates a photo they want to discard |
| 2026-12-29 | Shoots suggested by the app | Fewer steps at import, and everything can be corrected |
| 2026-12-29 | Summary screen at the end of sorting | The user picks what happens next; nothing starts on its own |
| 2026-12-29 | One shared sorting per shoot | Everyone sees and edits the same decisions; the most recent one wins |
| 2026-12-29 | Canon files tested first | The project owner's camera; other brands start from public samples |
| 2026-12-29 | The project is called Marawder | See below |
| 2026-12-29 | Connect with a QR code or a password | Quick on a phone, simple on a computer; no single sign-on in v1 |
| 2026-12-29 | Four notifications | Card safe to format, upload stuck, AI finished, export or share ready |
| 2026-12-29 | Automatic database backup, documented photo backup | Protects the sorting without rewriting a backup tool |
| 2026-12-29 | Magical visual style | Project choice: parchment, ink, old map |
| 2026-12-30 | Simple sorting screen, details on demand | Everything visible at once was judged ugly and heavy |
| 2026-12-30 | Stars and colors always visible while sorting | Opening a panel for them was not practical |
| 2026-12-30 | Own very small model for blur, "maybe blurry" when unsure | Fixed thresholds missed four blurry photos in five |
| 2026-12-30 | High contrast setting | The map look must not keep anyone out |
| 2026-12-29 | Photos without RAW are sorted too | The app already sorts JPEG previews, so little extra work |
| 2026-12-29 | Update check only, no statistics | Security updates get noticed without sending any data |

### The name

"Marauder" with RAW in the middle, a nod to the Marauder's Map, which shows everything. It replaces Revelio, too close to [RevelRaw](https://alternativeto.net/software/revelraw/about/) and already used by several apps.

On 2026-12-29, a quick search found no product with this name, and no registration for the .com and .app domains or on npm, PyPI and pub.dev. App stores and trademark registers have not been checked.

### What the dual license implies

- A single repository, with `server/` and `vision/` under AGPL-3.0 and `app/` under MIT. Each folder has its own `LICENSE` file.
- No server code may be copied into the app. The two only share the API description, placed under MIT.
- LibRaw ships inside the app. Either of its two licenses, LGPL 2.1 or CDDL 1.0, can be chosen: to be reviewed for the App Store before moving to iOS.

### Why not Blood

[Blood](https://github.com/anomalyco/blood) is a language released in December 2026. It describes itself as "early pre-alpha", with no compatibility guarantee before version 1.0 and an unaudited TLS implementation not meant for production. [Blood Native](https://github.com/erkamyaman/blood-native) only targets iOS and Android, and [Laravel Blood](https://laravelblood.com/) cannot be installed yet. No RAW decoder was found.

**To be reconsidered** when Blood 1.0 is released.

### Languages

Code, commits, issues and reference documentation are in English. `docs/fr/` holds the French version, updated in the same change. If they differ, English prevails.

## Proposed, to be confirmed

These choices are part of the plan, but come from writing it rather than from an explicit request.

| Topic | Proposal |
|---|---|
| Database | PostgreSQL alone, without Redis |
| Upload | One request per file, no chunking |
| External library | Read-only by default |
| Vision container | In Python, optional |
| Heavy feature thresholds | Editing 20 s, faces 2 s, eyes 1 s: not measured on a small server yet |
| Default upload mode | Send everything |
| Automatic advance | After keep or reject, not after stars or color |
| Pause that starts a new shoot | 3 hours, adjustable |
| Edits and XMP | Settings not written to XMP |
| Notifications detected by the server | Background check, no Google service |
| "My account" page | Open to every user, separate from the administration |
| Database backups kept | The last 14 |
| LibRaw license | CDDL 1.0, of the two offered |
| Previews in the app | Decoded by Flutter, written with stb_image_write, instead of building libjpeg-turbo |
| Bursts | An identifier shared by the photos, instead of a table: nothing else had to be stored |
| Upload | Sent by the app itself with an Android foreground service, instead of background_downloader |
| QR codes | Read by ZXing, without Google services |
| Renaming a shoot | The folder on the server keeps its first name, so that other programs do not lose the files |
| Oldest Android version | Android 10 |
| Exported JPEG | Brightness matched to the camera's own preview |
| Sorting screen background | Plain dark ink around the photo, parchment elsewhere |

## Risks

| Risk | Effect | Response |
|---|---|---|
| Very broad v1 | Late release | Steps that are usable one by one |
| Background upload limited by Android | Slow or interrupted uploads | Prototype in step 0, "app open" mode as fallback |
| Card larger than the phone's free space | Copying first is impossible | Direct mode, card plugged in |
| LibRaw must be built for each platform | No sorting before upload, more work for the server | First prototype of step 0. Fallback: previews extracted by the server |
| Rejected photos left only on the card | Lost if the card is formatted | Send everything by default, count shown and warning |
| Final rendering differs from the in-app one | Unpleasant surprise when sharing | Same computation on both sides, brightness matched, and a notice on the editing screen |
| 2 cores and 2 GB is too optimistic | Slow or overloaded server | Measurements in step 0 before any announcement |
| No Apple hardware during v1 | Unpleasant surprises when moving to iOS and macOS | Avoid platform-specific code, build early for Apple |
| "High efficiency" NEF files not decoded | No editing for some recent Nikon cameras | Check in step 0; sorting still possible with the preview |
| Decoration distracts from the photos | Tones judged wrongly, slower sorting | Neutral area around the photo, no animation between photos, tried in the mockup |
| HEIC not readable everywhere | iPhone photos missing on some computers | Check in step 0; the server can convert the preview |
| Sorting screen too crowded | Sorting is no longer "super easy" | Mockup to try on a phone before step 1 |
| "Closed eyes" model checked on very few faces | Wrong suggestions | Measure on annotated photos; can be turned off |
| XMP read differently by each program | Sorting lost on export | Real tests and a setting per program |
| Camera too recent for LibRaw | No preview | File kept, LibRaw updated |
| Size limit on a proxy or tunnel | Large RAW files refused | Common limits to check and document |
| Name taken from Harry Potter | Trademark dispute, forced renaming | No imagery or wording from the films, check trademarks and stores before release |
| Unreliable AI suggestions | Loss of trust | Errors measured, easy to turn off |

## Open questions

1. **Test files:** does the owner's Canon camera record CR2 or CR3 files?

## To check

- A quick search found no open source, self-hosted RAW sorting tool. A deeper search is needed before claiming so publicly. Open source RAW editors do exist, such as RapidRAW and RAWmakase: check whether they offer sorting.
