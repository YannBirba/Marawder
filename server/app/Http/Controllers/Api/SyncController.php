<?php

namespace App\Http\Controllers\Api;

use App\Models\Decision;
use App\Models\Edit;
use App\Models\Shoot;
use App\Services\Access;
use Illuminate\Http\Request;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;

class SyncController
{
    /** Everything that changed after a revision, oldest first. */
    public function changes(Request $request, string $library): array
    {
        $library = Access::library($request->user(), $library, 'viewer');
        $data = $request->validate(['since' => 'integer|min:0', 'limit' => 'integer|min:1|max:1000']);
        $since = (int) ($data['since'] ?? 0);
        $limit = (int) ($data['limit'] ?? 500);

        // Read first: a change landing during this request comes with the next one.
        $head = (int) $library->newQuery()->whereKey($library->id)->value('revision');
        $range = fn ($q) => $q->where('revision', '>', $since)->where('revision', '<=', $head)->orderBy('revision')->limit($limit);
        $shoots = $range($library->shoots())->get();
        $photos = $range($library->photos())->with('files', 'decision', 'edit', 'analyses')->get();
        $deleted = $range(DB::table('deleted_photos')->where('library_id', $library->id))->get();

        // A list cut by the limit bounds the whole page.
        $upTo = $head;
        foreach ([$shoots, $photos, $deleted] as $list) {
            if ($list->count() === $limit) {
                $upTo = min($upTo, (int) $list->last()->revision);
            }
        }
        $page = fn ($list) => $list->where('revision', '<=', $upTo)->values();

        return [
            'shoots' => $page($shoots)->map->only(['id', 'name', 'shot_on', 'revision'])
                ->map(fn ($s) => [...$s, 'shot_on' => $s['shot_on']->format('Y-m-d')]),
            'photos' => $page($photos)->map->toSync(),
            'deleted' => $page($deleted)->pluck('photo_id'),
            'revision' => $upTo,
            'has_more' => $upTo < $head,
        ];
    }

    /** The most recent decision wins, whatever the order of arrival. */
    public function decisions(Request $request, string $library): array
    {
        $library = Access::library($request->user(), $library, 'sorter');
        $items = $request->validate([
            'decisions' => 'required|array|max:500',
            'decisions.*.photo_id' => 'required|uuid|distinct',
            'decisions.*.verdict' => ['required', Rule::in(['undecided', 'keep', 'reject'])],
            'decisions.*.stars' => 'required|integer|between:0,5',
            'decisions.*.color' => ['required', Rule::in(['none', 'red', 'yellow', 'green', 'blue', 'purple'])],
            'decisions.*.decided_at' => 'required|date',
        ])['decisions'];

        return DB::transaction(function () use ($library, $items, $request) {
            // Taking the library lock first keeps two devices from interleaving.
            $library->newQuery()->whereKey($library->id)->lockForUpdate()->first();
            $ids = array_column($items, 'photo_id');
            $known = $library->photos()->whereIn('id', $ids)->pluck('id')->flip();
            $current = Decision::whereIn('photo_id', $ids)->get()->keyBy('photo_id');
            $changed = [];
            foreach ($items as $item) {
                if (! isset($known[$item['photo_id']])) {
                    continue;
                }
                $at = Carbon::parse($item['decided_at'])->min(now());
                $old = $current[$item['photo_id']] ?? null;
                if ($old && $old->decided_at->gte($at)) {
                    continue;
                }
                Decision::updateOrCreate(['photo_id' => $item['photo_id']], [
                    'verdict' => $item['verdict'], 'stars' => $item['stars'], 'color' => $item['color'],
                    'user_id' => $request->user()->id, 'decided_at' => $at,
                ]);
                $changed[] = $item['photo_id'];
            }
            $library->touchPhotos($changed);

            return ['applied' => $changed, 'unknown' => array_values(array_filter($ids, fn ($id) => ! isset($known[$id])))];
        });
    }

    public function edit(Request $request, string $photo): array
    {
        $photo = Access::photo($request->user(), $photo, 'sorter');
        $data = $request->validate([
            'exposure' => 'required|numeric|between:-5,5',
            'temperature' => 'required|integer|between:-100,100',
            'tint' => 'required|integer|between:-100,100',
            'crop_x' => 'required|numeric|between:0,1',
            'crop_y' => 'required|numeric|between:0,1',
            'crop_w' => 'required|numeric|between:0.01,1',
            'crop_h' => 'required|numeric|between:0.01,1',
            'angle' => 'required|numeric|between:-45,45',
        ]);
        abort_if($data['crop_x'] + $data['crop_w'] > 1.00001 || $data['crop_y'] + $data['crop_h'] > 1.00001, 422, 'crop_outside_image');
        DB::transaction(function () use ($photo, $data) {
            Edit::updateOrCreate(['photo_id' => $photo->id], $data);
            $photo->library->touchPhotos([$photo->id]);
        });

        return ['ok' => true];
    }

    public function resetEdit(Request $request, string $photo): array
    {
        $photo = Access::photo($request->user(), $photo, 'sorter');
        DB::transaction(function () use ($photo) {
            $photo->edit()->delete();
            $photo->library->touchPhotos([$photo->id]);
        });

        return ['ok' => true];
    }

    /** The name changes, the folder on disk stays: other programs may use it. */
    public function renameShoot(Request $request, string $library, string $shoot): array
    {
        $library = Access::library($request->user(), $library, 'sorter');
        $data = $request->validate(['name' => 'required|string|max:200']);
        DB::transaction(function () use ($library, $shoot, $data) {
            $found = Shoot::where('library_id', $library->id)->findOrFail($shoot);
            $found->update(['name' => $data['name'], 'revision' => $library->reserveRevisions()]);
        });

        return ['ok' => true];
    }
}
