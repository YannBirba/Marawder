<?php

namespace App\Http\Controllers\Web;

use App\Jobs\ScanLibrary;
use App\Models\Invitation;
use App\Models\Library;
use App\Models\ServerFeature;
use App\Models\User;
use App\Services\Maintenance;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;
use Illuminate\Validation\ValidationException;

class AdminController
{
    public function status(Maintenance $maintenance)
    {
        $data = config('marawder.data');

        return view('admin.status', [
            'health' => $maintenance->health(),
            'free' => disk_free_space($data), 'total' => disk_total_space($data),
            'pending' => DB::table('jobs')->count(),
            'failed' => DB::table('failed_jobs')->latest('failed_at')->limit(50)->get(),
            'failedExports' => DB::table('export_items')->where('state', 'failed')->count(),
            'unreadable' => DB::table('photos')->whereNotNull('preview_error')->count(),
            'missing' => DB::table('photo_files')->where('missing', true)->count(),
            'backup' => $maintenance->lastBackupAge(),
            'update' => $maintenance->availableUpdate(),
            'features' => ServerFeature::orderBy('name')->get(),
        ]);
    }

    public function retry()
    {
        Artisan::call('queue:retry', ['id' => ['all']]);

        return back()->with('ok', __('Failed jobs start again.'));
    }

    public function backup(Maintenance $maintenance)
    {
        $maintenance->backup();

        return back()->with('ok', __('Backup done.'));
    }

    public function feature(Request $request, string $name)
    {
        $data = $request->validate(['mode' => ['required', Rule::in(['auto', 'on', 'off'])]]);
        ServerFeature::findOrFail($name)->update($data);

        return back()->with('ok', __('Saved.'));
    }

    public function measure()
    {
        dispatch(fn () => app(Maintenance::class)->measureFeatures())->onQueue('heavy');

        return back()->with('ok', __('The test is running. Results appear here in a minute or two.'));
    }

    public function users()
    {
        return view('admin.users', [
            'users' => User::with('libraries')->orderBy('name')->get(), 'libraries' => Library::orderBy('name')->get(),
            'invitations' => Invitation::whereNull('used_at')->where('expires_at', '>', now())->latest()->get(),
        ]);
    }

    public function invite(Request $request)
    {
        $data = $request->validate([
            'email' => 'required|email|max:255|unique:users,email', 'library_id' => 'nullable|uuid|exists:libraries,id',
            'role' => ['required', Rule::in(['owner', 'sorter', 'viewer'])],
        ]);
        $token = Str::random(40);
        Invitation::create([...$data, 'email' => mb_strtolower($data['email']), 'token_hash' => hash('sha256', $token), 'expires_at' => now()->addDays(7)]);

        // Shown once; only its hash is stored.
        return back()->with('link', url("/invite/$token"));
    }

    public function member(Request $request)
    {
        $data = $request->validate([
            'user_id' => 'required|uuid|exists:users,id', 'library_id' => 'required|uuid|exists:libraries,id',
            'role' => ['required', Rule::in(['owner', 'sorter', 'viewer', 'none'])],
        ]);
        $library = Library::findOrFail($data['library_id']);
        $data['role'] === 'none'
            ? $library->members()->detach($data['user_id'])
            : $library->members()->syncWithoutDetaching([$data['user_id'] => ['role' => $data['role']]]);

        return back()->with('ok', __('Saved.'));
    }

    public function deleteUser(Request $request, string $user)
    {
        abort_if($user === $request->user()->id, 422, __('You cannot delete your own account.'));
        DB::transaction(function () use ($user) {
            $user = User::findOrFail($user);
            $user->tokens()->delete();
            DB::table('sessions')->where('user_id', $user->id)->delete();
            $user->delete();
        });

        return back()->with('ok', __('Account deleted. Its photos and decisions stay.'));
    }

    public function libraries()
    {
        return view('admin.libraries', ['libraries' => Library::withCount('photos')->orderBy('name')->get(), 'roots' => config('marawder.external_roots')]);
    }

    public function createLibrary(Request $request)
    {
        $data = $request->validate([
            'name' => 'required|string|max:100', 'kind' => ['required', Rule::in(['managed', 'external'])],
            'root' => 'required_if:kind,external|nullable|string|max:1000',
        ]);
        $root = $data['kind'] === 'managed' ? (string) Str::uuid7() : $this->externalRoot($data['root']);
        $library = DB::transaction(function () use ($data, $root, $request) {
            $external = $data['kind'] === 'external';
            $library = Library::create(['name' => $data['name'], 'kind' => $data['kind'], 'root' => $root,
                'can_write_xmp' => ! $external, 'can_delete' => ! $external, 'label_language' => app()->getLocale()]);
            $library->members()->attach($request->user(), ['role' => 'owner']);

            return $library;
        });
        if ($library->kind === 'external') {
            ScanLibrary::dispatch($library->id);
        }

        return back()->with('ok', __('Library created.'));
    }

    /** Only inside folders the server's owner has listed in its configuration. */
    private function externalRoot(string $path): string
    {
        $real = realpath($path);
        $allowed = $real && is_dir($real) && collect(config('marawder.external_roots'))->contains(function ($root) use ($real) {
            $root = realpath($root);

            return $root && ($real === $root || str_starts_with($real, $root.'/'));
        });
        if (! $allowed) {
            throw ValidationException::withMessages(['root' => __('This folder does not exist or is not allowed in MARAWDER_EXTERNAL_ROOTS.')]);
        }
        foreach (Library::where('kind', 'external')->pluck('root') as $other) {
            if (str_starts_with($real.'/', $other.'/') || str_starts_with($other.'/', $real.'/')) {
                throw ValidationException::withMessages(['root' => __('This folder overlaps another library.')]);
            }
        }

        return $real;
    }

    public function updateLibrary(Request $request, string $library)
    {
        $library = Library::findOrFail($library);
        $data = $request->validate([
            'name' => 'required|string|max:100', 'trash_days' => 'required|integer|between:1,3650',
            'xmp_style' => ['required', Rule::in(['adobe', 'darktable'])], 'label_language' => ['required', Rule::in(['en', 'fr'])],
            'immich_url' => 'nullable|url:http,https|max:500', 'immich_key' => 'nullable|string|max:200',
        ]);
        if ($library->kind === 'external') {
            $data['can_write_xmp'] = $request->boolean('can_write_xmp');
            $data['can_delete'] = $request->boolean('can_delete');
        }
        if (empty($data['immich_url'])) {
            $data['immich_key'] = null;
        } elseif (empty($data['immich_key'])) {
            // A saved key is never sent to an address it was not given for.
            if (rtrim($data['immich_url'], '/') !== rtrim((string) $library->immich_url, '/')) {
                throw ValidationException::withMessages(['immich_key' => __('Enter the API key again after changing the Immich address.')]);
            }
            unset($data['immich_key']);
        }
        $library->update($data);

        return back()->with('ok', __('Saved.'));
    }

    public function scan(string $library)
    {
        ScanLibrary::dispatch(Library::where('kind', 'external')->findOrFail($library)->id);

        return back()->with('ok', __('The scan is running.'));
    }
}
