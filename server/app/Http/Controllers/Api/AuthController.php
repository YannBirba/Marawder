<?php

namespace App\Http\Controllers\Api;

use App\Models\PairingCode;
use App\Models\ServerFeature;
use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;

class AuthController
{
    public function login(Request $request): array
    {
        $data = $request->validate([
            'email' => 'required|string|max:255', 'password' => 'required|string|max:255', 'device' => 'required|string|max:100',
        ]);
        $user = User::where('email', mb_strtolower($data['email']))->first();
        // Always hash once, so that response time does not reveal known emails.
        $valid = Hash::check($data['password'], $user->password ?? '$2y$12$'.str_repeat('a', 53));
        abort_unless($user && $valid, 422, 'wrong_credentials');

        return $this->tokenFor($user, $data['device']);
    }

    public function pair(Request $request): array
    {
        $data = $request->validate(['code' => 'required|string|max:100', 'device' => 'required|string|max:100']);

        return DB::transaction(function () use ($data) {
            $code = PairingCode::where('code_hash', hash('sha256', $data['code']))
                ->whereNull('used_at')->where('expires_at', '>', now())->lockForUpdate()->first();
            abort_unless($code !== null, 422, 'code_invalid_or_expired');
            $code->update(['used_at' => now()]);

            return $this->tokenFor($code->user, $data['device']);
        });
    }

    public function logout(Request $request): array
    {
        $request->user()->currentAccessToken()->delete();

        return ['ok' => true];
    }

    public function me(Request $request): array
    {
        return [
            'user' => $request->user()->only(['id', 'name', 'email', 'is_admin']),
            'server' => ['version' => config('marawder.version'), 'time' => now()->toIso8601ZuluString('millisecond')],
            'libraries' => $request->user()->libraries()->orderBy('name')->get()->map(fn ($l) => [
                'id' => $l->id, 'name' => $l->name, 'kind' => $l->kind, 'role' => $l->pivot->role,
                'revision' => $l->revision, 'trash_days' => $l->trash_days,
                'can_write_xmp' => $l->kind === 'managed' || $l->can_write_xmp,
                'can_delete' => $l->kind === 'managed' || $l->can_delete,
                'immich' => $l->immich_url !== null,
            ]),
            'features' => ServerFeature::orderBy('name')->get()->map(fn ($f) => [
                'name' => $f->name, 'enabled' => ServerFeature::enabled($f->name), 'mode' => $f->mode,
                'measured_ms' => $f->measured_ms, 'note' => $f->note,
            ]),
        ];
    }

    private function tokenFor(User $user, string $device): array
    {
        return ['token' => $user->createToken($device)->plainTextToken, 'user' => $user->only(['id', 'name', 'email', 'is_admin'])];
    }
}
