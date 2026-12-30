<?php

namespace Tests\Feature;

use App\Models\Library;
use App\Models\User;
use Illuminate\Support\Facades\Artisan;
use Tests\TestCase;

class WebTest extends TestCase
{
    public function test_only_the_first_visitor_becomes_administrator(): void
    {
        $form = ['name' => 'Ada', 'email' => 'ada@example.com', 'password' => 'correct horse', 'password_confirmation' => 'correct horse'];
        $this->get('/')->assertRedirect('/setup');
        $this->post('/setup', $form)->assertRedirect('/account');
        $this->assertTrue(User::first()->is_admin);
        $this->assertSame(1, Library::count());
        $this->post('/logout');
        $this->get('/setup')->assertNotFound();
        $this->post('/setup', [...$form, 'email' => 'eve@example.com'])->assertNotFound();
        $this->assertSame(1, User::count());
    }

    public function test_a_qr_code_works_once(): void
    {
        $this->actingAs($this->user());
        $page = $this->post('/account/pair')->assertOk()->getContent();
        preg_match('/code=(\w+)/', $page, $m);
        $this->postJson('/api/v1/pair', ['code' => $m[1], 'device' => 'Pixel'])->assertOk()->assertJsonStructure(['token']);
        $this->postJson('/api/v1/pair', ['code' => $m[1], 'device' => 'Pixel'])->assertStatus(422);
        $this->post('/account/pair')->assertOk();
        $page = $this->post('/account/pair')->getContent();
        preg_match('/code=(\w+)/', $page, $m);
        $this->travel(6)->minutes();
        $this->postJson('/api/v1/pair', ['code' => $m[1], 'device' => 'Pixel'])->assertStatus(422);
    }

    public function test_a_lost_password_can_be_replaced_from_the_server(): void
    {
        $token = $this->user()->createToken('Lost phone')->plainTextToken;
        $this->artisan('marawder:reset-password', ['email' => 'nobody@example.com'])->assertExitCode(1);
        $this->assertSame(0, Artisan::call('marawder:reset-password', ['email' => 'Ada@example.com']));
        preg_match('/New password: (\S{16})/', Artisan::output(), $m);

        $login = fn ($password) => $this->postJson('/api/v1/login', ['email' => 'ada@example.com', 'password' => $password, 'device' => 'x']);
        $login('correct horse')->assertStatus(422);
        $login($m[1])->assertOk();
        $this->getJson('/api/v1/me', ['Authorization' => "Bearer $token"])->assertStatus(401);
    }

    public function test_every_page_opens_in_both_languages_for_an_administrator_only(): void
    {
        $admin = $this->user(admin: true);
        $this->library($admin);
        $this->artisan('marawder:measure');
        foreach (['/account', '/admin', '/admin/users', '/admin/libraries'] as $url) {
            foreach (['en', 'fr'] as $lang) {
                $this->actingAs($admin)->get($url, ['Accept-Language' => $lang])->assertOk();
            }
            if ($url !== '/account') {
                $this->actingAs(User::firstWhere('name', 'bob') ?? $this->user('bob'))->get($url)->assertNotFound();
            }
        }
        $this->get('/health')->assertOk();
    }

    public function test_every_sentence_is_translated(): void
    {
        $fr = json_decode(file_get_contents(lang_path('fr.json')), true);
        $missing = [];
        foreach (['resources/views', 'app'] as $folder) {
            foreach (app('files')->allFiles(base_path($folder)) as $file) {
                preg_match_all("/(?:__|trans_choice)\\('((?:[^'\\\\]|\\\\.)+)'/", $file->getContents(), $m);
                foreach ($m[1] as $text) {
                    if (! isset($fr[$text])) {
                        $missing[] = $text;
                    }
                }
            }
        }
        $this->assertSame([], $missing);
    }

    public function test_an_invitation_opens_one_account_with_one_role(): void
    {
        $admin = $this->user(admin: true);
        $library = $this->library($admin);
        $this->actingAs($admin)->post('/admin/invitations', ['email' => 'bob@example.com', 'library_id' => $library->id, 'role' => 'viewer']);
        $link = session('link');
        $this->post('/logout');
        $form = ['name' => 'Bob', 'password' => 'another horse', 'password_confirmation' => 'another horse'];
        $this->get($link)->assertOk();
        $this->post($link, $form)->assertRedirect('/account');
        $bob = User::firstWhere('email', 'bob@example.com');
        $this->assertFalse($bob->is_admin);
        $this->assertSame('viewer', $bob->libraries()->first()->pivot->role);
        $this->post('/logout');
        $this->post($link, $form)->assertNotFound();
    }

    public function test_external_folders_are_limited_to_the_allowed_ones(): void
    {
        mkdir($this->data.'/allowed/a', recursive: true);
        mkdir($this->data.'/allowed-not');
        config(['marawder.external_roots' => [$this->data.'/allowed']]);
        $this->actingAs($this->user(admin: true));
        $try = fn ($root) => $this->post('/admin/libraries', ['name' => 'x', 'kind' => 'external', 'root' => $root]);
        $try('/etc')->assertSessionHasErrors('root');
        $try($this->data.'/allowed-not')->assertSessionHasErrors('root');
        $try($this->data.'/allowed/../allowed-not')->assertSessionHasErrors('root');
        $try($this->data.'/allowed/a')->assertSessionHasNoErrors();
        $try($this->data.'/allowed')->assertSessionHasErrors('root');
    }
}
