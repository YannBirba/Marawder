<?php

namespace App\Http\Controllers\Api;

use App\Jobs\AnalyzePhoto;
use App\Jobs\ProcessOriginal;
use App\Models\Photo;
use App\Models\PhotoFile;
use App\Models\Shoot;
use App\Services\Access;
use App\Services\PhotoPaths;
use App\Services\Previews;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\File;
use Illuminate\Validation\Rule;

class UploadController
{
    /** Declares photos before their files. Safe to replay. */
    public function announce(Request $request, string $library): array
    {
        $library = Access::library($request->user(), $library, 'sorter');
        abort_unless($library->kind === 'managed', 422, 'library_is_external');
        $data = $request->validate([
            'shoot.id' => 'required|uuid',
            'shoot.name' => 'required|string|max:200',
            'shoot.shot_on' => 'required|date_format:Y-m-d',
            'photos' => 'required|array|min:1|max:200',
            'photos.*.id' => 'required|uuid|distinct',
            'photos.*.stack_id' => 'nullable|uuid',
            'photos.*.name' => 'required|string|max:200',
            'photos.*.captured_at' => 'nullable|date',
            'photos.*.camera' => 'nullable|string|max:200',
            'photos.*.width' => 'integer|between:0,100000',
            'photos.*.height' => 'integer|between:0,100000',
            'photos.*.files' => 'required|array|min:1|max:3',
            'photos.*.files.*.id' => 'required|uuid|distinct',
            'photos.*.files.*.name' => 'required|string|max:200',
            'photos.*.files.*.size' => 'required|integer|min:1|max:'.config('marawder.max_file_bytes'),
            'photos.*.files.*.sha256' => ['required', 'regex:/^[0-9a-f]{64}$/'],
        ]);

        return DB::transaction(function () use ($library, $data) {
            $library->newQuery()->whereKey($library->id)->lockForUpdate()->first();
            $shoot = Shoot::find($data['shoot']['id']);
            abort_if($shoot && $shoot->library_id !== $library->id, 409, 'identifier_already_used');
            $shoot ??= Shoot::create([...$data['shoot'], 'library_id' => $library->id, 'revision' => $library->reserveRevisions()]);

            $answer = [];
            foreach ($data['photos'] as $p) {
                foreach ($p['files'] as $f) {
                    abort_if(in_array(PhotoPaths::role($f['name']), [null, 'xmp'], true), 422, 'unsupported_file_type');
                }
                $existing = Photo::find($p['id']);
                abort_if($existing && $existing->library_id !== $library->id, 409, 'identifier_already_used');
                // Same content under another identifier: the app adopts ours.
                $existing ??= Photo::where('library_id', $library->id)->whereHas('files',
                    fn ($q) => $q->where('role', '!=', 'xmp')->whereIn('sha256', array_column($p['files'], 'sha256')))->first();
                $existing ? $this->checkStillThere($library, $existing) : $existing = $this->create($library, $shoot, $p);
                $answer[$p['id']] = $existing->load('files', 'decision', 'edit', 'analyses')->toSync();
            }

            return ['photos' => $answer, 'shoot_id' => $shoot->id];
        });
    }

    /**
     * The app is about to say that the card can be erased: a file removed from
     * the disk by hand must be asked for again, whatever the database says.
     */
    private function checkStillThere($library, Photo $photo): void
    {
        $lost = $photo->files()->where('role', '!=', 'xmp')->whereNotNull('received_at')->get()
            ->reject(fn (PhotoFile $f) => @filesize($f->setRelation('library', $library)->absolutePath()) === $f->size);
        if ($lost->isEmpty()) {
            return;
        }
        PhotoFile::whereIn('id', $lost->pluck('id'))->update(['received_at' => null]);
        Photo::whereKey($photo->id)->where('state', 'received')->update(['state' => 'announced']);
        $library->touchPhotos([$photo->id]);
        $photo->refresh();
    }

    private function create($library, Shoot $shoot, array $p): Photo
    {
        $photo = Photo::create([
            'id' => $p['id'], 'library_id' => $library->id, 'shoot_id' => $shoot->id, 'stack_id' => $p['stack_id'] ?? null,
            'name' => PhotoPaths::clean($p['name']), 'captured_at' => $p['captured_at'] ?? null, 'camera' => $p['camera'] ?? '',
            'width' => $p['width'] ?? 0, 'height' => $p['height'] ?? 0, 'revision' => $library->reserveRevisions(),
        ]);
        $names = array_column($p['files'], 'name');
        abort_if(count(array_unique(array_map('mb_strtolower', $names))) !== count($names), 422, 'duplicate_file_names');
        $paths = PhotoPaths::reserve($library, $shoot, $names);
        foreach ($p['files'] as $f) {
            abort_if(PhotoFile::whereKey($f['id'])->exists(), 409, 'identifier_already_used');
            PhotoFile::create([
                'id' => $f['id'], 'photo_id' => $photo->id, 'library_id' => $library->id,
                'role' => PhotoPaths::role($f['name']), 'path' => $paths[$f['name']], 'size' => $f['size'], 'sha256' => $f['sha256'],
            ]);
        }

        return $photo->refresh();
    }

    public function states(Request $request, string $library): array
    {
        $library = Access::library($request->user(), $library, 'sorter');
        $data = $request->validate([
            'photo_ids' => 'required|array|max:1000', 'photo_ids.*' => 'uuid',
            'state' => ['required', Rule::in(['announced', 'not_sent'])],
        ]);

        return DB::transaction(function () use ($library, $data) {
            $ids = $library->photos()->whereIn('id', $data['photo_ids'])
                ->whereIn('state', ['announced', 'not_sent'])->where('state', '!=', $data['state'])->pluck('id');
            Photo::whereIn('id', $ids)->update(['state' => $data['state']]);
            $library->touchPhotos($ids);

            return ['changed' => $ids];
        });
    }

    /** Small previews made by the app, sent before the originals. */
    public function preview(Request $request, string $photo, string $size): array
    {
        $photo = Access::photo($request->user(), $photo, 'sorter');
        [$tmp] = $this->receive($request, 10 * 1024 * 1024, null);
        try {
            $info = @getimagesize($tmp);
            abort_unless($info && $info[2] === IMAGETYPE_JPEG && max($info[0], $info[1]) <= 4096, 422, 'not_a_jpeg_preview');
            $path = $photo->previewPath($size);
            File::ensureDirectoryExists(dirname($path));
            rename($tmp, $path);
        } finally {
            @unlink($tmp);
        }
        if (! $photo->preview_at && is_file($photo->previewPath('thumb')) && is_file($photo->previewPath('screen'))) {
            DB::transaction(function () use ($photo) {
                $photo->update(['preview_at' => now(), 'preview_error' => null]);
                $photo->library->touchPhotos([$photo->id]);
            });
            AnalyzePhoto::dispatchIfEnabled($photo);
        }

        return ['ok' => true];
    }

    /** One original, one request. A cut connection means sending it again. */
    public function content(Request $request, string $file): array
    {
        $file = PhotoFile::findOrFail($file);
        $photo = Access::photo($request->user(), $file->photo_id, 'sorter');
        $file->setRelation('library', $photo->library);
        if ($file->received_at) {
            return ['status' => 'already_received'];
        }
        abort_if($photo->state === 'trashed', 409, 'photo_in_trash');

        [$tmp, $hash] = $this->receive($request, $file->size, $file->size);
        try {
            abort_unless(hash_equals($file->sha256, $hash), 422, 'hash_mismatch');
            $target = $file->absolutePath();
            File::ensureDirectoryExists(dirname($target));
            DB::transaction(function () use ($file, $photo, $tmp, $target) {
                $photo->library->newQuery()->whereKey($photo->library_id)->lockForUpdate()->first();
                if (PhotoFile::whereKey($file->id)->value('received_at')) {
                    return;
                }
                rename($tmp, $target) || abort(500, 'cannot_store_file');
                $file->update(['received_at' => now(), 'modified_at' => filemtime($target)]);
                // Received means every file of the photo is safe.
                if (! $photo->files()->where('role', '!=', 'xmp')->whereNull('received_at')->exists()) {
                    Photo::whereKey($photo->id)->whereIn('state', ['announced', 'not_sent'])->update(['state' => 'received']);
                }
                $photo->library->touchPhotos([$photo->id]);
            });
        } finally {
            @unlink($tmp);
        }
        ProcessOriginal::dispatch($photo->id);

        return ['status' => 'received'];
    }

    /** @return array{0: string, 1: string} temporary path and SHA-256 */
    private function receive(Request $request, int $max, ?int $exact): array
    {
        $length = $request->header('Content-Length');
        abort_if($length !== null && ((int) $length > $max || ($exact && (int) $length !== $exact)), 422, 'wrong_size');
        $folder = config('marawder.data').'/incoming';
        File::ensureDirectoryExists($folder);
        abort_if(disk_free_space($folder) - $max < config('marawder.reserve_bytes'), 507, 'server_disk_full');

        $tmp = $folder.'/'.bin2hex(random_bytes(12)).'.part';
        $in = $request->getContent(true);
        $out = fopen($tmp, 'xb');
        $hash = hash_init('sha256');
        $size = 0;
        try {
            while (! feof($in)) {
                $chunk = fread($in, 1 << 20);
                if ($chunk === false) {
                    break;
                }
                $size += strlen($chunk);
                abort_if($size > $max, 422, 'wrong_size');
                hash_update($hash, $chunk);
                fwrite($out, $chunk) === strlen($chunk) || abort(507, 'server_disk_full');
            }
            abort_if($size === 0 || ($exact && $size !== $exact), 422, 'wrong_size');
            // On disk for real before the app is told the card can be erased.
            fsync($out) || abort(500, 'cannot_store_file');
        } catch (\Throwable $e) {
            @unlink($tmp);
            throw $e;
        } finally {
            fclose($out);
        }

        return [$tmp, hash_final($hash)];
    }
}
