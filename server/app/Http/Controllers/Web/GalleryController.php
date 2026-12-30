<?php

namespace App\Http\Controllers\Web;

use App\Http\Controllers\Api\PhotoController;
use App\Models\Photo;
use App\Models\Share;
use App\Services\Developer;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\File;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;

/** Public pages. They reach the photos of one share and nothing else. */
class GalleryController
{
    public function show(Request $request, string $token)
    {
        $share = $this->share($token);
        if (! $this->unlocked($request, $share)) {
            return response()->view('gallery.password', ['token' => $token], 401);
        }

        return view('gallery.show', ['share' => $share, 'token' => $token, 'photos' => $this->photos($share)->get()]);
    }

    public function unlock(Request $request, string $token)
    {
        $share = $this->share($token);
        $password = $request->validate(['password' => 'required|string|max:200'])['password'];
        if ($share->password !== null && ! Hash::check($password, $share->password)) {
            return back()->withErrors(['password' => __('Wrong password.')]);
        }
        $request->session()->put("share.{$share->id}", hash('sha256', (string) $share->password));

        return redirect("/g/$token");
    }

    public function image(Request $request, Developer $developer, string $token, string $photo, string $size)
    {
        $share = $this->share($token);
        abort_unless($this->unlocked($request, $share), 401);
        abort_unless(Str::isUuid($photo), 404);
        $photo = $this->photos($share)->with('edit')->findOrFail($photo);
        $path = $photo->previewPath($size);
        abort_unless(is_file($path), 404);

        return PhotoController::jpeg($photo->edit ? $this->edited($developer, $photo, $path, $size) : $path);
    }

    private function edited(Developer $developer, Photo $photo, string $path, string $size): string
    {
        $key = substr(hash('sha256', json_encode($photo->edit->settings()).filemtime($path)), 0, 16);
        $target = config('marawder.data')."/shared/{$photo->id}-$size-$key.jpg";
        if (! is_file($target)) {
            File::ensureDirectoryExists(dirname($target));
            $old = glob(dirname($target)."/{$photo->id}-$size-*.jpg") ?: [];
            $developer->applyTo($path, $photo->edit, $target);
            array_map(unlink(...), $old);
        }

        return $target;
    }

    private function share(string $token): Share
    {
        return Share::where('token_hash', hash('sha256', $token))->where('expires_at', '>', now())->firstOrFail();
    }

    private function photos(Share $share)
    {
        return $share->photos()->where('state', '!=', 'trashed')->whereNotNull('preview_at');
    }

    private function unlocked(Request $request, Share $share): bool
    {
        return $share->password === null || $request->session()->get("share.{$share->id}") === hash('sha256', $share->password);
    }
}
