# Step 0 results

What the [step 0 prototypes](04-roadmap.md#step-0-remove-the-risks) have shown so far. Only the "closed eyes" model has been found; the other items are not complete yet.

## Reading RAW previews with LibRaw

Code: [`app/packages/raw_preview`](../app/packages/raw_preview), LibRaw 0.22.3.

| Platform | Builds | Tests | Run on real files |
|---|---|---|---|
| Linux | yes | yes | yes, 4 files |
| Windows | yes (CI) | yes (CI) | no |
| Android (arm64) | yes | no | no |

On four public samples (Canon 40D and 5D Mark II CR2, Nikon D3S and D4 NEF), every file had an embedded JPEG of at least 1,600 px, read in under 20 ms on a Linux server with the file already in the disk cache. This says nothing yet about an SD card on a phone.

**Not tested:** CR3, ARW, phone DNG, high efficiency NEF.

### What this changes

- **Embedded previews are often full size** (5,616 × 3,744 and 2.3 MB on the 5D Mark II). The app must shrink them to 2,048 px before upload, and Flutter cannot write JPEG files. The package will need a JPEG library such as libjpeg-turbo.
- **Some are smaller than the sorting size**: the Nikon D4 embeds 1,632 × 1,080.
- **Some DNG files cannot be decoded** as long as LibRaw is built without libjpeg and zlib (lossy or deflate compression). Embedded previews are unaffected.

## Server measurements

Limited to 2 cores of a Xeon at 2.3 GHz. **A NAS is slower**, so these are not yet the thresholds.

| Task | Time | Peak memory | Threshold in the plan |
|---|---|---|---|
| Developing a RAW file (6 to 21 MP) | 0.3 to 2.1 s | 44 to 215 MB | 20 s |
| Detecting faces (YuNet, image at 1,024 px) | 32 to 46 ms, file loading excluded | not measured | 2 s |

The prototypes have been removed since: the app replaces them, and the history keeps them.

## Still to do

- Run the app on an Android phone: card reading, extraction speed, smooth swiping, HEIC
- Get CR3 files from the project owner, and ARW and phone DNG files
- Background upload of 200 files
- XMP files read back by Lightroom, Capture One and darktable
- HEIC on Windows and Linux
- Measurements on a NAS or another small server
