<?php

namespace Tests\Feature;

use App\Jobs\ScanLibrary;
use App\Models\Decision;
use App\Models\Photo;
use App\Models\PhotoFile;
use App\Services\Xmp;
use Illuminate\Support\Facades\File;
use Illuminate\Support\Facades\Process;
use Tests\TestCase;

class ScanTest extends TestCase
{
    private string $root;

    private function external(array $values = [])
    {
        $this->root = $this->data.'/mine';
        File::makeDirectory($this->root.'/Trip', recursive: true);
        file_put_contents($this->root.'/Trip/IMG_1.DNG', $this->dng());
        file_put_contents($this->root.'/Trip/IMG_1.JPG', $this->jpeg());
        file_put_contents($this->root.'/Trip/IMG_10.JPG', $this->jpeg());
        file_put_contents($this->root.'/Trip/notes.txt', 'x');

        return $this->library($this->user(), values: ['kind' => 'external', 'root' => $this->root, 'can_write_xmp' => false, 'can_delete' => false, ...$values]);
    }

    private function fingerprint(): array
    {
        clearstatcache();

        return collect(File::allFiles($this->root))->mapWithKeys(fn ($f) => [$f->getRelativePathname() => [hash_file('sha256', $f), $f->getMTime()]])->all();
    }

    public function test_indexing_reads_everything_and_changes_nothing(): void
    {
        $library = $this->external();
        Process::run(['exiftool', '-XMP-xmp:Rating=3', '-XMP-xmp:Label=Bleu', '-o', $this->root.'/Trip/IMG_1.DNG.xmp'])->throw();
        $before = $this->fingerprint();
        ScanLibrary::dispatchSync($library->id);
        ScanLibrary::dispatchSync($library->id);

        $this->assertSame($before, $this->fingerprint());
        $this->assertSame(2, Photo::count());
        $photo = Photo::with('files')->where('name', 'IMG_1.DNG')->first();
        $this->assertSame(['jpeg', 'raw', 'xmp'], $photo->files->pluck('role')->sort()->values()->all());
        $this->assertSame('2026-01-02', $photo->captured_at?->format('Y-m-d') ?? $photo->shoot->shot_on->format('Y-m-d'));
        $this->assertNotNull($photo->preview_at);
        $this->assertSame(['keep', 3, 'blue'], array_values($photo->decision->only(['verdict', 'stars', 'color'])));
        $this->expectExceptionMessage('xmp_not_allowed');
        app(Xmp::class)->write($photo);
    }

    public function test_an_unreadable_file_does_not_spoil_the_others(): void
    {
        $library = $this->external();
        Process::run(['exiftool', '-overwrite_original', '-DateTimeOriginal=2020:03:04 05:06:07', $this->root.'/Trip/IMG_10.JPG'])->throw();
        // What ExifTool does when it cannot open one of the files.
        file_put_contents($tool = $this->data.'/exiftool', "#!/bin/sh\nexiftool \"$@\" /nowhere.jpg\nexit 1\n");
        chmod($tool, 0755);
        config(['marawder.tools.exiftool' => $tool]);
        ScanLibrary::dispatchSync($library->id);
        $this->assertSame('2020-03-04', Photo::firstWhere('name', 'IMG_10.JPG')->captured_at->format('Y-m-d'));
    }

    public function test_a_lost_file_keeps_its_decision_and_an_unplugged_disk_loses_nothing(): void
    {
        $library = $this->external();
        ScanLibrary::dispatchSync($library->id);
        $photo = Photo::where('name', 'IMG_10.JPG')->first();
        Decision::create(['photo_id' => $photo->id, 'verdict' => 'keep', 'decided_at' => now()]);
        $keep = file_get_contents($this->root.'/Trip/IMG_10.JPG');
        unlink($this->root.'/Trip/IMG_10.JPG');
        ScanLibrary::dispatchSync($library->id);
        $this->assertSame(1, PhotoFile::where('missing', true)->count());
        $this->assertSame('keep', $photo->decision()->value('verdict'));

        file_put_contents($this->root.'/Trip/IMG_10.JPG', $keep);
        ScanLibrary::dispatchSync($library->id);
        $this->assertSame(0, PhotoFile::where('missing', true)->count());

        rename($this->root, $this->root.'-unplugged');
        File::makeDirectory($this->root);
        ScanLibrary::dispatchSync($library->id);
        $this->assertSame(0, PhotoFile::where('missing', true)->count());
    }

    public function test_deleting_needs_a_permission(): void
    {
        $library = $this->external();
        ScanLibrary::dispatchSync($library->id);
        $this->actingAs($library->members()->first(), 'sanctum')
            ->postJson("/api/v1/libraries/{$library->id}/trash", ['photo_ids' => [Photo::value('id')]])->assertStatus(403);
    }
}
