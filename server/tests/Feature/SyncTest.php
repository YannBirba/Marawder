<?php

namespace Tests\Feature;

use App\Models\Decision;
use App\Models\Photo;
use Illuminate\Support\Str;
use Tests\TestCase;

class SyncTest extends TestCase
{
    private function decide($user, $library, string $photo, string $verdict, $at, int $stars = 0)
    {
        return $this->actingAs($user, 'sanctum')->postJson("/api/v1/libraries/{$library->id}/decisions", ['decisions' => [
            ['photo_id' => $photo, 'verdict' => $verdict, 'stars' => $stars, 'color' => 'none', 'decided_at' => $at->toIso8601ZuluString('millisecond')],
        ]])->assertOk();
    }

    public function test_the_most_recent_decision_wins_whatever_the_order(): void
    {
        $library = $this->library($user = $this->user());
        $id = $this->announce($user, $library, 'A.CR3', 'a')['id'];
        $this->decide($user, $library, $id, 'keep', now()->subSeconds(10), 4)->assertJson(['applied' => [$id]]);
        $this->decide($user, $library, $id, 'reject', now()->subSeconds(20))->assertJson(['applied' => []]);
        $this->assertSame(['keep', 4], [Decision::value('verdict'), Decision::value('stars')]);

        // A clock set in the future must not lock the photo.
        $this->decide($user, $library, $id, 'reject', now()->addYear());
        $this->travel(1)->seconds();
        $this->decide($user, $library, $id, 'undecided', now());
        $this->assertSame('undecided', Decision::value('verdict'));
    }

    public function test_paging_gives_every_change_once(): void
    {
        $library = $this->library($user = $this->user());
        $ids = collect(range(1, 7))->map(fn ($i) => $this->announce($user, $library, "A$i.CR3", "x$i")['id']);
        $got = collect();
        $since = 0;
        do {
            $page = $this->getJson("/api/v1/libraries/{$library->id}/changes?since=$since&limit=2")->assertOk()->json();
            $got = $got->concat(array_column($page['photos'], 'id'));
            $since = $page['revision'];
        } while ($page['has_more']);
        $this->assertSame($ids->sort()->values()->all(), $got->sort()->values()->all());

        $this->decide($user, $library, $ids[2], 'keep', now());
        $page = $this->getJson("/api/v1/libraries/{$library->id}/changes?since=$since")->json();
        $this->assertSame([$ids[2]], array_column($page['photos'], 'id'));
        $this->assertSame('keep', $page['photos'][0]['decision']['verdict']);
    }

    public function test_strangers_and_viewers_are_kept_out(): void
    {
        $owner = $this->user();
        $library = $this->library($owner);
        $photo = $this->received($owner, $library);
        $stranger = $this->user('eve');
        $viewer = $this->user('vic');
        $library->members()->attach($viewer, ['role' => 'viewer']);
        $sorter = $this->user('sam');
        $library->members()->attach($sorter, ['role' => 'sorter']);

        $calls = [
            ['GET', "libraries/{$library->id}/changes", []],
            ['GET', "photos/{$photo['id']}/previews/thumb", []],
            ['GET', "photos/{$photo['id']}/previews/full", []],
            ['PUT', "files/{$photo['files'][0]['id']}/content", []],
            ['POST', "libraries/{$library->id}/decisions", ['decisions' => []]],
            ['POST', "libraries/{$library->id}/trash", ['photo_ids' => [$photo['id']]]],
            ['POST', "libraries/{$library->id}/exports", ['kind' => 'xmp', 'photo_ids' => [$photo['id']]]],
            ['POST', "libraries/{$library->id}/shares", []],
            ['PUT', "photos/{$photo['id']}/edit", []],
        ];
        foreach ($calls as [$method, $url, $body]) {
            $this->actingAs($stranger, 'sanctum')->json($method, "/api/v1/$url", $body)->assertStatus(404);
        }
        foreach (array_slice($calls, 3) as [$method, $url, $body]) {
            $this->actingAs($viewer, 'sanctum')->json($method, "/api/v1/$url", $body)->assertStatus(403);
        }
        $this->actingAs($viewer, 'sanctum')->getJson('/api/v1/'.$calls[1][1])->assertOk();
        $this->actingAs($sorter, 'sanctum')->postJson('/api/v1/'.$calls[5][1], $calls[5][2])->assertStatus(403);
        $this->assertSame('received', Photo::value('state'));
    }

    public function test_a_decision_cannot_reach_another_library(): void
    {
        $mine = $this->library($user = $this->user());
        $theirs = $this->library($other = $this->user('bob'));
        $id = $this->announce($other, $theirs, 'A.CR3', 'a')['id'];
        $this->decide($user, $mine, $id, 'reject', now())->assertJson(['applied' => [], 'unknown' => [$id]]);
        $this->assertSame(0, Decision::count());
    }

    public function test_login_and_requests_without_a_token(): void
    {
        $this->user();
        $this->getJson('/api/v1/me')->assertStatus(401);
        $this->postJson('/api/v1/login', ['email' => 'ada@example.com', 'password' => 'nope', 'device' => 'x'])->assertStatus(422);
        $token = $this->postJson('/api/v1/login', ['email' => 'Ada@example.com', 'password' => 'correct horse', 'device' => 'Pixel'])->assertOk()->json('token');
        $this->withToken($token)->getJson('/api/v1/me')->assertOk()->assertJsonPath('user.name', 'ada');
        for ($i = 0; $i < 10; $i++) {
            $last = $this->postJson('/api/v1/login', ['email' => 'ada@example.com', 'password' => "x$i", 'device' => 'x']);
        }
        $last->assertStatus(429);
    }

    public function test_an_edit_stays_inside_the_image(): void
    {
        $library = $this->library($user = $this->user());
        $id = $this->announce($user, $library, 'A.CR3', 'a')['id'];
        $edit = ['exposure' => 1, 'temperature' => 10, 'tint' => 0, 'crop_x' => 0.5, 'crop_y' => 0, 'crop_w' => 0.6, 'crop_h' => 1, 'angle' => 0];
        $this->putJson("/api/v1/photos/$id/edit", $edit)->assertStatus(422);
        $this->putJson("/api/v1/photos/$id/edit", [...$edit, 'crop_w' => 0.5])->assertOk();
        $this->getJson("/api/v1/libraries/{$library->id}/changes")->assertJsonPath('photos.0.edit.crop_w', 0.5);
        $this->assertTrue(Str::isUuid($id));
    }
}
