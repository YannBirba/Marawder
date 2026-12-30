<?php

namespace App\Jobs;

use App\Models\Photo;
use App\Services\Previews;
use Illuminate\Contracts\Queue\ShouldBeUnique;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Illuminate\Support\Facades\DB;

/** Makes the previews the app could not provide. */
class ProcessOriginal implements ShouldBeUnique, ShouldQueue
{
    use Queueable;

    public int $tries = 2;

    public int $timeout = 300;

    public int $uniqueFor = 3600;

    public function __construct(public string $photoId) {}

    public function uniqueId(): string
    {
        return $this->photoId;
    }

    public function handle(Previews $previews): void
    {
        $photo = Photo::with('files.library', 'library')->find($this->photoId);
        if (! $photo || $photo->preview_at) {
            return;
        }
        try {
            $previews->build($photo);
            $result = ['preview_at' => now(), 'preview_error' => null];
        } catch (\Throwable $e) {
            // The original is safe; only its preview is missing.
            report($e);
            $result = ['preview_error' => 'no_preview'];
        }
        DB::transaction(function () use ($photo, $result) {
            $photo->update($result);
            $photo->library->touchPhotos([$photo->id]);
        });
        if ($photo->preview_at) {
            AnalyzePhoto::dispatchIfEnabled($photo);
        }
    }
}
