<?php

use App\Jobs\ScanLibrary;
use App\Models\Library;
use App\Models\User;
use App\Services\Maintenance;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schedule;
use Illuminate\Support\Str;

Artisan::command('marawder:backup', function (Maintenance $m) {
    $this->info($m->backup());
})->purpose('Save a copy of the database');

Artisan::command('marawder:purge', function (Maintenance $m) {
    $this->info($m->purgeTrash().' photos deleted');
    $m->tidy();
})->purpose('Delete photos whose time in the trash is over');

Artisan::command('marawder:scan', function () {
    Library::where('kind', 'external')->pluck('id')->each(fn ($id) => ScanLibrary::dispatch($id));
})->purpose('Look for changes in external libraries');

Artisan::command('marawder:measure', function (Maintenance $m) {
    $m->measureFeatures();
})->purpose('Test the speed of each heavy feature');

Artisan::command('marawder:check-updates', function (Maintenance $m) {
    $m->checkUpdates();
})->purpose('Look for a new version of Marawder');

// Marawder sends no email: whoever runs the server is the way back in.
Artisan::command('marawder:reset-password {email}', function (string $email) {
    $user = User::firstWhere('email', mb_strtolower($email));
    if (! $user) {
        $this->error('No account has this email.');

        return 1;
    }
    $password = Str::password(16, symbols: false);
    DB::transaction(function () use ($user, $password) {
        $user->update(['password' => $password]);
        $user->tokens()->delete();
        DB::table('pairing_codes')->where('user_id', $user->id)->delete();
        DB::table('sessions')->where('user_id', $user->id)->delete();
    });
    $this->info("New password: $password");
    $this->line('Every device of this account was disconnected. Change the password on the "My account" page.');

    return 0;
})->purpose('Give an account a new password when the old one is lost');

Schedule::command('marawder:backup')->dailyAt('03:10')->withoutOverlapping();
Schedule::command('marawder:purge')->hourly()->withoutOverlapping();
Schedule::command('marawder:scan')->everySixHours();
Schedule::command('marawder:check-updates')->dailyAt('04:20');
Schedule::command('queue:prune-failed --hours=720')->daily();
