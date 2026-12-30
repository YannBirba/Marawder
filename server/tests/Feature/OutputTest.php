<?php

namespace Tests\Feature;

use App\Models\Decision;
use App\Models\Edit;
use App\Models\Photo;
use App\Models\ServerFeature;
use App\Services\Developer;
use App\Services\Maintenance;
use App\Services\Tools;
use App\Services\Xmp;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Process;
use Illuminate\Support\Str;
use Tests\TestCase;

class OutputTest extends TestCase
{
    private function decide(array $photo, string $verdict, int $stars = 0, string $color = 'none'): void
    {
        Decision::updateOrCreate(['photo_id' => $photo['id']], compact('verdict', 'stars', 'color') + ['decided_at' => now()]);
    }

    private function export($library, string $kind, array $photo)
    {
        return $this->postJson("/api/v1/libraries/{$library->id}/exports", ['kind' => $kind, 'photo_ids' => [$photo['id']]]);
    }

    public function test_xmp_is_completed_and_never_replaced(): void
    {
        $library = $this->library($user = $this->user());
        $photo = $this->received($user, $library);
        $xmp = "{$this->data}/libraries/{$library->root}/2026/2026-12-29 Wedding/IMG_1.xmp";
        Process::run(['exiftool', '-XMP-dc:Title=Mine', '-XMP-crs:Exposure2012=0.5', '-XMP-xmp:Rating=1', '-o', $xmp])->throw();

        $this->decide($photo, 'keep', 4, 'red');
        $this->export($library, 'xmp', $photo)->assertOk();
        $this->getJson("/api/v1/libraries/{$library->id}/activity")->assertJsonPath('exports.0.done', 1);
        $tags = json_decode(Tools::run(['exiftool', '-j', $xmp]), true)[0];
        $this->assertSame([4, 'Red', 'Mine'], [$tags['Rating'], $tags['Label'], $tags['Title']]);
        $this->assertEquals(0.5, $tags['Exposure2012']);
        $this->assertSame(['verdict' => 'keep', 'stars' => 4, 'color' => 'red'], app(Xmp::class)->read($xmp));

        $this->decide($photo, 'reject');
        $this->export($library, 'xmp', $photo)->assertOk();
        $this->assertSame('reject', app(Xmp::class)->read($xmp)['verdict']);
        $this->assertSame([], glob(dirname($xmp).'/.marawder*'));
    }

    public function test_darktable_always_gets_english_color_names(): void
    {
        $library = $this->library($user = $this->user(), values: ['xmp_style' => 'darktable', 'label_language' => 'fr']);
        $photo = $this->received($user, $library);
        $this->decide($photo, 'keep', 5, 'blue');
        $this->export($library, 'xmp', $photo)->assertOk();
        $xmp = "{$this->data}/libraries/{$library->root}/2026/2026-12-29 Wedding/IMG_1.DNG.xmp";
        $this->assertSame('Blue', json_decode(Tools::run(['exiftool', '-j', $xmp]), true)[0]['Label']);
    }

    public function test_trash_restores_intact_then_deletes_for_good(): void
    {
        $library = $this->library($user = $this->user());
        $bytes = $this->dng();
        $photo = $this->received($user, $library, 'IMG_1.DNG', $bytes);
        $path = Photo::find($photo['id'])->original()->absolutePath();
        $call = fn ($what) => $this->postJson("/api/v1/libraries/{$library->id}/$what", ['photo_ids' => [$photo['id']]])->assertOk();

        $call('trash');
        app(Maintenance::class)->purgeTrash();
        $call('restore');
        $this->assertSame('received', Photo::value('state'));
        $this->assertSame($bytes, file_get_contents($path));

        $call('trash');
        $this->travel(31)->days();
        DB::table('photos')->update(['trashed_at' => DB::raw("now() - interval '31 days'")]);
        $this->assertSame(1, app(Maintenance::class)->purgeTrash());
        $this->assertFileDoesNotExist($path);
        $this->getJson("/api/v1/libraries/{$library->id}/changes")->assertJsonPath('deleted', [$photo['id']]);
        $this->assertSame(0, app(Maintenance::class)->purgeTrash());
    }

    public function test_jpeg_export_applies_the_settings(): void
    {
        $library = $this->library($user = $this->user());
        ServerFeature::create(['name' => 'editing', 'mode' => 'off']);
        $photo = $this->received($user, $library, 'IMG_1.JPG', $this->jpeg());
        $this->export($library, 'jpeg', $photo)->assertStatus(422);
        ServerFeature::query()->update(['mode' => 'on']);
        Edit::create(['photo_id' => $photo['id'], 'exposure' => 1, 'temperature' => 0, 'tint' => 0,
            'crop_x' => 0.25, 'crop_y' => 0, 'crop_w' => 0.5, 'crop_h' => 1, 'angle' => 3]);
        $export = $this->export($library, 'jpeg', $photo)->assertOk()->json('id');
        $response = $this->get("/api/v1/exports/$export/photos/{$photo['id']}")->assertOk();
        $image = imagecreatefromjpeg($response->baseResponse->getFile()->getPathname());
        $this->assertSame([300, 400], [imagesx($image), imagesy($image)]);
        // sRGB 128 is 0.216 in linear light; doubled, it reads 176.
        $this->assertEqualsWithDelta(176, imagecolorat($image, 150, 200) & 255, 2);
    }

    public function test_raw_export_is_as_bright_as_the_preview(): void
    {
        ServerFeature::create(['name' => 'editing', 'mode' => 'on']);
        $library = $this->library($user = $this->user());
        $photo = $this->received($user, $library);
        $export = $this->export($library, 'jpeg', $photo)->assertOk()->json('id');
        $mean = fn ($p) => (float) Tools::run(['convert', "jpeg:$p", '-colorspace', 'Gray', '-format', '%[fx:mean]', 'info:']);
        $out = $this->get("/api/v1/exports/$export/photos/{$photo['id']}")->assertOk()->baseResponse->getFile()->getPathname();
        $this->assertEqualsWithDelta($mean(Photo::first()->previewPath('screen')), $mean($out), 0.06);
    }

    public function test_immich_receives_the_file_and_its_key(): void
    {
        $library = $this->library($user = $this->user(), values: ['immich_url' => 'https://immich.test', 'immich_key' => 'k3y']);
        $photo = $this->received($user, $library);
        Http::fake(['immich.test/*' => Http::response(['id' => 'x', 'status' => 'created'], 201)]);
        $this->decide($photo, 'keep', 5);
        $this->export($library, 'xmp', $photo)->assertOk();
        $this->export($library, 'immich', $photo)->assertOk();
        Http::assertSent(fn ($r) => $r->url() === 'https://immich.test/api/assets' && $r->hasHeader('x-api-key', 'k3y') && $r->hasFile('assetData', filename: 'IMG_1.DNG')
            && $r->hasFile('sidecarData', filename: 'IMG_1.xmp')
            // Immich 4 checks this name against both files, and refuses the photo.
            && ! str_contains($r->body(), 'name="filename"'));
        $this->assertStringNotContainsString('k3y', DB::table('libraries')->value('immich_key'));
        $this->getJson('/api/v1/me')->assertDontSee('k3y');
    }

    public function test_a_gallery_shows_its_photos_and_nothing_else(): void
    {
        $library = $this->library($user = $this->user());
        $shared = $this->received($user, $library, 'A.DNG');
        $secret = $this->received($user, $library, 'B.DNG');
        $url = $this->postJson("/api/v1/libraries/{$library->id}/shares",
            ['title' => '<b>Us</b>', 'expires_in_days' => 7, 'photo_ids' => [$shared['id']]])->assertOk()->json('url');
        $locked = $this->postJson("/api/v1/libraries/{$library->id}/shares",
            ['title' => 'x', 'expires_in_days' => 7, 'password' => 'open sesame', 'photo_ids' => [$shared['id']]])->json('url');
        $this->app['auth']->forgetGuards();

        $this->get($url)->assertOk()->assertSee('&lt;b&gt;Us', false)->assertDontSee($secret['id']);
        $this->get("$url/{$shared['id']}/screen")->assertOk();
        $this->get("$url/{$secret['id']}/screen")->assertNotFound();
        $this->get(substr($url, 0, -1).'!')->assertNotFound();

        $this->get($locked)->assertStatus(401);
        $this->get("$locked/{$shared['id']}/thumb")->assertStatus(401);
        $this->post($locked, ['password' => 'wrong'])->assertSessionHasErrors();
        $this->post($locked, ['password' => 'open sesame'])->assertRedirect();
        $this->get("$locked/{$shared['id']}/thumb")->assertOk();

        $this->travel(8)->days();
        $this->get($url)->assertNotFound();
    }

    public function test_a_backup_can_be_restored(): void
    {
        // The dump only sees committed rows: use a separate database.
        $db = 'marawder_backup_'.Str::lower(Str::random(6));
        $c = config('database.connections.pgsql');
        $env = ['PGPASSWORD' => $c['password'], 'PGHOST' => $c['host'], 'PGPORT' => (string) $c['port'], 'PGUSER' => $c['username']];
        $sh = fn (array $cmd) => Process::env($env)->run($cmd)->throw();
        $sh(['createdb', $db]);
        $sh(['createdb', "{$db}_2"]);
        try {
            $sh(['psql', '-q', $db, '-c', "create table t (v text); insert into t values ('kept')"]);
            config(['database.connections.pgsql.database' => $db]);
            $path = app(Maintenance::class)->backup();
            $sh(['pg_restore', '--exit-on-error', '-d', "{$db}_2", $path]);
            $this->assertSame('kept', trim($sh(['psql', '-tA', "{$db}_2", '-c', 'select v from t'])->output()));
        } finally {
            config(['database.connections.pgsql.database' => $c['database']]);
            $sh(['dropdb', $db]);
            $sh(['dropdb', "{$db}_2"]);
        }
    }

    // The same numbers are checked in the app, in test/core_test.dart.
    public function test_the_edit_computation_matches_the_app(): void
    {
        [$r, $g, $b] = Developer::gains(new Edit(['exposure' => 1, 'temperature' => 40, 'tint' => -30]));
        $this->assertEqualsWithDelta(2.297397, $r, 1e-6);
        $this->assertEqualsWithDelta(2.143547, $g, 1e-6);
        $this->assertEqualsWithDelta(1.741101, $b, 1e-6);
    }
}
