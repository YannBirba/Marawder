<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;

class Photo extends Model
{
    use HasUuids;

    // Requests are validated field by field before reaching a model.
    protected $guarded = [];

    protected function casts(): array
    {
        return ['captured_at' => 'datetime', 'trashed_at' => 'datetime', 'preview_at' => 'datetime'];
    }

    public function library(): BelongsTo
    {
        return $this->belongsTo(Library::class);
    }

    public function shoot(): BelongsTo
    {
        return $this->belongsTo(Shoot::class);
    }

    public function files(): HasMany
    {
        return $this->hasMany(PhotoFile::class);
    }

    public function decision(): HasOne
    {
        return $this->hasOne(Decision::class);
    }

    public function edit(): HasOne
    {
        return $this->hasOne(Edit::class);
    }

    public function analyses(): HasMany
    {
        return $this->hasMany(Analysis::class);
    }

    /** The RAW file if there is one, else the JPEG or HEIC. */
    public function original(): ?PhotoFile
    {
        $order = ['raw' => 0, 'heic' => 1, 'jpeg' => 2];

        return $this->files->where('role', '!=', 'xmp')->sortBy(fn ($f) => $order[$f->role])->first();
    }

    public function previewPath(string $size): string
    {
        return config('marawder.data').'/previews/'.substr($this->id, -2)."/{$this->id}-$size.jpg";
    }

    /** What devices receive. */
    public function toSync(): array
    {
        $analysis = $this->analyses->sortByDesc('created_at')
            ->sortBy(fn ($a) => $a->source === 'server' ? 0 : 1)->first();

        return [
            'id' => $this->id,
            'shoot_id' => $this->shoot_id,
            'stack_id' => $this->stack_id,
            'name' => $this->name,
            'captured_at' => $this->captured_at?->toIso8601ZuluString(),
            'camera' => $this->camera,
            'width' => $this->width,
            'height' => $this->height,
            'state' => $this->state,
            'trashed_at' => $this->trashed_at?->toIso8601ZuluString(),
            'has_preview' => $this->preview_at !== null,
            'preview_error' => $this->preview_error,
            'files' => $this->files->map(fn ($f) => [
                'id' => $f->id, 'role' => $f->role, 'name' => basename($f->path),
                'size' => $f->size, 'received' => $f->received_at !== null, 'missing' => $f->missing,
            ])->values(),
            'decision' => $this->decision ? [
                'verdict' => $this->decision->verdict,
                'stars' => $this->decision->stars,
                'color' => $this->decision->color,
                'decided_at' => $this->decision->decided_at->toIso8601ZuluString('millisecond'),
            ] : null,
            'edit' => $this->edit?->settings(),
            'analysis' => $analysis?->only(['source', 'sharpness', 'exposure', 'faces', 'eyes_closed', 'best_in_stack', 'reasons']),
            'revision' => $this->revision,
        ];
    }
}
