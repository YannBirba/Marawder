<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('users', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->text('name');
            $t->text('email')->unique();
            $t->text('password');
            $t->boolean('is_admin')->default(false);
            $t->rememberToken();
            $t->timestampsTz();
        });

        Schema::create('sessions', function (Blueprint $t) {
            $t->string('id')->primary();
            $t->foreignUuid('user_id')->nullable()->index();
            $t->string('ip_address', 45)->nullable();
            $t->text('user_agent')->nullable();
            $t->longText('payload');
            $t->integer('last_activity')->index();
        });

        Schema::create('personal_access_tokens', function (Blueprint $t) {
            $t->id();
            $t->uuidMorphs('tokenable');
            $t->text('name');
            $t->string('token', 64)->unique();
            $t->text('abilities')->nullable();
            $t->timestampTz('last_used_at')->nullable();
            $t->timestampTz('expires_at')->nullable();
            $t->timestampsTz();
        });

        Schema::create('libraries', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->text('name');
            $t->text('kind');
            $t->text('root')->unique();
            $t->text('xmp_style')->default('adobe');
            $t->text('label_language')->default('en');
            $t->integer('trash_days')->default(30);
            $t->boolean('can_write_xmp')->default(true);
            $t->boolean('can_delete')->default(true);
            $t->text('immich_url')->nullable();
            $t->text('immich_key')->nullable();
            // Raised by every change, under a row lock: see Library::nextRevision.
            $t->bigInteger('revision')->default(0);
            $t->timestampTz('scanned_at')->nullable();
            $t->timestampsTz();
        });

        Schema::create('library_members', function (Blueprint $t) {
            $t->foreignUuid('library_id')->constrained()->cascadeOnDelete();
            $t->foreignUuid('user_id')->index()->constrained()->cascadeOnDelete();
            $t->text('role');
            $t->primary(['library_id', 'user_id']);
        });

        Schema::create('invitations', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->string('token_hash', 64)->unique();
            $t->text('email');
            $t->foreignUuid('library_id')->nullable()->index()->constrained()->cascadeOnDelete();
            $t->text('role')->default('viewer');
            $t->timestampTz('expires_at');
            $t->timestampTz('used_at')->nullable();
            $t->timestampsTz();
        });

        Schema::create('pairing_codes', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->string('code_hash', 64)->unique();
            $t->foreignUuid('user_id')->index()->constrained()->cascadeOnDelete();
            $t->timestampTz('expires_at');
            $t->timestampTz('used_at')->nullable();
            $t->timestampsTz();
        });

        Schema::create('shoots', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->foreignUuid('library_id')->constrained()->cascadeOnDelete();
            $t->text('name');
            $t->date('shot_on');
            $t->bigInteger('revision');
            $t->timestampsTz();
            $t->index(['library_id', 'revision']);
        });

        Schema::create('photos', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->foreignUuid('library_id')->constrained()->cascadeOnDelete();
            $t->foreignUuid('shoot_id')->index()->constrained()->restrictOnDelete();
            $t->uuid('stack_id')->nullable()->index();
            $t->text('name');
            $t->timestampTz('captured_at')->nullable();
            $t->text('camera')->default('');
            $t->integer('width')->default(0);
            $t->integer('height')->default(0);
            $t->text('state')->default('announced');
            $t->text('state_before_trash')->nullable();
            $t->timestampTz('trashed_at')->nullable();
            $t->timestampTz('preview_at')->nullable();
            $t->text('preview_error')->nullable();
            $t->bigInteger('revision');
            $t->timestampsTz();
            $t->index(['library_id', 'revision']);
            $t->index(['state', 'trashed_at']);
        });

        Schema::create('photo_files', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->foreignUuid('photo_id')->index()->constrained()->cascadeOnDelete();
            $t->foreignUuid('library_id')->constrained()->cascadeOnDelete();
            $t->text('role');
            $t->text('path');
            $t->bigInteger('size');
            $t->string('sha256', 64)->nullable(); // Unknown for external libraries.
            $t->bigInteger('modified_at')->nullable();
            $t->timestampTz('received_at')->nullable();
            $t->boolean('missing')->default(false);
            $t->timestampsTz();
            $t->unique(['library_id', 'path']);
            $t->index(['library_id', 'sha256']);
        });

        // Lets devices learn that a photo is gone for good.
        Schema::create('deleted_photos', function (Blueprint $t) {
            $t->uuid('photo_id')->primary();
            $t->foreignUuid('library_id')->constrained()->cascadeOnDelete();
            $t->bigInteger('revision');
            $t->index(['library_id', 'revision']);
        });

        Schema::create('decisions', function (Blueprint $t) {
            $t->foreignUuid('photo_id')->primary()->constrained()->cascadeOnDelete();
            $t->text('verdict')->default('undecided');
            $t->smallInteger('stars')->default(0);
            $t->text('color')->default('none');
            $t->foreignUuid('user_id')->nullable()->index()->constrained()->nullOnDelete();
            $t->timestampTz('decided_at', 3);
            $t->timestampsTz();
        });

        Schema::create('edits', function (Blueprint $t) {
            $t->foreignUuid('photo_id')->primary()->constrained()->cascadeOnDelete();
            $t->decimal('exposure', 4, 2)->default(0); // Stops.
            $t->smallInteger('temperature')->default(0); // Relative to the camera.
            $t->smallInteger('tint')->default(0);
            $t->decimal('crop_x', 6, 5)->default(0); // Fractions of the image.
            $t->decimal('crop_y', 6, 5)->default(0);
            $t->decimal('crop_w', 6, 5)->default(1);
            $t->decimal('crop_h', 6, 5)->default(1);
            $t->decimal('angle', 5, 2)->default(0); // Degrees, clockwise.
            $t->timestampsTz();
        });

        Schema::create('analyses', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->foreignUuid('photo_id')->constrained()->cascadeOnDelete();
            $t->text('source');
            $t->text('model_version');
            $t->double('sharpness')->nullable();
            $t->double('exposure')->nullable();
            $t->integer('faces')->nullable();
            $t->boolean('eyes_closed')->nullable();
            $t->boolean('best_in_stack')->default(false);
            $t->jsonb('reasons')->default('[]');
            $t->timestampsTz();
            $t->unique(['photo_id', 'source', 'model_version']);
        });

        Schema::create('exports', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->foreignUuid('library_id')->index()->constrained()->cascadeOnDelete();
            $t->foreignUuid('user_id')->nullable()->index()->constrained()->nullOnDelete();
            $t->text('kind');
            $t->timestampsTz();
        });

        Schema::create('export_items', function (Blueprint $t) {
            $t->foreignUuid('export_id')->constrained()->cascadeOnDelete();
            $t->foreignUuid('photo_id')->index()->constrained()->cascadeOnDelete();
            $t->text('state')->default('pending');
            $t->text('error')->nullable();
            $t->primary(['export_id', 'photo_id']);
        });

        Schema::create('shares', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->foreignUuid('library_id')->index()->constrained()->cascadeOnDelete();
            $t->foreignUuid('user_id')->nullable()->index()->constrained()->nullOnDelete();
            $t->text('title');
            $t->string('token_hash', 64)->unique();
            $t->text('password')->nullable();
            $t->timestampTz('expires_at');
            $t->timestampsTz();
        });

        Schema::create('share_items', function (Blueprint $t) {
            $t->foreignUuid('share_id')->constrained()->cascadeOnDelete();
            $t->foreignUuid('photo_id')->index()->constrained()->cascadeOnDelete();
            $t->integer('position');
            $t->primary(['share_id', 'photo_id']);
        });

        Schema::create('server_features', function (Blueprint $t) {
            $t->text('name')->primary();
            $t->text('mode')->default('auto');
            $t->boolean('recommended')->default(false);
            $t->integer('measured_ms')->nullable();
            $t->text('note')->nullable();
            $t->timestampTz('measured_at')->nullable();
            $t->timestampsTz();
        });

        foreach ([
            'libraries' => [
                "kind in ('managed','external')",
                "xmp_style in ('adobe','darktable')",
                'trash_days between 1 and 3650',
            ],
            'library_members' => ["role in ('owner','sorter','viewer')"],
            'invitations' => ["role in ('owner','sorter','viewer')"],
            'photos' => [
                "state in ('announced','not_sent','received','trashed')",
                "(state = 'trashed') = (trashed_at is not null and state_before_trash is not null)",
            ],
            'photo_files' => ["role in ('raw','jpeg','heic','xmp')", 'size > 0'],
            'decisions' => [
                "verdict in ('undecided','keep','reject')",
                'stars between 0 and 5',
                "color in ('none','red','yellow','green','blue','purple')",
            ],
            'edits' => [
                'exposure between -5 and 5',
                'temperature between -100 and 100',
                'tint between -100 and 100',
                'angle between -45 and 45',
                'crop_x >= 0 and crop_y >= 0 and crop_w > 0 and crop_h > 0 and crop_x + crop_w <= 1.00001 and crop_y + crop_h <= 1.00001',
            ],
            'analyses' => ["source in ('app','server')"],
            'exports' => ["kind in ('xmp','immich','jpeg')"],
            'export_items' => ["state in ('pending','done','failed')"],
            'server_features' => ["mode in ('auto','on','off')"],
        ] as $table => $checks) {
            foreach ($checks as $i => $check) {
                DB::statement("alter table $table add constraint {$table}_check_$i check ($check)");
            }
        }
    }

    public function down(): void
    {
        foreach ([
            'server_features', 'share_items', 'shares', 'export_items', 'exports', 'analyses',
            'edits', 'decisions', 'deleted_photos', 'photo_files', 'photos', 'shoots',
            'pairing_codes', 'invitations', 'library_members', 'libraries',
            'personal_access_tokens', 'sessions', 'users',
        ] as $table) {
            Schema::dropIfExists($table);
        }
    }
};
