@extends('layout')
@section('title', __('Server status'))
@section('content')
@if ($update)<p class="message">{{ __('Version :v is available.', ['v' => $update]) }}</p>@endif
<div class="scroll"><table>
<tr><th>{{ __('Database') }}</th><td>{!! $health['database'] ? e(__('Working')) : '<span class="bad-text">'.e(__('Failing')).'</span>' !!}</td><td></td></tr>
<tr><th>{{ __('Disk') }}</th><td>{{ __(':free free of :total', ['free' => Number::fileSize($free, 1), 'total' => Number::fileSize($total, 1)]) }}
@unless ($health['disk'])<span class="bad-text">{{ __('Almost full: uploads are refused.') }}</span>@endunless</td><td></td></tr>
<tr><th>{{ __('Pending jobs') }}</th><td>{{ $pending }}
@unless ($health['queue'])<span class="bad-text">{{ __('The oldest one has been waiting for more than 15 minutes.') }}</span>@endunless</td><td></td></tr>
<tr><th>{{ __('Failed jobs') }}</th><td>{{ $failed->count() }}</td><td>@if ($failed->isNotEmpty())<form method="post" action="/admin/retry">@csrf<button class="quiet">{{ __('Retry') }}</button></form>@endif</td></tr>
<tr><th>{{ __('Last database backup') }}</th><td>{!! $backup === null ? '<span class="'.($health['backup'] ? '' : 'bad-text').'">'.e(__('None yet')).'</span>' : e(now()->subSeconds($backup)->diffForHumans()) !!}</td>
<td><form method="post" action="/admin/backup">@csrf<button class="quiet">{{ __('Back up now') }}</button></form></td></tr>
<tr><th>{{ __('Photos without a preview') }}</th><td>{{ $unreadable }}</td><td></td></tr>
<tr><th>{{ __('Files missing from external libraries') }}</th><td>{{ $missing }}</td><td></td></tr>
<tr><th>{{ __('Failed exports') }}</th><td>{{ $failedExports }}</td><td></td></tr>
<tr><th>{{ __('Version') }}</th><td>{{ config('marawder.version') }}</td><td></td></tr>
</table></div>
<h2>{{ __('Heavy features') }}</h2>
<p>{{ __('Each one is tested on this machine. Automatic follows the result.') }}</p>
<div class="scroll"><table>
@foreach ($features as $f)
<tr><th>{{ __("feature.$f->name") }}</th>
<td>{{ $f->measured_ms === null ? '' : __(':s seconds', ['s' => Number::format($f->measured_ms / 1000, 2)]) }} {{ $f->note ? __("note.$f->note") : '' }}</td>
<td>{{ App\Models\ServerFeature::enabled($f->name) ? __('Enabled') : __('Disabled') }}</td>
<td><form class="row" method="post" action="/admin/features/{{ $f->name }}">@csrf
<select name="mode" aria-label="{{ __("feature.$f->name") }}">@foreach (['auto' => __('Automatic'), 'on' => __('On'), 'off' => __('Off')] as $k => $v)<option value="{{ $k }}" @selected($f->mode === $k)>{{ $v }}</option>@endforeach</select>
<button class="quiet">{{ __('Save') }}</button></form></td></tr>
@endforeach
</table></div>
<form method="post" action="/admin/measure">@csrf<p><button>{{ __('Run the test again') }}</button></p></form>
@endsection
