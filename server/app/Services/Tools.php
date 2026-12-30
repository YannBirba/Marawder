<?php

namespace App\Services;

use Illuminate\Support\Facades\Process;
use RuntimeException;

/** Runs external decoders on untrusted files, with time and memory limits. */
class Tools
{
    public static function run(array $command, int $seconds = 60, int $memoryMb = 1500): string
    {
        $command[0] = config("marawder.tools.{$command[0]}");
        $result = Process::timeout($seconds)->run(['prlimit', '--as='.($memoryMb * 1024 * 1024), '--', ...$command]);
        if ($result->failed()) {
            throw new RuntimeException(basename($command[0]).' failed: '.mb_scrub(mb_strcut($result->errorOutput(), 0, 500)));
        }

        return $result->output();
    }
}
