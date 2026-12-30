<?php

namespace App\Services;

use Illuminate\Support\Facades\Http;

/** The optional analysis container. It only ever sees small previews. */
class Vision
{
    public function available(): bool
    {
        return (bool) config('marawder.vision_url');
    }

    /** @return array{model_version: string, sharpness: float, exposure: float, faces: array, reasons: string[], best_score: float, timings_ms: array} */
    public function analyze(string $jpeg, bool $eyes): array
    {
        return Http::timeout(60)->connectTimeout(5)->withBody(file_get_contents($jpeg), 'image/jpeg')
            ->post(rtrim(config('marawder.vision_url'), '/').'/analyze?eyes='.($eyes ? 1 : 0))->throw()->json();
    }
}
