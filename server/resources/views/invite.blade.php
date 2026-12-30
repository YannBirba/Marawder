@extends('layout')
@section('title', __('You are invited'))
@section('width', 'narrow')
@section('content')
<p>{{ __('Account for :email', ['email' => $invitation->email]) }}</p>
<form method="post" action="/invite/{{ $token }}">@csrf
<label>{{ __('Name') }}<input name="name" value="{{ old('name') }}" required autocomplete="name"></label>
@include('password')
<button>{{ __('Create the account') }}</button>
</form>
@endsection
