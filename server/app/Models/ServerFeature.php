<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

/** A heavy feature with its own performance test and switch. */
class ServerFeature extends Model
{
    public const NAMES = ['editing', 'faces', 'eyes'];

    protected $primaryKey = 'name';

    protected $keyType = 'string';

    public $incrementing = false;

    protected $guarded = [];

    protected function casts(): array
    {
        return ['recommended' => 'boolean', 'measured_at' => 'datetime'];
    }

    public static function enabled(string $name): bool
    {
        $f = self::find($name);

        return $f !== null && ($f->mode === 'on' || ($f->mode === 'auto' && $f->recommended));
    }
}
