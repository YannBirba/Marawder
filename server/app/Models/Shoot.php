<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Shoot extends Model
{
    use HasUuids;

    // Requests are validated field by field before reaching a model.
    protected $guarded = [];

    protected function casts(): array
    {
        return ['shot_on' => 'date:Y-m-d'];
    }

    public function library(): BelongsTo
    {
        return $this->belongsTo(Library::class);
    }

    public function photos(): HasMany
    {
        return $this->hasMany(Photo::class);
    }
}
