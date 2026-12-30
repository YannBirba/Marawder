<?php

namespace App\Services;

use App\Models\Photo;
use App\Models\ServerFeature;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\File;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Process;
use RuntimeException;

/** Scheduled work, also available from the administration. */
class Maintenance
{
    /** Files first, then the row: an interrupted deletion simply starts again. */
    public function purgeTrash(): int
    {
        $count = 0;
        $due = Photo::query()->join('libraries', 'libraries.id', '=', 'photos.library_id')->where('photos.state', 'trashed')
            ->whereRaw("photos.trashed_at < now() - libraries.trash_days * interval '1 day'")
            ->select('photos.*')->with('files.library', 'library')->lazyById(200, 'photos.id', 'id');
        foreach ($due as $photo) {
            if ($photo->library->kind === 'external' && ! $photo->library->can_delete) {
                continue;
            }
            $done = DB::transaction(function () use ($photo) {
                $photo->library->newQuery()->whereKey($photo->library_id)->lockForUpdate()->first();
                // Restored in the meantime?
                if (! Photo::whereKey($photo->id)->where('state', 'trashed')->exists()) {
                    return false;
                }
                foreach ($photo->files as $file) {
                    $path = $file->absolutePath();
                    if ($file->received_at && is_file($path) && ! @unlink($path)) {
                        throw new RuntimeException("Cannot delete a file of photo {$photo->id}");
                    }
                }
                app(Previews::class)->forget($photo);
                DB::table('deleted_photos')->insert([
                    'photo_id' => $photo->id, 'library_id' => $photo->library_id, 'revision' => $photo->library->reserveRevisions(),
                ]);
                $photo->delete();

                return true;
            });
            $count += $done ? 1 : 0;
        }

        return $count;
    }

    public function backupFolder(): string
    {
        return config('marawder.data').'/backups';
    }

    /** @return string path of the backup */
    public function backup(): string
    {
        File::ensureDirectoryExists($this->backupFolder(), 0700);
        $db = config('database.connections.pgsql');
        $path = $this->backupFolder().'/marawder-'.now()->format('Y-m-d-His').'.dump';
        $result = Process::timeout(1800)->env(['PGPASSWORD' => $db['password']])->run([
            config('marawder.tools.pg_dump'), '-Fc', '-h', $db['host'], '-p', (string) $db['port'], '-U', $db['username'],
            '--exclude-table-data=jobs', '--exclude-table-data=sessions', '--exclude-table-data=cache*', '-f', "$path.tmp", $db['database'],
        ]);
        if ($result->failed()) {
            @unlink("$path.tmp");
            throw new RuntimeException('Database backup failed: '.mb_strcut($result->errorOutput(), 0, 500));
        }
        // It holds password hashes.
        chmod("$path.tmp", 0600);
        rename("$path.tmp", $path);
        foreach (array_slice($this->backups(), config('marawder.backups_kept')) as $old) {
            unlink($old);
        }

        return $path;
    }

    /** @return string[] newest first */
    public function backups(): array
    {
        $files = glob($this->backupFolder().'/marawder-*.dump') ?: [];
        rsort($files);

        return $files;
    }

    public function lastBackupAge(): ?int
    {
        $last = $this->backups()[0] ?? null;

        return $last ? time() - filemtime($last) : null;
    }

    /** Asks GitHub for the latest version number. Sends nothing about this server. */
    public function checkUpdates(): void
    {
        if (! config('marawder.check_updates')) {
            return;
        }
        $response = Http::timeout(15)->withUserAgent('Marawder')->get(config('marawder.releases'));
        if ($response->ok()) {
            Cache::forever('latest_version', ltrim((string) $response->json('tag_name'), 'v'));
        }
    }

    public function availableUpdate(): ?string
    {
        $latest = Cache::get('latest_version');

        return $latest && version_compare($latest, config('marawder.version'), '>') ? $latest : null;
    }

    /** Leftovers of interrupted uploads, old exports, used codes. */
    public function tidy(): void
    {
        $data = config('marawder.data');
        foreach (glob("$data/incoming/*.part") ?: [] as $file) {
            if (filemtime($file) < time() - 86400) {
                @unlink($file);
            }
        }
        foreach (glob("$data/exports/*", GLOB_ONLYDIR) ?: [] as $folder) {
            if (filemtime($folder) < time() - 7 * 86400) {
                File::deleteDirectory($folder);
            }
        }
        // Once a day: with a large library, this folder holds many files.
        if (Cache::add('previews_tidied', true, 86400)) {
            foreach (File::isDirectory("$data/previews") ? File::directories("$data/previews") : [] as $folder) {
                foreach (glob("$folder/*-full.jpg*") ?: [] as $file) {
                    if (filemtime($file) < time() - 7 * 86400) {
                        @unlink($file);
                    }
                }
            }
        }
        DB::table('pairing_codes')->where('expires_at', '<', now()->subDay())->delete();
        DB::table('invitations')->where('expires_at', '<', now()->subDays(30))->delete();
        DB::table('shares')->where('expires_at', '<', now()->subDays(30))->delete();
    }

    /** Runs each heavy feature once and recommends it if fast enough. */
    public function measureFeatures(): void
    {
        foreach (ServerFeature::NAMES as $name) {
            $limit = ['editing' => 20000, 'faces' => 2000, 'eyes' => 1000][$name];
            try {
                $ms = $name === 'editing' ? $this->measureEditing() : $this->measureVision($name);
                $values = ['measured_ms' => $ms, 'recommended' => $ms <= $limit, 'note' => $ms <= $limit ? null : 'too_slow'];
            } catch (\Throwable $e) {
                report($e);
                $values = ['measured_ms' => null, 'recommended' => false,
                    'note' => $name !== 'editing' && ! app(Vision::class)->available() ? 'vision_not_installed' : 'test_failed'];
            }
            ServerFeature::updateOrCreate(['name' => $name], [...$values, 'measured_at' => now()]);
        }
        $faces = ServerFeature::find('faces');
        if (! $faces->recommended) {
            ServerFeature::whereKey('eyes')->update(['recommended' => false, 'note' => $faces->note]);
        }
    }

    /** Develops a synthetic 24-megapixel DNG, the size of a common camera. */
    private function measureEditing(): int
    {
        $folder = config('marawder.data').'/incoming';
        File::ensureDirectoryExists($folder);
        $dng = "$folder/bench-".bin2hex(random_bytes(4)).'.dng';
        try {
            SampleDng::write($dng, 6000, 4000);
            $start = hrtime(true);
            Tools::run(['dcraw', '-w', '-4', '-T', '-o', '1', '-Z', "$dng.tif", $dng], 120);
            Tools::run(['convert', "tiff:$dng.tif", '-set', 'colorspace', 'RGB', '-evaluate', 'multiply', '1.2',
                '-colorspace', 'sRGB', '-depth', '8', '-quality', '92', "jpeg:$dng.jpg"], 120, 3000);

            return intdiv(hrtime(true) - $start, 1_000_000);
        } finally {
            foreach (['', '.tif', '.jpg'] as $end) {
                @unlink($dng.$end);
            }
        }
    }

    private function measureVision(string $name): int
    {
        if (! app(Vision::class)->available()) {
            throw new RuntimeException('Vision is not installed');
        }

        return (int) ceil(Http::timeout(60)->get(rtrim(config('marawder.vision_url'), '/').'/bench')->throw()->json($name));
    }

    /** @return array<string, bool> */
    public function health(): array
    {
        $checks = [];
        try {
            DB::select('select 1');
            $checks['database'] = true;
            $oldest = DB::table('jobs')->whereNull('reserved_at')->where('queue', 'default')->min('available_at');
            $checks['queue'] = $oldest === null || $oldest > time() - 900;
        } catch (\Throwable) {
            $checks['database'] = $checks['queue'] = false;
        }
        File::ensureDirectoryExists(config('marawder.data'));
        $probe = config('marawder.data').'/.health';
        $checks['disk'] = @file_put_contents($probe, (string) time()) !== false && disk_free_space(config('marawder.data')) > config('marawder.reserve_bytes');
        $age = $this->lastBackupAge();
        // A new server has two days before a missing backup counts.
        $young = $checks['database'] && ! DB::table('users')->where('created_at', '<', now()->subDays(2))->exists();
        $checks['backup'] = $age === null ? $young : $age < 2 * 86400;

        return $checks;
    }
}
