# Marawder server

Laravel and PostgreSQL. It receives photos, keeps the sorting in sync between devices, and produces XMP files, JPEG files and galleries. License: AGPL-3.0.

## Development

Needs PHP 8.3 or later, PostgreSQL, ExifTool, ImageMagick, libvips and LibRaw's `dcraw_emu`.

```
composer install
cp .env.example .env && php artisan key:generate
php artisan migrate
php artisan serve
php artisan queue:work --queue=default,heavy,scan
vendor/bin/phpunit      # uses the marawder_test database
vendor/bin/pint --test
```

`php artisan serve` limits uploads to PHP's `post_max_size`: raise it to test with real RAW files.

## Where things are

| Folder | Content |
|---|---|
| `app/Services/Access.php` | The only way to reach a library or a photo: checks membership and role |
| `app/Services/` | Previews, XMP, development, Immich, Vision, maintenance |
| `app/Jobs/` | Background work, on three queues: `default`, `heavy`, `scan` |
| `routes/api.php` | The API used by the app |
