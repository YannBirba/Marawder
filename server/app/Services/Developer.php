<?php

namespace App\Services;

use App\Models\Edit;
use App\Models\Photo;

/**
 * Applies the three settings and produces a JPEG. The app shows the same
 * computation on its preview; keep both in step (app/lib/core/edit_math.dart).
 *
 * In linear light: rgb * 2^exposure * white balance gains, clipped to 1.
 * Then: rotate around the centre, enlarge just enough to fill the frame, crop.
 */
class Developer
{
    public function __construct(private Previews $previews) {}

    /** Develops the original at full size. */
    public function export(Photo $photo, string $target): void
    {
        $file = $photo->original();
        $edit = $photo->edit ?? new Edit($this->neutral());
        if ($file?->role !== 'raw') {
            $this->render($this->previews->fullJpeg($photo), 'jpeg', $edit, $target, srgb: true);

            return;
        }
        $tif = $target.'.'.bin2hex(random_bytes(4)).'.tif';
        try {
            // 16-bit linear sRGB, camera white balance.
            Tools::run(['dcraw', '-w', '-4', '-T', '-o', '1', '-Z', $tif, $file->absolutePath()], 180);
            $this->render($tif, 'tiff', $edit, $target, srgb: false, gain: $this->cameraGain($tif, $photo));
        } finally {
            @unlink($tif);
        }
    }

    /** Applies the settings to an existing sRGB JPEG, for galleries. */
    public function applyTo(string $jpeg, Edit $edit, string $target): void
    {
        $this->render($jpeg, 'jpeg', $edit, $target, srgb: true);
    }

    /** Linear gains for red, green and blue. */
    public static function gains(Edit $e): array
    {
        $exposure = 2 ** $e->exposure;

        return [
            $exposure * 2 ** ($e->temperature / 200),
            $exposure * 2 ** (-$e->tint / 300),
            $exposure * 2 ** (-$e->temperature / 200),
        ];
    }

    /** Raw data is darker than what the camera showed: match its brightness. */
    private function cameraGain(string $tif, Photo $photo): float
    {
        $mean = fn (array $args) => (float) Tools::run(['convert', ...$args, '-resize', '256x256',
            '-colorspace', 'Gray', '-format', '%[fx:mean]', 'info:'], 120);
        $raw = $mean(["tiff:$tif", '-set', 'colorspace', 'RGB']);
        $preview = $photo->previewPath('screen');
        $camera = $mean(['jpeg:'.(is_file($preview) ? $preview : $this->previews->fullJpeg($photo)), '-colorspace', 'RGB']);

        return $raw > 0.0001 ? max(0.5, min(8, $camera / $raw)) : 1;
    }

    private function render(string $source, string $format, Edit $edit, string $target, bool $srgb, float $gain = 1): void
    {
        $args = ['convert', '-limit', 'memory', '512MiB', '-limit', 'map', '1GiB', "$format:$source"];
        $gains = array_map(fn ($g) => $g * $gain, self::gains($edit));
        $neutral = max(array_map(fn ($g) => abs($g - 1), $gains)) < 0.0005;
        if (! $neutral || ! $srgb) {
            array_push($args, ...($srgb ? ['-colorspace', 'RGB'] : ['-set', 'colorspace', 'RGB']));
            foreach (['R', 'G', 'B'] as $i => $channel) {
                array_push($args, '-channel', $channel, '-evaluate', 'multiply', sprintf('%.6F', $gains[$i]));
            }
            array_push($args, '+channel', '-colorspace', 'sRGB');
        }

        [$w, $h] = array_map(intval(...), explode(' ', Tools::run(['convert', "$format:$source", '-format', '%w %h', 'info:'], 120)));
        if (abs($edit->angle) > 0.001) {
            $a = deg2rad(abs($edit->angle));
            $scale = cos($a) + max($w / $h, $h / $w) * sin($a);
            array_push($args, '-virtual-pixel', 'edge', '-distort', 'SRT', sprintf('%.6F,%.4F', $scale, $edit->angle), '+repage');
        }
        $crop = [
            max(1, (int) round($edit->crop_w * $w)), max(1, (int) round($edit->crop_h * $h)),
            (int) round($edit->crop_x * $w), (int) round($edit->crop_y * $h),
        ];
        if ($crop !== [$w, $h, 0, 0]) {
            array_push($args, '-crop', vsprintf('%dx%d+%d+%d', $crop), '+repage');
        }
        $tmp = $target.'.tmp';
        array_push($args, '-strip', '-set', 'colorspace', 'sRGB', '-depth', '8', '-quality', '92', "jpeg:$tmp");
        Tools::run($args, 180, 3000);
        rename($tmp, $target);
    }

    private function neutral(): array
    {
        return ['exposure' => 0, 'temperature' => 0, 'tint' => 0, 'crop_x' => 0, 'crop_y' => 0, 'crop_w' => 1, 'crop_h' => 1, 'angle' => 0];
    }
}
