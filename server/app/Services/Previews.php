<?php

namespace App\Services;

use App\Models\Photo;
use Illuminate\Support\Facades\File;
use RuntimeException;

class Previews
{
    public const SIZES = ['thumb' => 400, 'screen' => 2048];

    /** Writes both preview sizes from the best JPEG found for this photo. */
    public function build(Photo $photo): void
    {
        $source = $this->fullJpeg($photo);
        foreach (self::SIZES as $size => $edge) {
            $path = $photo->previewPath($size);
            File::ensureDirectoryExists(dirname($path));
            $tmp = $path.'.'.bin2hex(random_bytes(4)).'.tmp';
            Tools::run(['convert', '-define', "jpeg:size={$edge}x{$edge}", "jpeg:$source", '-auto-orient',
                '-resize', "{$edge}x{$edge}>", '-strip', '-quality', '85', "jpeg:$tmp"]);
            rename($tmp, $path);
        }
    }

    /**
     * Path of an upright full-size JPEG, made once and kept: the camera's own
     * JPEG when there is one, else a development of the RAW file.
     */
    public function fullJpeg(Photo $photo): string
    {
        $target = $photo->previewPath('full');
        if (is_file($target)) {
            return $target;
        }
        $file = $photo->original();
        if (! $file || ! is_file($file->absolutePath())) {
            throw new RuntimeException('original_missing');
        }
        File::ensureDirectoryExists(dirname($target));
        $source = $file->absolutePath();
        $tmp = $target.'.'.bin2hex(random_bytes(4)).'.tmp';

        try {
            if ($file->role === 'raw') {
                $this->fromRaw($photo, $source, $tmp);
            } else {
                $format = $file->role === 'jpeg' ? 'jpeg' : 'heic';
                Tools::run(['convert', "$format:{$source}[0]", '-auto-orient', '-quality', '92', "jpeg:$tmp"], 120);
            }
            rename($tmp, $target);
        } finally {
            @unlink($tmp);
        }

        return $target;
    }

    private function fromRaw(Photo $photo, string $source, string $tmp): void
    {
        $orientation = (int) trim(Tools::run(['exiftool', '-n', '-s3', '-IFD0:Orientation', $source]) ?: '1');
        foreach (['JpgFromRaw', 'PreviewImage', 'OtherImage'] as $tag) {
            $jpeg = Tools::run(['exiftool', '-b', "-$tag", $source]);
            if (strlen($jpeg) < 4 || ! str_starts_with($jpeg, "\xFF\xD8")) {
                continue;
            }
            file_put_contents($tmp, $jpeg);
            $size = @getimagesize($tmp);
            if (! $size || max($size[0], $size[1]) < 1600) {
                continue;
            }
            // Embedded previews carry no orientation of their own.
            $own = (int) trim(Tools::run(['exiftool', '-n', '-s3', '-IFD0:Orientation', $tmp]) ?: '0');
            $turn = $own > 1 ? null : [3 => 180, 6 => 90, 8 => 270][$orientation] ?? null;
            if ($turn && $size[0] > $size[1]) {
                Tools::run(['convert', "jpeg:$tmp", '-rotate', (string) $turn, '-quality', '92', "jpeg:$tmp"]);
            }

            return;
        }
        Tools::run(['dcraw', '-w', '-h', '-T', '-o', '1', '-Z', "$tmp.tif", $source], 120);
        try {
            Tools::run(['convert', "tiff:$tmp.tif", '-strip', '-quality', '92', "jpeg:$tmp"]);
        } finally {
            @unlink("$tmp.tif");
        }
    }

    public function forget(Photo $photo): void
    {
        foreach (['thumb', 'screen', 'full'] as $size) {
            @unlink($photo->previewPath($size));
        }
    }
}
