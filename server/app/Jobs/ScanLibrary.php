<?php

namespace App\Jobs;

use App\Models\Decision;
use App\Models\Library;
use App\Models\Photo;
use App\Models\PhotoFile;
use App\Models\Shoot;
use App\Services\PhotoPaths;
use App\Services\Previews;
use App\Services\Tools;
use App\Services\Xmp;
use FilesystemIterator;
use Illuminate\Contracts\Queue\ShouldBeUnique;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use RecursiveCallbackFilterIterator;
use RecursiveDirectoryIterator;
use RecursiveIteratorIterator;

/** Indexes an external library in place. Never writes to it. */
class ScanLibrary implements ShouldBeUnique, ShouldQueue
{
    use Queueable;

    private const BATCH = 200;

    public int $tries = 1;

    public int $timeout = 21600;

    public int $uniqueFor = 21600;

    public function __construct(public string $libraryId)
    {
        $this->onQueue('scan');
    }

    public function uniqueId(): string
    {
        return $this->libraryId;
    }

    public function handle(Xmp $xmp): void
    {
        $library = Library::find($this->libraryId);
        if (! $library || $library->kind !== 'external') {
            return;
        }
        $root = $library->absoluteRoot();
        // An unplugged disk must not look like thousands of deleted photos.
        if (! is_dir($root) || ! (new FilesystemIterator($root))->valid()) {
            logger()->warning('External library is unreachable or empty, scan skipped', ['library' => $library->id]);

            return;
        }

        $known = DB::table('photo_files')->where('library_id', $library->id)->get(['id', 'photo_id', 'path', 'size', 'modified_at', 'missing'])->keyBy('path');
        $seen = [];
        $groups = [];
        foreach ($this->files($root) as $path => $info) {
            $seen[$path] = true;
            $old = $known[$path] ?? null;
            if ($old && ! $old->missing && (int) $old->size === $info[0] && (int) $old->modified_at === $info[1]) {
                continue;
            }
            // IMG_1.CR3, IMG_1.JPG, IMG_1.xmp and IMG_1.CR3.xmp are one photo.
            $stem = preg_replace('/\.[^.\/]+$/', '', $path);
            if (PhotoPaths::role($path) === 'xmp' && in_array(PhotoPaths::role($stem), ['raw', 'jpeg', 'heic'], true)) {
                $stem = preg_replace('/\.[^.\/]+$/', '', $stem);
            }
            $groups[$stem][$path] = $info;
        }
        foreach (array_chunk($groups, self::BATCH, true) as $chunk) {
            $this->index($library, $xmp, $chunk);
        }

        $gone = $known->filter(fn ($f) => ! $f->missing && ! isset($seen[$f->path]));
        foreach ($gone->chunk(500) as $chunk) {
            DB::transaction(function () use ($library, $chunk) {
                PhotoFile::whereIn('id', $chunk->pluck('id'))->update(['missing' => true]);
                $library->touchPhotos($chunk->pluck('photo_id'));
            });
        }
        $library->update(['scanned_at' => now()]);
    }

    /** @return iterable<string, array{0: int, 1: int}> relative path => size and time */
    private function files(string $root): iterable
    {
        $directory = new RecursiveDirectoryIterator($root, FilesystemIterator::SKIP_DOTS | FilesystemIterator::CURRENT_AS_FILEINFO);
        // Links are skipped: they could lead outside the library.
        $filter = new RecursiveCallbackFilterIterator($directory, fn ($f) => ! $f->isLink() && ! str_starts_with($f->getFilename(), '.')
            && ! str_starts_with($f->getFilename(), '@'));
        foreach (new RecursiveIteratorIterator($filter, RecursiveIteratorIterator::LEAVES_ONLY, RecursiveIteratorIterator::CATCH_GET_CHILD) as $file) {
            $path = substr($file->getPathname(), strlen($root) + 1);
            if ($file->isFile() && $file->getSize() > 0 && mb_check_encoding($path) && PhotoPaths::role($path)) {
                yield $path => [$file->getSize(), $file->getMTime()];
            }
        }
    }

    private function index(Library $library, Xmp $xmp, array $groups): void
    {
        $root = $library->absoluteRoot();
        $mains = [];
        foreach ($groups as $stem => $files) {
            $mains[$stem] = collect(array_keys($files))->sortBy(fn ($p) => array_search(PhotoPaths::role($p), ['raw', 'heic', 'jpeg', 'xmp']))->first();
        }
        $meta = $this->metadata($root, array_filter($mains, fn ($p) => PhotoPaths::role($p) !== 'xmp'));

        foreach ($groups as $stem => $files) {
            $sidecar = collect(array_keys($files))->first(fn ($p) => PhotoPaths::role($p) === 'xmp');
            $judgment = null;
            if ($sidecar) {
                try {
                    $judgment = $xmp->read("$root/$sidecar");
                } catch (\Throwable $e) {
                    report($e);
                }
            }
            $new = DB::transaction(function () use ($library, $stem, $files, $mains, $meta, $sidecar, $judgment) {
                $library->newQuery()->whereKey($library->id)->lockForUpdate()->first();
                // The index ignores case; the disk may not: IMG_1 and img_1 are two photos.
                $known = PhotoFile::where('library_id', $library->id)->startingWith("$stem.")->with('photo')->get()
                    ->first(fn ($f) => str_starts_with($f->path, "$stem."));
                $photo = $known?->photo;
                $created = false;
                if (! $photo) {
                    if (PhotoPaths::role($mains[$stem]) === 'xmp') {
                        return null; // A sidecar without its photo.
                    }
                    $m = $meta[$mains[$stem]] ?? [];
                    $taken = self::date($m['DateTimeOriginal'] ?? $m['CreateDate'] ?? $m['ModifyDate'] ?? null);
                    $photo = Photo::create([
                        'library_id' => $library->id, 'name' => pathinfo($mains[$stem], PATHINFO_BASENAME),
                        'shoot_id' => $this->shoot($library, dirname($stem), $taken ?? Carbon::createFromTimestamp(reset($files)[1]))->id,
                        'captured_at' => $taken, 'camera' => mb_strcut(trim(($m['Make'] ?? '').' '.($m['Model'] ?? '')), 0, 200),
                        'width' => (int) ($m['ImageWidth'] ?? 0), 'height' => (int) ($m['ImageHeight'] ?? 0),
                        'state' => 'received', 'revision' => $library->reserveRevisions(),
                    ]);
                    $created = true;
                }
                $changedImage = false;
                foreach ($files as $path => [$size, $time]) {
                    $role = PhotoPaths::role($path);
                    PhotoFile::updateOrCreate(['library_id' => $library->id, 'path' => $path], [
                        'photo_id' => $photo->id, 'role' => $role, 'size' => $size, 'sha256' => null,
                        'modified_at' => $time, 'received_at' => now(), 'missing' => false,
                    ]);
                    $changedImage = $changedImage || $role !== 'xmp';
                }
                // A sorting made elsewhere is taken over, unless ours is newer.
                if ($judgment) {
                    $at = Carbon::createFromTimestamp($files[$sidecar][1]);
                    $old = $photo->decision;
                    if (! $old || $old->decided_at->lt($at)) {
                        Decision::updateOrCreate(['photo_id' => $photo->id], [...$judgment, 'user_id' => null, 'decided_at' => $at]);
                    }
                }
                if ($changedImage && ! $created) {
                    app(Previews::class)->forget($photo);
                    $photo->update(['preview_at' => null, 'preview_error' => null]);
                }
                $library->touchPhotos([$photo->id]);

                return $changedImage ? $photo->id : null;
            });
            if ($new) {
                ProcessOriginal::dispatch($new)->onQueue('scan');
            }
        }
    }

    /**
     * One ExifTool process per batch: starting it is the slow part. A file it
     * cannot open is an error, which must not cost the others their dates.
     */
    private function metadata(string $root, array $paths): array
    {
        if (! $paths) {
            return [];
        }
        try {
            $json = Tools::run(['exiftool', '-n', '-j', '-fast2', '-DateTimeOriginal', '-CreateDate', '-ModifyDate', '-Make', '-Model', '-ImageWidth', '-ImageHeight', '-ignoreMinorErrors',
                ...array_map(fn ($p) => "$root/$p", array_values($paths))], 600, partial: true);
        } catch (\Throwable $e) {
            report($e);

            return [];
        }
        $found = [];
        foreach (json_decode($json, true, 512, JSON_INVALID_UTF8_SUBSTITUTE) ?? [] as $row) {
            $found[substr($row['SourceFile'], strlen($root) + 1)] = $row;
        }

        return $found;
    }

    private static function date(?string $exif): ?Carbon
    {
        try {
            $date = $exif ? Carbon::createFromFormat('Y:m:d H:i:s', substr($exif, 0, 19), 'UTC') : null;

            return $date && $date->year > 1900 ? $date : null;
        } catch (\Throwable) {
            return null;
        }
    }

    /** Each folder is a shoot. */
    private function shoot(Library $library, string $folder, Carbon $date): Shoot
    {
        $name = $folder === '.' ? $library->name : $folder;

        return Shoot::firstWhere(['library_id' => $library->id, 'name' => $name])
            ?? Shoot::create(['id' => (string) Str::uuid7(), 'library_id' => $library->id, 'name' => $name,
                'shot_on' => $date->format('Y-m-d'), 'revision' => $library->reserveRevisions()]);
    }
}
