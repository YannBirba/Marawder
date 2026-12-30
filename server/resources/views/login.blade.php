@extends('layout')
@section('title', __('Log in'))
@section('width', 'narrow')
@section('content')
<form method="post">@csrf
<label>{{ __('Email') }}<input name="email" type="email" value="{{ old('email') }}" required autocomplete="username"></label>
<label>{{ __('Password') }}<input name="password" type="password" required autocomplete="current-password"></label>
<button>{{ __('Log in') }}</button>
</form>
@endsection
