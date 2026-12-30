<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;

class Decision extends Model
{
    use HasUuids;

    // Requests are validated field by field before reaching a model.
    protected $guarded = [];

    protected $primaryKey = 'photo_id';

    // Milliseconds matter: two devices may decide within the same second.
    protected $dateFormat = 'Y-m-d H:i:s.vP';

    protected function casts(): array
    {
        return ['decided_at' => 'datetime'];
    }
}
