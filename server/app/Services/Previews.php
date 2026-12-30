<?php

namespace App\Services;

use App\Models\Photo;
use Illuminate\Support\Facades\File;
use RuntimeException;

class Previews
{
    public const SIZES = ['thumb' => 400, 'screen' => 2048];

    /**
     * Writes both preview sizes from the best JPEG found for this photo. No
     * full-size copy is kept: for a large library it would fill the disk.
     */
    public function build(Photo $photo): void
    {
        File::ensureDirectoryExists(dirname($photo->previewPath('screen')));
        $this->withJpeg($photo, fn (string $source) => $this->shrink($source, $photo, 'screen'));
        $this->shrink($photo->previewPath('screen'), $photo, 'thumb');
    }

    /** Upright, in sRGB, never enlarged. libvips is much faster at this than ImageMagick. */
    private function shrink(string $source, Photo $photo, string $size): void
    {
        $target = $photo->previewPath($size);
        $edge = self::SIZES[$size];
        $tmp = dirname($target).'/tmp-'.bin2hex(random_bytes(6)).'.jpg';
        try {
            Tools::run(['vipsthumbnail', $source, '--size', "{$edge}x{$edge}>", '--export-profile', 'srgb', '-o', $tmp.'[Q=85,strip]']);
            rename($tmp, $target);
        } finally {
            @unlink($tmp);
        }
    }

    /** Gives a JPEG file to $use, and leaves nothing behind. */
    private function withJpeg(Photo $photo, callable $use): void
    {
        $full = $photo->previewPath('full');
        if (is_file($full)) {
            $use($full);

            return;
        }
        $file = $photo->original();
        if (! $file || ! is_file($file->absolutePath())) {
            throw new RuntimeException('original_missing');
        }
        if ($file->role === 'jpeg') {
            $use($file->absolutePath());

            return;
        }
        $tmp = $full.'.'.bin2hex(random_bytes(4)).'.tmp';
        try {
            $file->role === 'raw'
                ? $this->fromRaw($photo, $file->absolutePath(), $tmp)
                : Tools::run(['convert', "heic:{$file->absolutePath()}[0]", '-auto-orient', '-quality', '92', "jpeg:$tmp"], 120);
            $use($tmp);
        } finally {
            @unlink($tmp);
        }
    }

    /**
     * Path of an upright full-size JPEG, for zooming: the camera's own JPEG when
     * there is one, else a development of the RAW file. Made on demand, deleted
     * after a week without use.
     */
    public function fullJpeg(Photo $photo): string
    {
        $target = $photo->previewPath('full');
        if (is_file($target)) {
            touch($target);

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
        // Starting ExifTool is slow: ask first which previews exist.
        $info = json_decode(Tools::run(['exiftool', '-n', '-j', '-IFD0:Orientation', '-JpgFromRaw', '-PreviewImage', '-OtherImage', $source], partial: true), true)[0] ?? [];
        $orientation = (int) ($info['Orientation'] ?? 1);
        foreach (['JpgFromRaw', 'PreviewImage', 'OtherImage'] as $tag) {
            if (! isset($info[$tag])) {
                continue;
            }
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
