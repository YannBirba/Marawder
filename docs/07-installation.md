# Installation

You need a machine that is always on, with Docker and Docker Compose. The target is 2 cores and 2 GB of memory; Marawder has not been measured on a machine that small yet.

## Install

```
git clone https://github.com/YannBirba/Marawder.git && cd Marawder
cp .env.example .env
mkdir data && sudo chown 1000:1000 data
```

In `.env`, set `DB_PASSWORD` to a long random password and `MARAWDER_URL` to the address of the server on your network, such as `http://192.168.1.10:8080`. Then:

```
docker compose up -d --build
```

The first build takes several minutes. Open the address in a browser: the first person to do so creates the administrator account, so do it right away.

In the app, scan the QR code of the "My account" page, or type the address, your email and your password.

| Setting in `.env` | Use |
|---|---|
| `MARAWDER_PHOTOS` | Folder for photos, previews and database backups. Must belong to user 1000 |
| `MARAWDER_PORT` | Port, 8080 by default |
| `MARAWDER_EXTERNAL_ROOTS` | Existing photo folders that may become external libraries |
| `MARAWDER_TRUSTED_PROXIES` | Address of your reverse proxy |
| `MARAWDER_CHECK_UPDATES` | `false` to never ask GitHub for the latest version |

### Face and closed-eyes suggestions

They run in a separate container, about 100 MB of memory. Set `MARAWDER_VISION_URL=http://vision:8900` in `.env`, then:

```
docker compose --profile vision up -d --build
```

### An existing photo folder

Mount it by uncommenting the example line in `compose.yaml`, set `MARAWDER_EXTERNAL_ROOTS=/photos`, restart, then add an external library in the administration. Marawder reads it and changes nothing, unless you allow it to write XMP files or to delete photos. In that case, remove `:ro` from the line.

### Lightroom, darktable and Immich

In the administration, each library has its own settings:

- **XMP file names:** choose the darktable style if you use darktable. With the other one, it does not see rejected photos.
- **Immich:** give the address of your server and an API key, whose only permission can be `asset.upload`.

## From outside your home

The app refuses plain `http://` outside a home network or a private one such as Tailscale. To reach the server from the internet, put it behind a reverse proxy that provides HTTPS, set `MARAWDER_URL` to the `https://` address and `MARAWDER_TRUSTED_PROXIES` to the address of the proxy.

Each RAW file is sent in a single request: allow large ones. With nginx, for example:

```
client_max_body_size 0;
proxy_request_buffering off;
proxy_read_timeout 10m;
```

Some services set a limit you cannot raise. Cloudflare's free plan refuses requests over 100 MB.

## Update

```
git pull
docker compose up -d --build
```

Add `--profile vision` if you use it. The database is brought up to date at startup.

## Back up

Every night, the database is copied to `data/backups`, and the last 14 copies are kept. **Photos are not copied anywhere: that part is yours.** Back up the whole `data` folder with your usual tool, to another disk or another place. For example:

```
sudo rsync -a --delete --exclude previews data/ /mnt/backup/marawder/
```

Previews can be left out: they are only a cache. Keep `app.key`: it protects the Immich key saved in the database.

## Restore

On a new machine, install as above but put your saved `data` folder in place first, still owned by user 1000. Then, from the folder of `compose.yaml`, with the newest file of `data/backups`:

```
docker compose stop server
docker compose exec -T database dropdb -U marawder marawder
docker compose exec -T database createdb -U marawder marawder
sudo cat data/backups/FILE.dump | docker compose exec -T database pg_restore -U marawder -d marawder --no-owner
docker compose start server
```

This procedure is run by the automated tests on every change to the server.

## A lost password

Marawder sends no email. Whoever runs the server can give an account a new password:

```
docker compose exec server php artisan marawder:reset-password someone@example.com
```

Every device of this account is disconnected.

## When something is wrong

- The administration shows free space, pending jobs, the last backup and failures, with a "Retry" button.
- `/health` answers `200` when all is well and `503` otherwise, for a monitoring tool.
- `docker compose logs server` shows the logs.
