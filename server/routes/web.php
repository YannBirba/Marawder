<?php

use App\Http\Controllers\Web\AccountController;
use App\Http\Controllers\Web\AdminController;
use App\Http\Controllers\Web\GalleryController;
use App\Http\Middleware\Admin;
use App\Services\Maintenance;
use Illuminate\Support\Facades\Route;

Route::get('/health', function (Maintenance $m) {
    $checks = $m->health();

    return response()->json(['ok' => ! in_array(false, $checks, true), 'checks' => $checks], in_array(false, $checks, true) ? 503 : 200);
})->withoutMiddleware('web');

Route::get('/', [AccountController::class, 'home']);
Route::get('/setup', [AccountController::class, 'setupForm']);
Route::post('/setup', [AccountController::class, 'setup'])->middleware('throttle:login');
Route::get('/invite/{token}', [AccountController::class, 'inviteForm']);
Route::post('/invite/{token}', [AccountController::class, 'acceptInvite'])->middleware('throttle:login');

Route::middleware('guest')->group(function () {
    Route::get('/login', [AccountController::class, 'loginForm'])->name('login');
    Route::post('/login', [AccountController::class, 'login'])->middleware('throttle:login');
});

Route::middleware('auth')->group(function () {
    Route::post('/logout', [AccountController::class, 'logout']);
    Route::get('/account', [AccountController::class, 'account']);
    Route::post('/account/password', [AccountController::class, 'password'])->middleware('throttle:10,1');
    Route::post('/account/pair', [AccountController::class, 'pair'])->middleware('throttle:20,1');
    Route::delete('/account/devices/{token}', [AccountController::class, 'revoke'])->whereNumber('token');

    Route::middleware(Admin::class)->prefix('admin')->group(function () {
        Route::get('/', [AdminController::class, 'status']);
        Route::post('/retry', [AdminController::class, 'retry']);
        Route::post('/backup', [AdminController::class, 'backup']);
        Route::post('/measure', [AdminController::class, 'measure']);
        Route::post('/features/{name}', [AdminController::class, 'feature']);
        Route::get('/users', [AdminController::class, 'users']);
        Route::post('/invitations', [AdminController::class, 'invite']);
        Route::post('/members', [AdminController::class, 'member']);
        Route::delete('/users/{user}', [AdminController::class, 'deleteUser'])->whereUuid('user');
        Route::get('/libraries', [AdminController::class, 'libraries']);
        Route::post('/libraries', [AdminController::class, 'createLibrary']);
        Route::put('/libraries/{library}', [AdminController::class, 'updateLibrary'])->whereUuid('library');
        Route::post('/libraries/{library}/scan', [AdminController::class, 'scan'])->whereUuid('library');
    });
});

Route::prefix('g/{token}')->group(function () {
    Route::get('/', [GalleryController::class, 'show']);
    Route::post('/', [GalleryController::class, 'unlock'])->middleware('throttle:10,1');
    Route::get('/{photo}/{size}', [GalleryController::class, 'image'])->whereIn('size', ['thumb', 'screen']);
});
