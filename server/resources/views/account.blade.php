@extends('layout')
@section('title', __('My account'))
@section('content')
<p>{{ $user->name }}, <span class="soft">{{ $user->email }}</span></p>
<h2>{{ __('Devices') }}</h2>
@if ($devices->isEmpty())
<p>{{ __('No device yet. Install the app, then scan a QR code or enter this address, your email and your password.') }}</p>
@else
<div class="scroll"><table>
@foreach ($devices as $d)
<tr><td>{{ $d->name }}</td><td class="soft">{{ $d->last_used_at ? __('Last used :when', ['when' => $d->last_used_at->diffForHumans()]) : __('Never used') }}</td>
<td><form method="post" action="/account/devices/{{ $d->id }}">@csrf @method('delete')<button class="quiet">{{ __('Disconnect') }}</button></form></td></tr>
@endforeach
</table></div>
@endif
<form method="post" action="/account/pair">@csrf<p><button>{{ __('Add a device with a QR code') }}</button></p></form>
<h2>{{ __('Change my password') }}</h2>
<form method="post" action="/account/password">@csrf
<label>{{ __('Current password') }}<input name="current_password" type="password" required autocomplete="current-password"></label>
@include('password')
<button>{{ __('Change my password') }}</button>
</form>
@endsection
