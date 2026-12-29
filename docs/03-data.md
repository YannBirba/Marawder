# Data

## Entities

```
user ──< member >── library ──< shoot ──< photo ──< file
                                  │         ├── decision, edit
                                  └─< stack ├──< analysis
                                            └──< export, share
```

| Table | Role | Key fields |
|---|---|---|
| `users` | Accounts | email, admin |
| `pairing_codes` | QR codes to connect a device | user, code hash, expiry, used on |
| `libraries` | Library | kind (`managed`, `external`), root, XMP style, trash delay, write permissions |
| `library_members` | Access | user, role (`owner`, `sorter`, `viewer`) |
| `shoots` | Shoot | name, date |
| `photos` | One shot | shoot, stack, capture date, camera, state |
| `photo_files` | Files of a shot | role (`raw`, `jpeg`, `heic`, `xmp`), path, size, SHA-256 |
| `decisions` | Sorting result | verdict, stars, color, author, date, revision |
| `edits` | Editing | exposure, temperature, tint, crop, angle |
| `stacks` | Burst | shoot, chosen photo |
| `analyses` | AI result | source (`app`, `server`), model version, scores, reasons |
| `exports`, `export_items` | Outputs and their progress | type, state per photo |
| `shares`, `share_items` | Shared galleries | token hash, expiry |
| `server_features` | Heavy features | name, position (`auto`, `on`, `off`), measured time, test date |

A photo can have several files: many cameras record a RAW file **and** a JPEG. Users sort the shot, not each file.

There is **one decision per photo**, shared by the members of the library. An XMP file holds a single judgment, so separate opinions per person could not be exported.

## Rules enforced by the database

| Rule | How |
|---|---|
| A path appears only once per library | `UNIQUE (library_id, path)` |
| Only one decision per photo | `photo_id` as primary key of `decisions` |
| Only one edit per photo | `photo_id` as primary key of `edits` |
| Stars range from 0 to 5 | `CHECK` |
| Color is one of `none`, `red`, `yellow`, `green`, `blue`, `purple` | `CHECK` |
| A crop stays inside the image | `CHECK` |
| Verdict is one of `undecided`, `keep`, `reject` | `CHECK` |
| A photo is exported once per export | `UNIQUE (export_id, photo_id)` |
| One analysis per source and model version | `UNIQUE (photo_id, source, model_version)` |
| A file size is positive | `CHECK` |

- Identifiers are UUIDv7. Those of photos and files are created by the app, so a replayed upload creates no duplicate.
- Dates are `timestamptz`, in UTC. Camera time does not always carry a time zone, so the original value is kept separately.
- Rejection is a `verdict`, not a `-1` rating. The conversion happens when the XMP file is written.
- The hash is not unique in the database: an existing photo library may hold two copies of a file. Duplicates are skipped at import.

## Life cycle of a photo

| State | Meaning | Next states |
|---|---|---|
| Announced | Declared by the app, can be sorted, RAW not received yet | Received, not sent |
| Not sent | The import is finished and the user chose not to send this RAW file | Received, if it is kept after all |
| Received | RAW file checked and stored | Trash |
| Trash | Waiting for deletion | Previous state (restored), deleted |
| Deleted | Files and row removed | None |

- **Sorting does not depend on the state.** A photo can be sorted as soon as a preview exists, even if its RAW file has not arrived.
- **An unreadable preview is not a state.** The failure is recorded separately, the RAW file is kept and the operation can be retried.
- **Rejected does not mean in the trash.** Rejecting is a decision; moving to the trash is a confirmed action.
- Deletion removes the files, then the database row. If interrupted, it resumes safely.
