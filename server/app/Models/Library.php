<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Support\Facades\DB;
use LogicException;

class Library extends Model
{
    use HasUuids;

    // Requests are validated field by field before reaching a model.
    protected $guarded = [];

    protected $hidden = ['immich_key', 'root'];

    protected function casts(): array
    {
        return [
            'can_write_xmp' => 'boolean', 'can_delete' => 'boolean',
            'immich_key' => 'encrypted', 'scanned_at' => 'datetime',
        ];
    }

    public function members(): BelongsToMany
    {
        return $this->belongsToMany(User::class, 'library_members')->withPivot('role');
    }

    public function shoots(): HasMany
    {
        return $this->hasMany(Shoot::class);
    }

    public function photos(): HasMany
    {
        return $this->hasMany(Photo::class);
    }

    /** Managed libraries live in the data folder, external ones where they are. */
    public function absoluteRoot(): string
    {
        return $this->kind === 'managed'
            ? config('marawder.data').'/libraries/'.$this->root
            : $this->root;
    }

    /**
     * Reserves one number per changed row and returns the first. The library row
     * stays locked until the transaction ends, so a device can never read
     * change 8 and then miss a late change 7.
     */
    public function reserveRevisions(int $count = 1): int
    {
        if (DB::transactionLevel() === 0) {
            throw new LogicException('Revisions must be reserved inside a transaction.');
        }

        $last = DB::selectOne(
            'update libraries set revision = revision + ? where id = ? returning revision', [$count, $this->id],
        )->revision;

        return $last - $count + 1;
    }

    /** Marks photos as changed so that every device receives them again. */
    public function touchPhotos(iterable $ids): void
    {
        $ids = collect($ids)->unique()->values();
        if ($ids->isEmpty()) {
            return;
        }
        $first = $this->reserveRevisions($ids->count());
        foreach ($ids as $i => $id) {
            DB::table('photos')->where('id', $id)->update(['revision' => $first + $i, 'updated_at' => now()]);
        }
    }
}
