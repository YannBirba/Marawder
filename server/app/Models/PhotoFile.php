<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class PhotoFile extends Model
{
    use HasUuids;

    // Requests are validated field by field before reaching a model.
    protected $guarded = [];

    protected function casts(): array
    {
        return ['received_at' => 'datetime', 'missing' => 'boolean', 'size' => 'integer'];
    }

    public function photo(): BelongsTo
    {
        return $this->belongsTo(Photo::class);
    }

    /** Files whose path starts with this text, whatever the case. Uses an index. */
    public function scopeStartingWith($query, string $start)
    {
        return $query->whereRaw('lower(path) like lower(?)', [addcslashes($start, '%_\\').'%']);
    }

    public function library(): BelongsTo
    {
        return $this->belongsTo(Library::class);
    }

    public function absolutePath(): string
    {
        return $this->library->absoluteRoot().'/'.$this->path;
    }
}
