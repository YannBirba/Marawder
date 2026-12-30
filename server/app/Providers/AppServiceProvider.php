<?php

namespace App\Providers;

use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    public function boot(): void
    {
        // Per address, and per account so that many addresses do not help.
        RateLimiter::for('login', fn (Request $r) => [
            Limit::perMinute(10)->by('ip:'.$r->ip()),
            Limit::perHour(60)->by('account:'.mb_strtolower((string) $r->input('email', 'code'.$r->ip()))),
        ]);
    }
}
