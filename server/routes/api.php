<?php

use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\PhotoController;
use App\Http\Controllers\Api\SyncController;
use App\Http\Controllers\Api\UploadController;
use Illuminate\Support\Facades\Route;

Route::pattern('photo', '[0-9a-fA-F-]{36}');
Route::pattern('file', '[0-9a-fA-F-]{36}');
Route::pattern('shoot', '[0-9a-fA-F-]{36}');

Route::middleware('throttle:login')->group(function () {
    Route::post('login', [AuthController::class, 'login']);
    Route::post('pair', [AuthController::class, 'pair']);
});

Route::middleware('auth:sanctum')->group(function () {
    Route::get('me', [AuthController::class, 'me']);
    Route::post('logout', [AuthController::class, 'logout']);

    Route::prefix('libraries/{library}')->group(function () {
        Route::get('changes', [SyncController::class, 'changes']);
        Route::post('decisions', [SyncController::class, 'decisions']);
        Route::patch('shoots/{shoot}', [SyncController::class, 'renameShoot']);
        Route::post('photos', [UploadController::class, 'announce']);
        Route::post('photos/state', [UploadController::class, 'states']);
        Route::post('trash', [PhotoController::class, 'trash']);
        Route::post('restore', [PhotoController::class, 'restore']);
        Route::post('exports', [PhotoController::class, 'export']);
        Route::get('activity', [PhotoController::class, 'activity']);
        Route::get('shares', [PhotoController::class, 'shares']);
        Route::post('shares', [PhotoController::class, 'share']);
    });

    Route::put('photos/{photo}/edit', [SyncController::class, 'edit']);
    Route::delete('photos/{photo}/edit', [SyncController::class, 'resetEdit']);
    Route::put('photos/{photo}/previews/{size}', [UploadController::class, 'preview'])->whereIn('size', ['thumb', 'screen']);
    Route::get('photos/{photo}/previews/{size}', [PhotoController::class, 'preview'])->whereIn('size', ['thumb', 'screen', 'full']);
    Route::put('files/{file}/content', [UploadController::class, 'content']);
    Route::post('exports/{export}/retry', [PhotoController::class, 'retryExport']);
    Route::get('exports/{export}/photos/{photo}', [PhotoController::class, 'exportedJpeg']);
    Route::delete('shares/{share}', [PhotoController::class, 'unshare']);
});
