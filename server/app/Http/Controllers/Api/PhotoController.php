<?php

namespace App\Http\Controllers\Api;

use App\Jobs\RunExportItem;
use App\Models\Export;
use App\Models\Photo;
use App\Models\ServerFeature;
use App\Models\Share;
use App\Services\Access;
use App\Services\Previews;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;
use Symfony\Component\HttpFoundation\BinaryFileResponse;

class PhotoController
{
    public function preview(Request $request, Previews $previews, string $photo, string $size): BinaryFileResponse
    {
        $photo = Access::photo($request->user(), $photo, 'viewer');
        $path = $photo->previewPath($size);
        if ($size === 'full') {
            abort_if(! is_file($path) && in_array($photo->state, ['announced', 'not_sent']), 404, 'original_not_received');
            try {
                $previews->fullJpeg($photo);
            } catch (\Throwable $e) {
                report($e);
                abort(404, 'no_preview');
            }
        }
        abort_unless(is_file($path), 404, 'no_preview');

        return self::jpeg($path);
    }

    public static function jpeg(string $path): BinaryFileResponse
    {
        return response()->file($path, [
            'Content-Type' => 'image/jpeg', 'X-Content-Type-Options' => 'nosniff', 'Cache-Control' => 'private, max-age=3600',
        ])->setAutoEtag();
    }

    /** Files stay in place until the delay ends, so restoring changes nothing. */
    public function trash(Request $request, string $library): array
    {
        $library = Access::library($request->user(), $library, 'owner');
        abort_unless($library->kind === 'managed' || $library->can_delete, 403, 'deletion_not_allowed');
        $ids = $this->ids($request);

        return DB::transaction(function () use ($library, $ids) {
            $library->newQuery()->whereKey($library->id)->lockForUpdate()->first();
            $found = $library->photos()->whereIn('id', $ids)->where('state', '!=', 'trashed')->pluck('id');
            Photo::whereIn('id', $found)->update([
                'state_before_trash' => DB::raw('state'), 'state' => 'trashed', 'trashed_at' => now(),
            ]);
            $library->touchPhotos($found);

            return ['changed' => $found, 'deleted_after_days' => $library->trash_days];
        });
    }

    public function restore(Request $request, string $library): array
    {
        $library = Access::library($request->user(), $library, 'owner');
        $ids = $this->ids($request);

        return DB::transaction(function () use ($library, $ids) {
            $library->newQuery()->whereKey($library->id)->lockForUpdate()->first();
            $found = $library->photos()->whereIn('id', $ids)->where('state', 'trashed')->pluck('id');
            Photo::whereIn('id', $found)->update([
                'state' => DB::raw('state_before_trash'), 'state_before_trash' => null, 'trashed_at' => null,
            ]);
            $library->touchPhotos($found);

            return ['changed' => $found];
        });
    }

    public function export(Request $request, string $library): array
    {
        $library = Access::library($request->user(), $library, 'sorter');
        $kind = $request->validate(['kind' => ['required', Rule::in(['xmp', 'immich', 'jpeg'])]])['kind'];
        $ids = $this->ids($request);
        abort_if($kind === 'xmp' && $library->kind === 'external' && ! $library->can_write_xmp, 403, 'xmp_not_allowed');
        abort_if($kind === 'immich' && ! ($library->immich_url && $library->immich_key), 422, 'immich_not_configured');
        abort_if($kind === 'jpeg' && ! ServerFeature::enabled('editing'), 422, 'feature_disabled');

        $export = DB::transaction(function () use ($library, $kind, $ids, $request) {
            $found = $library->photos()->whereIn('id', $ids)->where('state', 'received')->pluck('id');
            abort_if($found->isEmpty(), 422, 'no_received_photo');
            $export = Export::create(['library_id' => $library->id, 'user_id' => $request->user()->id, 'kind' => $kind]);
            DB::table('export_items')->insert($found->map(fn ($id) => ['export_id' => $export->id, 'photo_id' => $id])->all());

            return $export;
        });
        foreach ($export->photos()->pluck('photos.id') as $id) {
            RunExportItem::dispatch($export->id, $id);
        }

        return $this->describe($export);
    }

    /** What the app polls for "export ready" and "AI analysis finished". */
    public function activity(Request $request, string $library): array
    {
        $library = Access::library($request->user(), $library, 'viewer');
        $enabled = ServerFeature::enabled('faces');

        return [
            'exports' => Export::where('library_id', $library->id)->latest()->limit(20)->get()->map(fn ($e) => $this->describe($e)),
            'analysis' => ! $enabled ? [] : DB::table('photos')->where('photos.library_id', $library->id)
                ->whereNotNull('preview_at')->where('state', '!=', 'trashed')
                ->where('photos.created_at', '>', now()->subDays(30))
                ->groupBy('shoot_id')->selectRaw("shoot_id, count(*) as total,
                    count(*) filter (where exists (select 1 from analyses a where a.photo_id = photos.id and a.source = 'server')) as done")->get(),
        ];
    }

    public function retryExport(Request $request, string $export): array
    {
        abort_unless(Str::isUuid($export), 404);
        $export = Export::findOrFail($export);
        Access::library($request->user(), $export->library_id, 'sorter');
        $failed = DB::table('export_items')->where('export_id', $export->id)->where('state', 'failed')->pluck('photo_id');
        DB::table('export_items')->where('export_id', $export->id)->where('state', 'failed')->update(['state' => 'pending', 'error' => null]);
        foreach ($failed as $id) {
            RunExportItem::dispatch($export->id, $id);
        }

        return $this->describe($export);
    }

    public function exportedJpeg(Request $request, string $export, string $photo): BinaryFileResponse
    {
        abort_unless(Str::isUuid($export) && Str::isUuid($photo), 404);
        $export = Export::where('kind', 'jpeg')->findOrFail($export);
        Access::library($request->user(), $export->library_id, 'viewer');
        $item = $export->photos()->wherePivot('state', 'done')->findOrFail($photo);
        $path = RunExportItem::jpegPath($export->id, $item->id);
        abort_unless(is_file($path), 404, 'export_expired');

        return self::jpeg($path)->setContentDisposition('attachment', $item->id.'.jpg');
    }

    private function describe(Export $export): array
    {
        $items = DB::table('export_items')->where('export_id', $export->id)->get(['photo_id', 'state', 'error']);

        return [
            'id' => $export->id, 'kind' => $export->kind, 'created_at' => $export->created_at->toIso8601ZuluString(),
            'total' => $items->count(), 'done' => $items->where('state', 'done')->count(),
            'failed' => $items->where('state', 'failed')->map(fn ($i) => ['photo_id' => $i->photo_id, 'error' => $i->error])->values(),
        ];
    }

    public function share(Request $request, string $library): array
    {
        $library = Access::library($request->user(), $library, 'sorter');
        $data = $request->validate([
            'title' => 'required|string|max:200', 'expires_in_days' => 'required|integer|between:1,365',
            'password' => 'nullable|string|min:4|max:200',
        ]);
        $ids = $this->ids($request);
        $token = Str::random(40);
        $share = DB::transaction(function () use ($library, $data, $ids, $token, $request) {
            $found = $library->photos()->whereIn('id', $ids)->whereNotNull('preview_at')->where('state', '!=', 'trashed')
                ->orderBy('captured_at')->orderBy('name')->pluck('id');
            abort_if($found->isEmpty(), 422, 'no_photo_to_share');
            $share = Share::create([
                'library_id' => $library->id, 'user_id' => $request->user()->id, 'title' => $data['title'],
                'token_hash' => hash('sha256', $token), 'password' => $data['password'] ?? null,
                'expires_at' => now()->addDays((int) $data['expires_in_days']),
            ]);
            DB::table('share_items')->insert($found->map(fn ($id, $i) => ['share_id' => $share->id, 'photo_id' => $id, 'position' => $i])->all());

            return $share;
        });

        // The link is shown once: only its hash is stored.
        return ['id' => $share->id, 'url' => url("/g/$token"), 'expires_at' => $share->expires_at->toIso8601ZuluString()];
    }

    public function shares(Request $request, string $library): array
    {
        $library = Access::library($request->user(), $library, 'sorter');

        return ['shares' => Share::where('library_id', $library->id)->withCount('photos')->latest()->get()->map(fn ($s) => [
            'id' => $s->id, 'title' => $s->title, 'photos' => $s->photos_count, 'has_password' => $s->password !== null,
            'expires_at' => $s->expires_at->toIso8601ZuluString(),
        ])];
    }

    public function unshare(Request $request, string $share): array
    {
        abort_unless(Str::isUuid($share), 404);
        $share = Share::findOrFail($share);
        Access::library($request->user(), $share->library_id, 'sorter');
        $share->delete();

        return ['ok' => true];
    }

    private function ids(Request $request): array
    {
        return $request->validate(['photo_ids' => 'required|array|min:1|max:5000', 'photo_ids.*' => 'uuid|distinct'])['photo_ids'];
    }
}
