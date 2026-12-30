#!/bin/sh
set -eu
# The application key encrypts saved secrets. It is made once and kept with the data.
if [ -z "${APP_KEY:-}" ]; then
  if [ ! -s "$MARAWDER_DATA/app.key" ]; then
    # Written aside first: a failure must never leave a broken key behind.
    (umask 077 && echo "base64:$(head -c 32 /dev/urandom | base64)" > "$MARAWDER_DATA/app.key.new")
    mv "$MARAWDER_DATA/app.key.new" "$MARAWDER_DATA/app.key"
  fi
  APP_KEY=$(cat "$MARAWDER_DATA/app.key")
  export APP_KEY
fi
if [ -z "${MARAWDER_HEAVY_JOBS:-}" ]; then
  # One heavy job per 2 cores and per 2 GB of memory, at least one.
  cores=$(($(nproc) / 2))
  memory=$(awk '/MemTotal/ {print int($2 / 2000000)}' /proc/meminfo)
  jobs=$((cores < memory ? cores : memory))
  MARAWDER_HEAVY_JOBS=$((jobs > 0 ? jobs : 1))
  export MARAWDER_HEAVY_JOBS
fi
php artisan migrate --force
php artisan config:cache
php artisan route:cache
php artisan view:cache
exec supervisord -c /etc/supervisor/supervisord.conf
