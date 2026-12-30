<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;

class Share extends Model
{
    use HasUuids;

    // Requests are validated field by field before reaching a model.
    protected $guarded = [];

    protected $hidden = ['token_hash', 'password'];

    protected function casts(): array
    {
        return ['expires_at' => 'datetime', 'password' => 'hashed'];
    }

    public function library(): BelongsTo
    {
        return $this->belongsTo(Library::class);
    }

    public function photos(): BelongsToMany
    {
        return $this->belongsToMany(Photo::class, 'share_items')->withPivot('position')->orderByPivot('position');
    }
}
