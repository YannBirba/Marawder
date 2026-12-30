<?php

namespace App\Services;

use App\Models\Library;
use App\Models\PhotoFile;
use App\Models\Shoot;

/** Paths are always computed here, never taken from the app. */
class PhotoPaths
{
    public const EXTENSIONS = [
        'raw' => ['3fr', 'arw', 'cr2', 'cr3', 'crw', 'dng', 'erf', 'fff', 'iiq', 'kdc', 'mef', 'mos', 'mrw', 'nef', 'nrw', 'orf', 'pef', 'raf', 'raw', 'rw2', 'rwl', 'sr2', 'srf', 'srw', 'x3f'],
        'jpeg' => ['jpg', 'jpeg'],
        'heic' => ['heic', 'heif', 'hif'],
        'xmp' => ['xmp'],
    ];

    public static function role(string $name): ?string
    {
        $extension = strtolower(pathinfo($name, PATHINFO_EXTENSION));
        foreach (self::EXTENSIONS as $role => $extensions) {
            if (in_array($extension, $extensions, true)) {
                return $role;
            }
        }

        return null;
    }

    /** A name every common file system accepts. */
    public static function clean(string $name): string
    {
        $name = preg_replace('/[\x00-\x1f\x7f<>:"\/\\\\|?*]+/u', '_', mb_scrub($name));
        $name = trim(mb_strcut($name, 0, 120), " .\t");

        return $name === '' ? 'untitled' : $name;
    }

    public static function folder(Shoot $shoot): string
    {
        return $shoot->shot_on->format('Y').'/'.self::clean($shoot->shot_on->format('Y-m-d').' '.$shoot->name);
    }

    /**
     * One shared base name for all files of a photo, so that a RAW file, its
     * JPEG and its XMP stay together: IMG_1.CR3 + IMG_1.JPG, then IMG_1-2.*
     *
     * @param  string[]  $names
     * @return array<string, string> file name => path
     */
    public static function reserve(Library $library, Shoot $shoot, array $names): array
    {
        $folder = self::folder($shoot);
        for ($i = 1; ; $i++) {
            $paths = [];
            foreach ($names as $name) {
                $name = self::clean($name);
                $base = pathinfo($name, PATHINFO_FILENAME).($i > 1 ? "-$i" : '');
                $paths[] = "$folder/$base.".pathinfo($name, PATHINFO_EXTENSION);
            }
            $stem = $folder.'/'.pathinfo($paths[0], PATHINFO_FILENAME).'.';
            // Compared without case: IMG_1.JPG and img_1.jpg clash on Windows shares.
            $taken = PhotoFile::where('library_id', $library->id)
                ->whereRaw('lower(left(path, ?)) = lower(?)', [mb_strlen($stem), $stem])->exists();
            if (! $taken && count(array_unique(array_map('mb_strtolower', $paths))) === count($paths)) {
                return array_combine($names, $paths);
            }
            if ($i > 9999) {
                abort(422, 'too_many_files_with_same_name');
            }
        }
    }
}
