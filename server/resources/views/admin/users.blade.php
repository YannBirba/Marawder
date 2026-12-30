@extends('layout')
@section('title', __('Accounts'))
@section('content')
@if (session('link'))<p class="message">{{ __('Send this link to the person. It is shown only once and works for 7 days:') }}<br><strong>{{ session('link') }}</strong></p>@endif
<div class="scroll"><table>
@foreach ($users as $u)
<tr><td>{{ $u->name }}<br><span class="soft">{{ $u->email }}</span></td>
<td>@foreach ($u->libraries as $l){{ $l->name }}: {{ __("role.{$l->pivot->role}") }}<br>@endforeach</td>
<td>@if ($u->id !== auth()->id())<form method="post" action="/admin/users/{{ $u->id }}">@csrf @method('delete')<button class="quiet">{{ __('Delete') }}</button></form>@endif</td></tr>
@endforeach
</table></div>
<h2>{{ __('Invite someone') }}</h2>
<form class="row" method="post" action="/admin/invitations">@csrf
<label>{{ __('Email') }}<input name="email" type="email" required></label>
<label>{{ __('Library') }}<select name="library_id">@foreach ($libraries as $l)<option value="{{ $l->id }}">{{ $l->name }}</option>@endforeach</select></label>
<label>{{ __('Role') }}<select name="role">@foreach (['sorter', 'viewer', 'owner'] as $r)<option value="{{ $r }}">{{ __("role.$r") }}</option>@endforeach</select></label>
<button>{{ __('Create the invitation') }}</button>
</form>
@if ($invitations->isNotEmpty())<p class="soft">{{ __('Waiting for an answer:') }} {{ $invitations->pluck('email')->join(', ') }}</p>@endif
<h2>{{ __('Change an access') }}</h2>
<form class="row" method="post" action="/admin/members">@csrf
<label>{{ __('Account') }}<select name="user_id">@foreach ($users as $u)<option value="{{ $u->id }}">{{ $u->name }}</option>@endforeach</select></label>
<label>{{ __('Library') }}<select name="library_id">@foreach ($libraries as $l)<option value="{{ $l->id }}">{{ $l->name }}</option>@endforeach</select></label>
<label>{{ __('Role') }}<select name="role">@foreach (['viewer', 'sorter', 'owner', 'none'] as $r)<option value="{{ $r }}">{{ __("role.$r") }}</option>@endforeach</select></label>
<button>{{ __('Save') }}</button>
</form>
@endsection
