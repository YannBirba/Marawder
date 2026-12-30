<?php

namespace App\Jobs;

use App\Models\Analysis;
use App\Models\Photo;
use App\Models\ServerFeature;
use App\Services\Vision;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Illuminate\Support\Facades\DB;

/** Suggestions only: this job never touches a decision. */
class AnalyzePhoto implements ShouldQueue
{
    use Queueable;

    public int $tries = 3;

    public int $timeout = 90;

    public array $backoff = [30, 300];

    public function __construct(public string $photoId)
    {
        $this->onQueue('heavy');
    }

    public static function dispatchIfEnabled(Photo $photo): void
    {
        if (app(Vision::class)->available() && ServerFeature::enabled('faces')) {
            self::dispatch($photo->id);
        }
    }

    public function handle(Vision $vision): void
    {
        $photo = Photo::with('library')->find($this->photoId);
        if (! $photo || ! is_file($photo->previewPath('screen')) || ! ServerFeature::enabled('faces')) {
            return;
        }
        $eyes = ServerFeature::enabled('eyes');
        $r = $vision->analyze($photo->previewPath('screen'), $eyes);

        DB::transaction(function () use ($photo, $r, $eyes) {
            $photo->library->newQuery()->whereKey($photo->library_id)->lockForUpdate()->first();
            Analysis::where('photo_id', $photo->id)->where('source', 'server')->delete();
            Analysis::create([
                'photo_id' => $photo->id, 'source' => 'server', 'model_version' => $r['model_version'],
                'sharpness' => $r['best_score'], 'exposure' => $r['exposure'], 'faces' => count($r['faces']),
                'eyes_closed' => $eyes ? in_array('eyes_closed', $r['reasons'], true) : null, 'reasons' => $r['reasons'],
            ]);
            $changed = [$photo->id];
            if ($photo->stack_id && $eyes) {
                $changed = [...$changed, ...$this->pickBest($photo)];
            }
            $photo->library->touchPhotos($changed);
        });
    }

    /** Once a whole burst is analyzed, suggests its best photo. */
    private function pickBest(Photo $photo): array
    {
        $ids = Photo::where('library_id', $photo->library_id)->where('stack_id', $photo->stack_id)->where('state', '!=', 'trashed')->pluck('id');
        $all = Analysis::whereIn('photo_id', $ids)->where('source', 'server')->get();
        if ($ids->count() < 2 || $all->count() < $ids->count()) {
            return [];
        }
        $best = $all->sortBy([fn ($a, $b) => count($a->reasons) <=> count($b->reasons), fn ($a, $b) => $b->sharpness <=> $a->sharpness])->first();
        $changed = [];
        foreach ($all as $a) {
            if ($a->best_in_stack !== ($a->id === $best->id)) {
                $a->update(['best_in_stack' => $a->id === $best->id]);
                $changed[] = $a->photo_id;
            }
        }

        return $changed;
    }
}
