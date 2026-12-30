@extends('layout')
@section('title', __('Add a device'))
@section('width', 'narrow')
@section('content')
<p>{{ __('Open Marawder on your phone and scan this code. It works once, for 5 minutes.') }}</p>
<img class="qr" src="{{ $qr }}" alt="{{ __('QR code') }}">
<p><a href="{{ $link }}">{{ __('Reading this on the phone itself? Open the app here.') }}</a></p>
<p><a href="/account">{{ __('Back to my account') }}</a></p>
@endsection
