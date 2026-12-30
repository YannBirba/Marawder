@extends('layout')
@section('title', __('Libraries'))
@section('content')
@foreach ($libraries as $l)
<h2>{{ $l->name }}</h2>
<p class="soft">{{ $l->kind === 'managed' ? __('Organized by Marawder') : __('Existing folder: :path', ['path' => $l->root]) }}, {{ trans_choice(':count photo|:count photos', $l->photos_count) }}@if ($l->kind === 'external'), {{ $l->scanned_at ? __('scanned :when', ['when' => $l->scanned_at->diffForHumans()]) : __('never scanned') }}@endif</p>
<form class="row" method="post" action="/admin/libraries/{{ $l->id }}">@csrf @method('put')
<label>{{ __('Name') }}<input name="name" value="{{ $l->name }}" required></label>
<label>{{ __('Days in the trash') }}<input name="trash_days" type="number" min="1" max="3650" value="{{ $l->trash_days }}" required></label>
<label>{{ __('XMP file names') }}<select name="xmp_style"><option value="adobe" @selected($l->xmp_style === 'adobe')>IMG_1234.xmp (Lightroom)</option><option value="darktable" @selected($l->xmp_style === 'darktable')>IMG_1234.CR3.xmp (darktable)</option></select></label>
<label>{{ __('Language of color names') }}<select name="label_language"><option value="en" @selected($l->label_language === 'en')>Red, Blue…</option><option value="fr" @selected($l->label_language === 'fr')>Rouge, Bleu…</option></select></label>
<label>{{ __('Immich address') }}<input name="immich_url" type="url" value="{{ $l->immich_url }}" placeholder="https://immich.example.com"></label>
<label>{{ $l->immich_key ? __('Immich API key (saved, leave empty to keep)') : __('Immich API key') }}<input name="immich_key" type="password" autocomplete="off"></label>
@if ($l->kind === 'external')
<label class="check"><input type="checkbox" name="can_write_xmp" value="1" @checked($l->can_write_xmp)>{{ __('Allow writing XMP files in this folder') }}</label>
<label class="check"><input type="checkbox" name="can_delete" value="1" @checked($l->can_delete)>{{ __('Allow deleting photos from this folder') }}</label>
@endif
<button>{{ __('Save') }}</button>
</form>
@if ($l->kind === 'external')<form method="post" action="/admin/libraries/{{ $l->id }}/scan">@csrf<p><button class="quiet">{{ __('Scan now') }}</button></p></form>@endif
@endforeach
<h2>{{ __('New library') }}</h2>
<form class="row" method="post" action="/admin/libraries">@csrf
<label>{{ __('Name') }}<input name="name" required></label>
<label>{{ __('Kind') }}<select name="kind"><option value="managed">{{ __('Organized by Marawder') }}</option><option value="external" @disabled(! $roots)>{{ __('Existing folder') }}</option></select></label>
<label>{{ __('Folder on the server') }}<input name="root" placeholder="{{ reset($roots) ?: __('For an existing folder only') }}"></label>
<button>{{ __('Create') }}</button>
</form>
@unless ($roots)<p class="soft">{{ __('To use an existing folder, list it first in MARAWDER_EXTERNAL_ROOTS.') }}</p>@endunless
@endsection
