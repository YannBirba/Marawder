<?php

use App\Jobs\ScanLibrary;
use App\Models\Library;
use App\Services\Maintenance;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Schedule;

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

Schedule::command('marawder:backup')->dailyAt('03:10')->withoutOverlapping();
Schedule::command('marawder:purge')->hourly()->withoutOverlapping();
Schedule::command('marawder:scan')->everySixHours();
Schedule::command('marawder:check-updates')->dailyAt('04:20');
Schedule::command('queue:prune-failed --hours=720')->daily();
