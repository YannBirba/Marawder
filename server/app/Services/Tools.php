<?php

namespace App\Services;

use Illuminate\Support\Facades\Process;
use RuntimeException;

/** Runs external decoders on untrusted files, with time and memory limits. */
class Tools
{
    /** @param  bool  $partial  keep what was printed before or despite an error */
    public static function run(array $command, int $seconds = 60, int $memoryMb = 1500, bool $partial = false): string
    {
        $command[0] = config("marawder.tools.{$command[0]}");
        $result = Process::timeout($seconds)
            // libvips: only its well-tested file readers, and one thread per job.
            ->env(['VIPS_BLOCK_UNTRUSTED' => '1', 'VIPS_CONCURRENCY' => '1'])
            ->run(['prlimit', '--as='.($memoryMb * 1024 * 1024), '--', ...$command]);
        if ($result->failed() && ! ($partial && $result->output() !== '')) {
            throw new RuntimeException(basename($command[0]).' failed: '.mb_scrub(mb_strcut($result->errorOutput(), 0, 500)));
        }

        return $result->output();
    }
}
