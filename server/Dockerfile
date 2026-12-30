FROM composer:2 AS vendor
WORKDIR /app
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-scripts --no-autoloader --prefer-dist --ignore-platform-reqs
COPY . .
RUN composer dump-autoload --optimize --no-dev --no-scripts

FROM debian:trixie-slim AS libraw
ARG LIBRAW_VERSION=0.22.3
ARG LIBRAW_SHA256=789f3c33466210a1a0907f747a97c715d21bbf4af712f257fcbbd90111b227e4
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl g++ make pkg-config zlib1g-dev libjpeg-dev
RUN curl -fsSL "https://www.libraw.org/data/LibRaw-${LIBRAW_VERSION}.tar.gz" -o /libraw.tar.gz \
 && echo "${LIBRAW_SHA256}  /libraw.tar.gz" | sha256sum -c - \
 && mkdir /src && tar xzf /libraw.tar.gz -C /src --strip-components=1 \
 && cd /src && ./configure --disable-shared --enable-static --disable-openmp \
 && make -j"$(nproc)" bin/dcraw_emu

FROM dunglas/frankenphp:1-php8.4-trixie
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl gnupg imagemagick libjpeg62-turbo libheif-plugin-libde265 libimage-exiftool-perl libvips-tools supervisor util-linux \
 && install -d /usr/share/postgresql-common/pgdg \
 && curl -fsSL https://www.postgresql.org/media/keys/ACCC4CF8.asc -o /usr/share/postgresql-common/pgdg/key.asc \
 && echo "deb [signed-by=/usr/share/postgresql-common/pgdg/key.asc] https://apt.postgresql.org/pub/repos/apt trixie-pgdg main" > /etc/apt/sources.list.d/pgdg.list \
 && apt-get update && apt-get install -y --no-install-recommends postgresql-client-17 \
 && install-php-extensions pdo_pgsql pcntl intl opcache zip \
 && rm -rf /var/lib/apt/lists/*
COPY --from=libraw /src/bin/dcraw_emu /usr/local/bin/dcraw_emu
COPY docker/php.ini /usr/local/etc/php/conf.d/marawder.ini
COPY docker/Caddyfile /etc/frankenphp/Caddyfile
COPY docker/supervisord.conf /etc/supervisor/supervisord.conf
COPY docker/start.sh /usr/local/bin/marawder-start
COPY --from=vendor /app /app
WORKDIR /app
RUN useradd --uid 1000 --create-home marawder \
 && mkdir -p /data storage/framework/cache storage/framework/sessions storage/framework/views storage/logs \
 && chown -R marawder:marawder /data storage bootstrap/cache /config /data && chmod +x /usr/local/bin/marawder-start
USER marawder
ENV APP_ENV=production APP_DEBUG=false LOG_CHANNEL=stderr LOG_STDERR_FORMATTER=Monolog\\Formatter\\JsonFormatter \
    XDG_DATA_HOME=/config MARAWDER_DATA=/data DB_CONNECTION=pgsql QUEUE_CONNECTION=database CACHE_STORE=database SESSION_DRIVER=database
VOLUME /data
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=10s --start-period=60s CMD curl -fsS http://127.0.0.1:8080/login -o /dev/null || exit 1
CMD ["marawder-start"]
