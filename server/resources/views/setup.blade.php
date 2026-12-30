@extends('layout')
@section('title', __('Welcome to Marawder'))
@section('width', 'narrow')
@section('content')
<p>{{ __('Create the administrator account of this server.') }}</p>
<form method="post">@csrf
<label>{{ __('Name') }}<input name="name" value="{{ old('name') }}" required autocomplete="name"></label>
<label>{{ __('Email') }}<input name="email" type="email" value="{{ old('email') }}" required autocomplete="username"></label>
@include('password')
<button>{{ __('Create the account') }}</button>
</form>
@endsection
