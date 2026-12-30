<?php

namespace App\Services;

use App\Models\Library;
use App\Models\Photo;
use App\Models\PhotoFile;
use RuntimeException;

/** Reads and completes XMP files. Existing fields are never lost. */
class Xmp
{
    public const LABELS = [
        'en' => ['red' => 'Red', 'yellow' => 'Yellow', 'green' => 'Green', 'blue' => 'Blue', 'purple' => 'Purple'],
        'fr' => ['red' => 'Rouge', 'yellow' => 'Jaune', 'green' => 'Vert', 'blue' => 'Bleu', 'purple' => 'Violet'],
    ];

    public static function pathFor(Library $library, PhotoFile $original): string
    {
        return $library->xmp_style === 'darktable'
            ? $original->path.'.xmp'
            : preg_replace('/\.[^.\/]+$/', '', $original->path).'.xmp';
    }

    public function write(Photo $photo): void
    {
        $library = $photo->library;
        if ($library->kind === 'external' && ! $library->can_write_xmp) {
            throw new RuntimeException('xmp_not_allowed');
        }
        $original = $photo->original();
        if (! $original || ! is_file($original->absolutePath())) {
            throw new RuntimeException('original_missing');
        }
        if (! $photo->decision) {
            return;
        }

        $path = self::pathFor($library, $original);
        $absolute = $library->absoluteRoot().'/'.$path;
        $d = $photo->decision;
        // Lightroom expects its own language; darktable only knows English.
        $language = $library->xmp_style === 'darktable' ? 'en' : $library->label_language;
        $label = $d->color === 'none' ? '' : self::LABELS[$language][$d->color];
        $pick = ['keep' => 1, 'reject' => -1, 'undecided' => 0][$d->verdict];
        $tags = [
            '-XMP-xmp:Rating='.($d->verdict === 'reject' ? -1 : $d->stars),
            "-XMP-xmp:Label=$label",
        ];
        if (version_compare($this->version(), '12.78', '>=')) {
            // Lightroom Classic 13.2 and later keep their flags here.
            $tags[] = "-XMP-xmpDM:Pick=$pick";
        }

        // Work on a copy, then swap: an interruption never leaves half a file.
        $tmp = dirname($absolute).'/.marawder-'.bin2hex(random_bytes(6)).'.xmp';
        try {
            if (is_file($absolute)) {
                copy($absolute, $tmp) ?: throw new RuntimeException('xmp_copy_failed');
                Tools::run(['exiftool', '-q', '-m', '-overwrite_original', ...$tags, $tmp]);
            } else {
                Tools::run(['exiftool', '-q', '-m', ...$tags, '-o', $tmp, '-xmp:all', '-XMP-xmp:CreatorTool=Marawder']);
            }
            if (! is_file($tmp) || ! rename($tmp, $absolute)) {
                throw new RuntimeException('xmp_write_failed');
            }
        } finally {
            @unlink($tmp);
        }

        PhotoFile::updateOrCreate(
            ['library_id' => $library->id, 'path' => $path],
            ['photo_id' => $photo->id, 'role' => 'xmp', 'size' => filesize($absolute),
                'sha256' => hash_file('sha256', $absolute), 'modified_at' => filemtime($absolute),
                'received_at' => now(), 'missing' => false],
        );
    }

    /** @return array{verdict: string, stars: int, color: string}|null */
    public function read(string $path): ?array
    {
        $data = json_decode(Tools::run(['exiftool', '-n', '-j', '-XMP-xmp:Rating', '-XMP-xmp:Label', $path]), true)[0] ?? [];
        if (! isset($data['Rating']) && ! isset($data['Label'])) {
            return null;
        }
        $rating = (int) round((float) ($data['Rating'] ?? 0));
        $color = 'none';
        foreach (self::LABELS as $labels) {
            $found = array_search(ucfirst(mb_strtolower((string) ($data['Label'] ?? ''))), $labels, true);
            $color = $found ?: $color;
        }

        return [
            'verdict' => $rating < 0 ? 'reject' : ($rating > 0 ? 'keep' : 'undecided'),
            'stars' => max(0, min(5, $rating)),
            'color' => $color,
        ];
    }

    private function version(): string
    {
        static $version;

        return $version ??= trim(Tools::run(['exiftool', '-ver']));
    }
}
