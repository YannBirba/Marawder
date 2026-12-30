#!/bin/sh
# The restore procedure of docs/07-installation.md, on the newest backup.
# usage: restore.sh BACKUP_FILE, from the folder of compose.yaml
set -eu
test -s "$1"
docker compose stop server
docker compose exec -T database dropdb -U marawder marawder
docker compose exec -T database createdb -U marawder marawder
docker compose exec -T database pg_restore -U marawder -d marawder --no-owner < "$1"
docker compose start server
