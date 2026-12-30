<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Number;

class Locale
{
    public function handle(Request $request, Closure $next)
    {
        app()->setLocale($request->getPreferredLanguage(['en', 'fr']) ?? 'en');
        Number::useLocale(app()->getLocale());
        $response = $next($request);
        $response->headers->set('Content-Security-Policy', "default-src 'self'; img-src 'self' data:; frame-ancestors 'none'; form-action 'self'; base-uri 'none'");
        $response->headers->set('X-Content-Type-Options', 'nosniff');
        // Gallery links are secrets: never hand them to another site.
        $response->headers->set('Referrer-Policy', 'no-referrer');

        return $response;
    }
}
