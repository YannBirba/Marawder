<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;

class Edit extends Model
{
    use HasUuids;

    // Requests are validated field by field before reaching a model.
    protected $guarded = [];

    protected $primaryKey = 'photo_id';

    public const FIELDS = ['exposure', 'temperature', 'tint', 'crop_x', 'crop_y', 'crop_w', 'crop_h', 'angle'];

    public function settings(): array
    {
        return array_map(floatval(...), $this->only(self::FIELDS));
    }
}
