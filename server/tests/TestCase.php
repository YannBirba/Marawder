<?php

namespace Tests;

use App\Models\Library;
use App\Models\User;
use App\Services\SampleDng;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Foundation\Testing\TestCase as BaseTestCase;
use Illuminate\Support\Facades\File;
use Illuminate\Support\Str;

abstract class TestCase extends BaseTestCase
{
    use RefreshDatabase;

    protected string $data;

    protected function setUp(): void
    {
        parent::setUp();
        $this->data = sys_get_temp_dir().'/marawder-test-'.bin2hex(random_bytes(6));
        File::makeDirectory($this->data);
        config(['marawder.data' => $this->data, 'marawder.reserve_bytes' => 0]);
    }

    protected function tearDown(): void
    {
        File::deleteDirectory($this->data);
        parent::tearDown();
    }

    protected function user(string $name = 'ada', bool $admin = false): User
    {
        $user = new User(['name' => $name, 'email' => "$name@example.com", 'password' => 'correct horse']);
        $user->is_admin = $admin;
        $user->save();

        return $user;
    }

    protected function library(User $user, string $role = 'owner', array $values = []): Library
    {
        $library = Library::create(['name' => 'Photos', 'kind' => 'managed', 'root' => (string) Str::uuid7(), ...$values]);
        $library->members()->attach($user, ['role' => $role]);

        return $library->refresh();
    }

    protected function dng(): string
    {
        SampleDng::write($path = $this->data.'/sample.dng', 320, 200);
        $bytes = file_get_contents($path);
        unlink($path);

        // Unique content, so that two photos are not duplicates.
        return $bytes.random_bytes(16);
    }

    protected function jpeg(int $w = 600, int $h = 400): string
    {
        $image = imagecreatetruecolor($w, $h);
        imagefilledrectangle($image, 0, 0, $w, $h, imagecolorallocate($image, 128, 128, 128));
        ob_start();
        imagejpeg($image, null, 95);

        return ob_get_clean();
    }

    /** @return array the announced photo, as the server describes it */
    protected function announce(User $user, Library $library, string $name, string $bytes, array $extra = [], ?string $shoot = null): array
    {
        $id = (string) Str::uuid7();
        $answer = $this->actingAs($user, 'sanctum')->postJson("/api/v1/libraries/{$library->id}/photos", [
            'shoot' => ['id' => $shoot ?? (string) Str::uuid7(), 'name' => 'Wedding', 'shot_on' => '2026-12-29'],
            'photos' => [['id' => $id, 'name' => $name, 'files' => [
                ['id' => (string) Str::uuid7(), 'name' => $name, 'size' => strlen($bytes), 'sha256' => hash('sha256', $bytes)],
            ], ...$extra]],
        ])->assertOk();

        return $answer->json("photos.$id");
    }

    protected function send(User $user, array $photo, string $bytes, int $file = 0)
    {
        return $this->actingAs($user, 'sanctum')->call('PUT', "/api/v1/files/{$photo['files'][$file]['id']}/content",
            server: ['HTTP_ACCEPT' => 'application/json', 'CONTENT_LENGTH' => strlen($bytes)], content: $bytes);
    }

    protected function received(User $user, Library $library, string $name = 'IMG_1.DNG', ?string $bytes = null, array $extra = []): array
    {
        $bytes ??= $this->dng();
        $photo = $this->announce($user, $library, $name, $bytes, $extra);
        $this->send($user, $photo, $bytes)->assertOk()->assertJson(['status' => 'received']);

        return $photo;
    }
}
