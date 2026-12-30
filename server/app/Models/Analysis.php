<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;

class Analysis extends Model
{
    use HasUuids;

    // Requests are validated field by field before reaching a model.
    protected $guarded = [];

    protected function casts(): array
    {
        return ['reasons' => 'array', 'eyes_closed' => 'boolean', 'best_in_stack' => 'boolean'];
    }
}
