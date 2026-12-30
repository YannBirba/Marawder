<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;

class Export extends Model
{
    use HasUuids;

    // Requests are validated field by field before reaching a model.
    protected $guarded = [];

    public function library(): BelongsTo
    {
        return $this->belongsTo(Library::class);
    }

    public function photos(): BelongsToMany
    {
        return $this->belongsToMany(Photo::class, 'export_items')->withPivot('state', 'error');
    }
}
