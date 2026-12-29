# Marawder

**Sort your RAW photos with ease, from any device, on your own server.**

🇫🇷 [Lire en français](docs/fr/README.md)

> **Status: early prototypes.** There is nothing to install yet. The riskiest parts of the plan are being tried first: see the [results so far](docs/06-step0-results.md).

A photo shoot means hundreds of heavy RAW files, and sorting them usually takes a computer and a lot of patience. Marawder lets you plug in your card, start sorting right away with a swipe, and finish on another device while the files upload to your server.

## How it will work

1. **Plug in** an SD card or a camera, or pick a folder. Marawder suggests how to split the photos into shoots.
2. **Sort** with a swipe or the keyboard: keep, reject, stars, colors. No need to wait for the upload.
3. **Upload** in the background, either everything or only the photos you kept.
4. **Choose what happens next:** Lightroom, clean-up, quick edits, a shared gallery or Immich.

## Planned for v1

- **Apps** for Android, Windows and Linux, with iOS and macOS to follow
- **Offline sorting**, synced across all your devices
- **Bursts** grouped together, with side-by-side comparison
- **AI suggestions** for blurry shots and closed eyes, computed on your own devices and server
- **All RAW formats LibRaw can read**, with Canon, Nikon, Sony and phone DNG tested on every release
- **Your folders, your files:** readable folders and standard XMP files, usable without Marawder
- **Small servers welcome:** the target is 2 cores and 2 GB of memory, with heavy features enabled only if the machine can handle them
- **No tracking:** no statistics, and photos are never sent out for analysis

Rejecting a photo never deletes it. Deletion is a separate step that you confirm, with a trash.

## Built with

Flutter for the apps, Laravel and PostgreSQL for the server, LibRaw to read RAW files, and an optional Python container for image analysis. Everything on the server will install with Docker Compose.

## Documentation

| Document | Contents |
|---|---|
| [Vision](docs/01-vision.md) | Who it is for, why, and what v1 contains |
| [Architecture](docs/02-architecture.md) | Server, app, upload, AI, storage |
| [Data](docs/03-data.md) | Entities, rules, life cycle of a photo |
| [Roadmap](docs/04-roadmap.md) | Steps to v1 |
| [Decisions](docs/05-decisions.md) | Choices made, risks, open questions |
| [Step 0 results](docs/06-step0-results.md) | What the first prototypes have shown |

## Contributing

The most useful help right now is to comment on the [decisions still to confirm](docs/05-decisions.md#proposed-to-be-confirmed), or to offer RAW test files that may be published.

Code, issues and commits are in English. The interface and documentation will also be available in French.

## License

The server will be under AGPL-3.0 and the app under MIT. The app's [license file](app/LICENSE) is in place; the server's will come with its code.
