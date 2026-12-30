<?php

namespace App\Http\Controllers\Web;

use App\Models\Invitation;
use App\Models\Library;
use App\Models\PairingCode;
use App\Models\User;
use App\Services\Maintenance;
use Endroid\QrCode\Builder\Builder;
use Endroid\QrCode\Writer\SvgWriter;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Illuminate\Validation\Rules\Password;

class AccountController
{
    public function home()
    {
        return redirect(User::exists() ? '/account' : '/setup');
    }

    public function setupForm()
    {
        abort_if(User::exists(), 404);

        return view('setup');
    }

    /** First account: administrator, with a first library ready to use. */
    public function setup(Request $request, Maintenance $maintenance)
    {
        $data = $request->validate($this->accountRules());
        $user = DB::transaction(function () use ($data) {
            // Two visitors at the same second must not both become administrator.
            DB::select('select pg_advisory_xact_lock(4711)');
            abort_if(User::exists(), 404);
            $user = new User(['name' => $data['name'], 'email' => mb_strtolower($data['email']), 'password' => $data['password']]);
            $user->is_admin = true;
            $user->save();
            Library::create(['name' => __('Photos'), 'kind' => 'managed', 'root' => 'photos', 'label_language' => app()->getLocale()])
                ->members()->attach($user, ['role' => 'owner']);

            return $user;
        });
        dispatch(fn () => app(Maintenance::class)->measureFeatures())->onQueue('heavy');
        Auth::login($user);
        $request->session()->regenerate();

        return redirect('/account');
    }

    public function loginForm()
    {
        return User::exists() ? view('login') : redirect('/setup');
    }

    public function login(Request $request)
    {
        $data = $request->validate(['email' => 'required|string|max:255', 'password' => 'required|string|max:255']);
        if (! Auth::attempt(['email' => mb_strtolower($data['email']), 'password' => $data['password']])) {
            return back()->withErrors(['email' => __('Wrong email or password.')])->onlyInput('email');
        }
        $request->session()->regenerate();

        return redirect()->intended('/account');
    }

    public function logout(Request $request)
    {
        Auth::logout();
        $request->session()->invalidate();
        $request->session()->regenerateToken();

        return redirect('/login');
    }

    public function account(Request $request)
    {
        return view('account', ['user' => $request->user(), 'devices' => $request->user()->tokens()->latest()->get()]);
    }

    public function password(Request $request)
    {
        $data = $request->validate([
            'current_password' => 'required|current_password', 'password' => ['required', 'confirmed', 'max:255', Password::min(10)],
        ]);
        $request->user()->update(['password' => $data['password']]);
        DB::table('sessions')->where('user_id', $request->user()->id)->where('id', '!=', $request->session()->getId())->delete();

        return back()->with('ok', __('Password changed.'));
    }

    /** A QR code that works once and for five minutes. */
    public function pair(Request $request)
    {
        $code = Str::random(32);
        PairingCode::create(['user_id' => $request->user()->id, 'code_hash' => hash('sha256', $code), 'expires_at' => now()->addMinutes(5)]);
        $link = 'marawder://pair?'.http_build_query(['server' => url('/'), 'code' => $code]);
        $svg = (new Builder(writer: new SvgWriter, data: $link, size: 280, margin: 12))->build();

        return response()->view('pair', ['qr' => $svg->getDataUri(), 'link' => $link])->header('Cache-Control', 'no-store');
    }

    public function revoke(Request $request, int $token)
    {
        $request->user()->tokens()->whereKey($token)->delete();

        return back()->with('ok', __('Device disconnected.'));
    }

    public function inviteForm(string $token)
    {
        return view('invite', ['invitation' => $this->invitation($token), 'token' => $token]);
    }

    public function acceptInvite(Request $request, string $token)
    {
        $invitation = $this->invitation($token);
        $rules = $this->accountRules();
        unset($rules['email']);
        $data = $request->validate($rules);
        $user = DB::transaction(function () use ($invitation, $data) {
            $invitation = Invitation::whereKey($invitation->id)->whereNull('used_at')->lockForUpdate()->first() ?? abort(404);
            abort_if(User::where('email', $invitation->email)->exists(), 409, __('This email already has an account.'));
            $user = User::create(['name' => $data['name'], 'email' => $invitation->email, 'password' => $data['password']]);
            if ($invitation->library_id) {
                Library::find($invitation->library_id)?->members()->attach($user, ['role' => $invitation->role]);
            }
            $invitation->update(['used_at' => now()]);

            return $user;
        });
        Auth::login($user);
        $request->session()->regenerate();

        return redirect('/account');
    }

    private function invitation(string $token): Invitation
    {
        return Invitation::where('token_hash', hash('sha256', $token))->whereNull('used_at')->where('expires_at', '>', now())->firstOrFail();
    }

    private function accountRules(): array
    {
        return [
            'name' => 'required|string|max:100', 'email' => 'required|email|max:255',
            'password' => ['required', 'confirmed', 'max:255', Password::min(10)],
        ];
    }
}
