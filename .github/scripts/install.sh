#!/bin/sh
# Installs the server like docs/07-installation.md does, with a first account.
# usage: install.sh DATA_FOLDER, from the folder of compose.yaml
set -eu
server=http://127.0.0.1:8080
# Outside the checkout, which flutter-action reads in full.
mkdir "$1" && sudo chown 1000:1000 "$1"
printf 'MARAWDER_PHOTOS=%s\nDB_PASSWORD=only-for-this-test\nMARAWDER_VISION_URL=http://vision:8900\n' "$1" > .env
docker compose --profile vision up -d --build
for i in $(seq 60); do curl -fsS -o /dev/null $server/setup && break; sleep 2; done
"$(dirname "$0")/first-account.sh" $server test@example.com journey-pass-1
