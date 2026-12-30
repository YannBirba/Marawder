<?php

namespace App\Services;

/** Writes an uncompressed 16-bit Bayer DNG, for tests and measurements. */
class SampleDng
{
    public static function write(string $path, int $width, int $height): void
    {
        $matrix = [6722, -635, -963, -4287, 12460, 2028, -908, 2162, 5668];
        $extra = '';
        $entries = [];
        $count = 21;
        $base = 8 + 2 + $count * 12 + 4;
        $add = function (int $tag, int $type, int $n, string $value) use (&$entries, &$extra, $base) {
            if (strlen($value) > 4) {
                $offset = $base + strlen($extra);
                $extra .= strlen($value) % 2 ? $value."\0" : $value;
                $value = pack('V', $offset);
            }
            $entries[$tag] = pack('vvV', $tag, $type, $n).str_pad($value, 4, "\0");
        };
        $short = fn (int $v) => pack('v', $v);
        $long = fn (int $v) => pack('V', $v);
        $text = fn (string $s) => [2, strlen($s) + 1, $s."\0"];
        $add(254, 4, 1, $long(0));
        $add(256, 4, 1, $long($width));
        $add(257, 4, 1, $long($height));
        $add(258, 3, 1, $short(16));
        $add(259, 3, 1, $short(1));
        $add(262, 3, 1, $short(32803));
        $add(271, ...$text('Marawder'));
        $add(272, ...$text('Sample'));
        $add(274, 3, 1, $short(1));
        $add(277, 3, 1, $short(1));
        $add(278, 4, 1, $long($height));
        $add(279, 4, 1, $long($width * $height * 2));
        $add(306, ...$text('2026:01:02 03:04:05'));
        $add(33421, 3, 2, pack('v2', 2, 2));
        $add(33422, 1, 4, "\0\1\1\2");
        $add(50706, 1, 4, "\1\4\0\0");
        $add(50708, ...$text('Marawder Sample'));
        $add(50717, 3, 1, $short(16383));
        $add(50721, 10, 9, implode('', array_map(fn ($v) => pack('V', $v & 0xFFFFFFFF).pack('V', 10000), $matrix)));
        $add(50728, 5, 3, pack('V6', 1, 2, 1, 1, 2, 3));
        $add(273, 4, 1, $long(0));
        ksort($entries);
        $entries[273] = pack('vvVV', 273, 4, 1, $base + strlen($extra));

        $out = fopen($path, 'wb');
        fwrite($out, pack('a2vV', 'II', 42, 8).pack('v', $count).implode('', $entries).pack('V', 0).$extra);
        $rows = [];
        for ($y = 0; $y < 64; $y++) {
            $row = '';
            for ($x = 0; $x < $width; $x++) {
                $row .= pack('v', (int) (800 + 9000 * $x / $width + 60 * (($x * 7 + $y * 13) % 17)));
            }
            $rows[] = $row;
        }
        $block = implode('', $rows);
        for ($y = 0; $y < $height; $y += 64) {
            fwrite($out, $height - $y >= 64 ? $block : substr($block, 0, ($height - $y) * $width * 2));
        }
        fclose($out);
    }
}
