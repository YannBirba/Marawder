<?php

return [
    'version' => '0.1.0-dev',
    'releases' => 'https://api.github.com/repos/YannBirba/Marawder/releases/latest',
    'check_updates' => (bool) env('MARAWDER_CHECK_UPDATES', true),

    // Managed libraries, previews and database backups.
    'data' => rtrim(env('MARAWDER_DATA', storage_path('app/data')), '/'),

    // Folders an administrator may turn into external libraries.
    'external_roots' => array_filter(explode(':', env('MARAWDER_EXTERNAL_ROOTS', ''))),

    // Uploads are refused when less than this would remain free.
    'reserve_bytes' => (int) env('MARAWDER_RESERVE_MB', 2048) * 1024 * 1024,

    'max_file_bytes' => (int) env('MARAWDER_MAX_FILE_MB', 1024) * 1024 * 1024,
    'backups_kept' => 14,
    'vision_url' => env('MARAWDER_VISION_URL'),

    'tools' => [
        'exiftool' => env('MARAWDER_EXIFTOOL', 'exiftool'),
        'dcraw' => env('MARAWDER_DCRAW', 'dcraw_emu'),
        'convert' => env('MARAWDER_CONVERT', 'convert'),
        'vipsthumbnail' => env('MARAWDER_VIPSTHUMBNAIL', 'vipsthumbnail'),
        'pg_dump' => env('MARAWDER_PG_DUMP', 'pg_dump'),
    ],
];
