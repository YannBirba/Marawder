<!doctype html>
<html lang="{{ app()->getLocale() }}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>{{ $share->title }}</title>
<link rel="stylesheet" href="/marawder.css">
</head>
<body class="gallery">
<header><strong>{{ $share->title }}</strong><span>{{ trans_choice(':count photo|:count photos', $photos->count()) }}</span></header>
<div class="photos">
@foreach ($photos as $p)
<a href="/g/{{ $token }}/{{ $p->id }}/screen"><img src="/g/{{ $token }}/{{ $p->id }}/thumb" loading="lazy" alt="{{ $p->name }}"></a>
@endforeach
</div>
</body>
</html>
