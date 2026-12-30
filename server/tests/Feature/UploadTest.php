<?php

namespace Tests\Feature;

use App\Models\Photo;
use App\Models\PhotoFile;
use App\Services\Maintenance;
use Illuminate\Support\Str;
use Tests\TestCase;

class UploadTest extends TestCase
{
    public function test_an_original_is_checked_stored_and_previewed(): void
    {
        $library = $this->library($user = $this->user());
        $bytes = $this->dng();
        $photo = $this->received($user, $library, 'IMG_1.DNG', $bytes);

        $path = "{$this->data}/libraries/{$library->root}/2026/2026-12-29 Wedding/IMG_1.DNG";
        $this->assertSame(hash('sha256', $bytes), hash_file('sha256', $path));
        $row = Photo::find($photo['id']);
        $this->assertSame('received', $row->state);
        $this->assertNotNull($row->preview_at, (string) $row->preview_error);
        $this->get("/api/v1/photos/{$photo['id']}/previews/thumb")->assertOk()->assertHeader('Content-Type', 'image/jpeg');
        $this->assertSame([], glob($this->data.'/incoming/*'));
        $this->send($user, $photo, $bytes)->assertOk()->assertJson(['status' => 'already_received']);

        // A picture smaller than the screen size is not enlarged.
        $this->assertLessThanOrEqual(320, getimagesize($row->previewPath('screen'))[0]);

        // Full-size pictures are made for zooming only, and do not stay.
        $made = fn () => array_map(basename(...), glob($this->data.'/previews/*/*'));
        $this->assertEqualsCanonicalizing(["{$row->id}-thumb.jpg", "{$row->id}-screen.jpg"], $made());
        $this->get("/api/v1/photos/{$photo['id']}/previews/full")->assertOk();
        $this->assertCount(3, $made());
        touch($row->previewPath('full'), time() - 8 * 86400);
        app(Maintenance::class)->tidy();
        $this->assertCount(2, $made());
    }

    public function test_a_damaged_or_cut_file_is_refused_and_can_be_sent_again(): void
    {
        $library = $this->library($user = $this->user());
        $bytes = $this->dng();
        $photo = $this->announce($user, $library, 'IMG_1.DNG', $bytes);
        $damaged = $bytes;
        $damaged[500] = chr(ord($damaged[500]) ^ 1);

        $this->send($user, $photo, $damaged)->assertStatus(422)->assertJson(['message' => 'hash_mismatch']);
        $this->send($user, $photo, substr($bytes, 0, -10))->assertStatus(422)->assertJson(['message' => 'wrong_size']);
        $this->assertSame('announced', Photo::find($photo['id'])->state);
        $this->assertSame([], glob($this->data.'/incoming/*'));
        $this->send($user, $photo, $bytes)->assertOk();
    }

    public function test_a_photo_already_on_the_server_keeps_its_identifier(): void
    {
        $library = $this->library($user = $this->user());
        $bytes = $this->dng();
        $first = $this->received($user, $library, 'IMG_1.DNG', $bytes);
        $again = $this->announce($user, $library, 'COPY.DNG', $bytes);

        $this->assertSame($first['id'], $again['id']);
        $this->assertTrue($again['files'][0]['received']);
        $this->assertSame(1, Photo::count());
    }

    public function test_a_file_lost_on_the_server_is_asked_for_again(): void
    {
        $library = $this->library($user = $this->user());
        $bytes = $this->dng();
        $photo = $this->received($user, $library, 'IMG_1.DNG', $bytes);
        $path = PhotoFile::first()->absolutePath();
        unlink($path);
        $again = $this->announce($user, $library, 'IMG_1.DNG', $bytes);

        $this->assertSame($photo['id'], $again['id']);
        $this->assertFalse($again['files'][0]['received']);
        $this->send($user, $again, $bytes)->assertOk()->assertJson(['status' => 'received']);
        $this->assertFileExists($path);
        $this->assertSame('received', Photo::first()->state);
    }

    public function test_two_cameras_may_use_the_same_file_name(): void
    {
        $library = $this->library($user = $this->user());
        $shoot = (string) Str::uuid7();
        $this->announce($user, $library, 'IMG_1.CR3', 'a', shoot: $shoot);
        $this->announce($user, $library, 'img_1.cr3', 'b', shoot: $shoot);

        $this->assertEqualsCanonicalizing(['IMG_1.CR3', 'img_1-2.cr3'], PhotoFile::pluck('path')->map(basename(...))->all());
    }

    public function test_names_cannot_leave_the_library(): void
    {
        $library = $this->library($user = $this->user());
        $this->announce($user, $library, '../../../etc/x.CR3', 'a');
        $path = PhotoFile::value('path');
        $this->assertStringNotContainsString('/..', $path);
        $this->assertSame(2, substr_count($path, '/'));

        $this->actingAs($user, 'sanctum')->postJson("/api/v1/libraries/{$library->id}/photos", [
            'shoot' => ['id' => (string) Str::uuid7(), 'name' => 'x', 'shot_on' => '2026-01-01'],
            'photos' => [['id' => (string) Str::uuid7(), 'name' => 'x', 'files' => [
                ['id' => (string) Str::uuid7(), 'name' => 'shell.php', 'size' => 1, 'sha256' => hash('sha256', 'a')]]]],
        ])->assertStatus(422);
    }

    public function test_an_unreadable_raw_file_is_kept(): void
    {
        $library = $this->library($user = $this->user());
        $photo = $this->received($user, $library, 'NEW.CR3', random_bytes(5000));
        $row = Photo::find($photo['id']);
        $this->assertSame(['received', 'no_preview'], [$row->state, $row->preview_error]);
    }

    public function test_the_disk_reserve_refuses_uploads(): void
    {
        $library = $this->library($user = $this->user());
        config(['marawder.reserve_bytes' => PHP_INT_MAX]);
        $photo = $this->announce($user, $library, 'IMG_1.DNG', 'abc');
        $this->send($user, $photo, 'abc')->assertStatus(507);
    }

    public function test_only_jpeg_previews_are_accepted(): void
    {
        $library = $this->library($user = $this->user());
        $photo = $this->announce($user, $library, 'IMG_1.CR3', 'abc');
        $put = fn ($size, $body) => $this->actingAs($user, 'sanctum')->call('PUT', "/api/v1/photos/{$photo['id']}/previews/$size", content: $body);
        $put('thumb', '<svg onload=alert(1)>')->assertStatus(422);
        $put('thumb', $this->jpeg(400, 300))->assertOk();
        $this->assertNull(Photo::value('preview_at'));
        $put('screen', $this->jpeg(2048, 1365))->assertOk();
        $this->assertNotNull(Photo::value('preview_at'));
    }
}
