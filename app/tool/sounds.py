"""Makes the sounds in assets/sounds: paper, wax, a pen, dust. Nothing recorded.

    pip install numpy scipy
    python tool/sounds.py      (needs ffmpeg)
"""
import os
import subprocess

import numpy as np
from scipy.signal import butter, sosfilt

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'sounds')
rng = np.random.default_rng(7)


def time(s):
    return np.arange(int(s * RATE)) / RATE


def band(x, low, high):
    return sosfilt(butter(2, [low, high], 'band', fs=RATE, output='sos'), x)


def hump(t, at, up, down):
    """Rises around a moment, then dies away."""
    d = t - at
    return np.where(d < 0, np.exp(-(d / up) ** 2), np.exp(-np.abs(d) / down))


def rustle(length, at, up, down, rough=90, bright=1.0):
    """Paper: a breath of noise made of many small cracks."""
    t = time(length)
    breath = band(rng.standard_normal(len(t)), 900 * bright, 7000 * bright) * .35
    cracks = np.zeros(len(t))
    env = hump(t, at, up, down)
    for i in np.flatnonzero(rng.random(len(t)) < rough * env / RATE * 6):
        n = min(len(t) - i, int(RATE * rng.uniform(.0015, .007)))
        tone = rng.uniform(1300, 5200) * bright
        cracks[i:i + n] += (rng.uniform(.2, 1) ** 2 * np.exp(-np.arange(n) / (n / 4))
                            * np.sin(2 * np.pi * tone * np.arange(n) / RATE + rng.uniform(0, 6)))
    flutter = 1 + .5 * band(rng.standard_normal(len(t)), 9, 34) * 6
    return (breath * np.clip(flutter, .1, 2.4) + cracks * .75) * env


def thud(length, tone, drop, down):
    t = time(length)
    phase = 2 * np.pi * np.cumsum(tone * (1 + drop * np.exp(-t / .018))) / RATE
    return np.sin(phase) * np.exp(-t / down) * np.clip(t / .002, 0, 1)


def add(*parts):
    """Sounds, each with the moment it starts."""
    n = max(int(at * RATE) + len(x) for at, x in parts)
    out = np.zeros(n)
    for at, x in parts:
        i = int(at * RATE)
        out[i:i + len(x)] += x
    return out


def glass(tone, down, length=.9):
    t = time(length)
    return sum(a * np.sin(2 * np.pi * tone * k * t) * np.exp(-t / (down / k ** .8))
               for k, a in ((1, 1), (2.76, .28), (5.4, .09))) * np.clip(t / .003, 0, 1)


def pen(length):
    t = time(length)
    grain = band(rng.standard_normal(len(t)), 2200, 8200)
    skip = np.clip(1 + 5 * band(rng.standard_normal(len(t)), 40, 160), .1, 2.2)
    return grain * skip * np.sin(np.pi * np.clip(t / length, 0, 1)) ** .6


SOUNDS = {
    # A finger on thick paper.
    'tick': lambda: add((0, .5 * thud(.07, 210, .9, .012)), (0, .3 * rustle(.07, .004, .002, .012, 160))),
    # A sheet slides over another.
    'slide': lambda: rustle(.42, .10, .06, .10, 60),
    'open': lambda: add((0, rustle(.62, .13, .07, .15, 110)), (.30, .32 * thud(.16, 120, .5, .04))),
    'stamp': lambda: add((0, thud(.24, 88, 1.3, .055)), (0, .20 * rustle(.12, .006, .003, .03, 200, .6)),
                         (.05, .16 * rustle(.26, .05, .03, .06, 260, .35))),
    'strike': lambda: add((0, .75 * pen(.13)), (.15, pen(.15))),
    'star': lambda: add((0, .5 * glass(1318, .20)), (0, .15 * rustle(.05, .003, .002, .01, 100))),
    'undo': lambda: rustle(.40, .10, .06, .10, 60)[::-1],
    'unfold': lambda: add((0, .45 * thud(.2, 95, 1.2, .05)), (.10, rustle(.7, .2, .10, .13, 120)),
                          (.62, rustle(.6, .14, .07, .12, 130)), (1.0, .4 * thud(.2, 105, .5, .05))),
    'arrive': lambda: add((0, .8 * thud(.24, 88, 1.3, .055)), (.10, .34 * glass(659, .42, 1.6)),
                          (.21, .30 * glass(988, .42, 1.6)), (.34, .26 * glass(1318, .55, 1.6))),
    # Something light flies by.
    'flutter': lambda: sum(np.roll(rustle(.6, .06, .03, .03, 40, .7), int(i * .082 * RATE)) * (1 - i * .17)
                           for i in range(5)),
}

# None of them should stand out: the loudest is still quiet.
LOUD = {'tick': .16, 'slide': .22, 'undo': .20, 'star': .20, 'open': .30, 'strike': .24, 'flutter': .14}

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    for name, make in SOUNDS.items():
        x = make()
        n = min(len(x), int(.02 * RATE))
        x[-n:] *= np.linspace(1, 0, n)
        x = x / np.abs(x).max() * LOUD.get(name, .42)
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-f', 'f32le', '-ar', str(RATE), '-ac', '1', '-i', '-',
                        '-c:a', 'libvorbis', '-q:a', '4', os.path.join(OUT, name + '.ogg')],
                       input=x.astype('<f4').tobytes(), check=True)
        print(name, round(len(x) / RATE, 2), 's')
