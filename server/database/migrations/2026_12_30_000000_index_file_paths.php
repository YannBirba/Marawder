<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

/** Finds the files of one photo by the start of their path, in any library size. */
return new class extends Migration
{
    public function up(): void
    {
        DB::statement('create index photo_files_path_prefix on photo_files (library_id, lower(path) text_pattern_ops)');
    }

    public function down(): void
    {
        DB::statement('drop index photo_files_path_prefix');
    }
};
