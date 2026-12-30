@extends('layout')
@section('title', __('Private gallery'))
@section('width', 'narrow')
@section('content')
<form method="post" action="/g/{{ $token }}">@csrf
<label>{{ __('Password') }}<input name="password" type="password" required autocomplete="off"></label>
<button>{{ __('Open') }}</button>
</form>
@endsection
