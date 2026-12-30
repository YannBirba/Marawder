<!doctype html>
<html lang="{{ app()->getLocale() }}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>@yield('title') · Marawder</title>
<link rel="stylesheet" href="/marawder.css">
</head>
<body>
<header>
<strong>Ma<span>raw</span>der</strong>
@auth
<a href="/account">{{ __('My account') }}</a>
@if (auth()->user()->is_admin)
<a href="/admin">{{ __('Server status') }}</a>
<a href="/admin/libraries">{{ __('Libraries') }}</a>
<a href="/admin/users">{{ __('Accounts') }}</a>
@endif
<form method="post" action="/logout">@csrf<button class="quiet">{{ __('Log out') }}</button></form>
@endauth
</header>
<main class="@yield('width')">
<h1>@yield('title')</h1>
@if (session('ok'))<p class="message" role="status">{{ session('ok') }}</p>@endif
@if ($errors->any())<p class="message bad" role="alert">{{ $errors->first() }}</p>@endif
@yield('content')
</main>
</body>
</html>
