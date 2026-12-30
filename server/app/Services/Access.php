<?php

namespace App\Services;

use App\Models\Library;
use App\Models\Photo;
use App\Models\User;
use Illuminate\Support\Str;

/** The only way controllers reach a library or a photo. */
class Access
{
    private const RANK = ['viewer' => 1, 'sorter' => 2, 'owner' => 3];

    public static function library(User $user, string $id, string $role): Library
    {
        // Not a member: answer as if it did not exist.
        abort_unless(Str::isUuid($id), 404);
        $library = $user->libraries()->findOrFail($id);
        abort_unless(self::RANK[$library->pivot->role] >= self::RANK[$role], 403, 'role_too_low');

        return $library;
    }

    public static function photo(User $user, string $id, string $role): Photo
    {
        abort_unless(Str::isUuid($id), 404);
        $photo = Photo::findOrFail($id);
        $photo->setRelation('library', self::library($user, $photo->library_id, $role));

        return $photo;
    }
}
