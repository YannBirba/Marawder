<?php

namespace App\Services;

use App\Models\Photo;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;
use RuntimeException;

class Immich
{
    /** Immich recognizes files it already has, so sending twice is harmless. */
    public function send(Photo $photo): void
    {
        $library = $photo->library;
        $original = $photo->original();
        if (! $original || ! is_file($original->absolutePath())) {
            throw new RuntimeException('original_missing');
        }
        $xmp = $photo->files->firstWhere('role', 'xmp');
        $date = ($photo->captured_at ?? $photo->created_at)->toIso8601ZuluString('millisecond');
        $request = Http::withHeaders(['x-api-key' => $library->immich_key, 'Accept' => 'application/json'])
            ->timeout(300)->connectTimeout(10)->withoutRedirecting()
            ->attach('assetData', fopen($original->absolutePath(), 'rb'), basename($original->path));
        if ($xmp && is_file($xmp->absolutePath())) {
            $request->attach('sidecarData', fopen($xmp->absolutePath(), 'rb'), basename($xmp->path));
        }
        try {
            $response = $request->post(rtrim($library->immich_url, '/').'/api/assets', [
                // Required up to Immich 2, ignored later. No "filename" here:
                // Immich would apply it to the XMP file too, and refuse the photo.
                'deviceAssetId' => $photo->id, 'deviceId' => 'marawder',
                'fileCreatedAt' => $date, 'fileModifiedAt' => $date,
            ]);
        } catch (ConnectionException) {
            throw new RuntimeException('immich_unreachable');
        }
        if (! in_array($response->status(), [200, 201], true)) {
            logger()->warning('Immich refused a photo', ['photo' => $photo->id, 'status' => $response->status()]);
            throw new RuntimeException('immich_refused');
        }
    }
}
