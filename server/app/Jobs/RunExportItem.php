<?php

namespace App\Jobs;

use App\Models\Export;
use App\Models\Photo;
use App\Services\Developer;
use App\Services\Immich;
use App\Services\Xmp;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\File;

/** One photo of an export. Running it twice gives the same result. */
class RunExportItem implements ShouldQueue
{
    use Queueable;

    public int $tries = 3;

    public int $timeout = 600;

    public array $backoff = [10, 60];

    public function __construct(public string $exportId, public string $photoId)
    {
        $this->onQueue('heavy');
    }

    public static function jpegPath(string $export, string $photo): string
    {
        return config('marawder.data')."/exports/$export/$photo.jpg";
    }

    public function handle(Xmp $xmp, Developer $developer, Immich $immich): void
    {
        $item = $this->item()->first();
        $export = Export::find($this->exportId);
        $photo = Photo::with('files.library', 'library', 'decision', 'edit')->find($this->photoId);
        if (! $item || $item->state === 'done' || ! $export || ! $photo) {
            return;
        }
        match ($export->kind) {
            'xmp' => $xmp->write($photo),
            'immich' => $immich->send($photo),
            'jpeg' => $this->jpeg($developer, $photo),
        };
        $this->item()->update(['state' => 'done', 'error' => null]);
    }

    private function jpeg(Developer $developer, Photo $photo): void
    {
        $path = self::jpegPath($this->exportId, $photo->id);
        File::ensureDirectoryExists(dirname($path));
        $developer->export($photo, $path);
    }

    public function failed(?\Throwable $e): void
    {
        $known = ['xmp_not_allowed', 'original_missing', 'immich_unreachable', 'immich_refused'];
        $this->item()->update(['state' => 'failed', 'error' => in_array($e?->getMessage(), $known, true) ? $e->getMessage() : 'failed']);
    }

    private function item()
    {
        return DB::table('export_items')->where('export_id', $this->exportId)->where('photo_id', $this->photoId);
    }
}
