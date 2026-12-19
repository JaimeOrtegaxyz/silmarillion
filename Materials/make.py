"""Recreate six source reels. Development only, no third-party recordings.
Requires Python with NumPy and SciPy. The application reads Reels.pcm directly.
Run from the repository root with python3 Materials/make.py.
"""
from pathlib import Path

import numpy as np
from scipy import signal, ndimage
from scipy.io.wavfile import write

sr = 48000
count = 262144
fundamental = 146.832384
t = np.arange(count) / sr
tau = 2 * np.pi
rng = np.random.default_rng(240275)
U = rng.uniform
N = rng.standard_normal


def filter_audio(x, frequency, kind="lowpass", order=2):
    return signal.sosfilt(signal.butter(order, frequency, kind, fs=sr, output="sos"), x)


def band(x, lo, hi):
    return filter_audio(x, [lo, hi], "bandpass")


def noise(lo, hi):
    a = band(N(count), lo, hi)
    return a / a.std()


def moving(hz):
    u = np.linspace(0, t[-1], max(3, int(hz * t[-1])))
    return np.interp(t, u, U(-1, 1, len(u)))


def formant(f, freq, width):
    return np.exp(-((f - freq) / width) ** 2)


def field(partials, width, hollowness=0):
    # Harmonic clusters. Occupied bins have a Gaussian density; independent
    # phases and small satellites keep the sidebands in motion for seconds.
    size = count // 2 + 1
    x = np.zeros(size, dtype=complex)
    f = np.fft.rfftfreq(count, 1 / sr)
    for k, amplitude in enumerate(partials):
        base = fundamental * (k + 1)
        w = width * (1.7 + base * .007)
        for ratio, mult, spread in [(1., 1., 1.), (1.006, .32, .37), (.989, .21, 1.6)]:
            x += (amplitude * mult * (N(size) + 1j * N(size))
                  * formant(f, base * ratio, w * spread) / np.sqrt(w))
    y = np.fft.irfft(x)
    y = y / y.std()
    return y * (1 - hollowness) + hollowness * noise(500, 1200)


def strings():
    # Twenty-four bowed lines. Two moving groups have different bow changes
    # and share soundboard resonances, each player has their own vibrato.
    bodies = np.zeros(count)
    for j in range(24):
        pitch = fundamental * (1 if j < 15 else 2)
        bow = .66 + .3 * moving(U(.7, 1.7))
        vib = np.sin(tau * U(3.9, 5.1) * t + U(0, tau) + .77 * moving(2.5))
        hz = pitch * (U(.993, 1.007) + .0028 * vib + .0022 * moving(3) + .00055 * moving(42))
        phase = tau * np.cumsum(hz) / sr + U(0, tau)
        body = 0
        for k in range(1, 24):
            f = k * pitch
            shape = (.59 + .53 * formant(f, 413, 125) + .27 * formant(f, 1090, 98)
                     + .78 * formant(f, 2580, 385))
            body += shape * np.sin(phase * k + U(-.4, .4)) / k ** (.76 + j / 210)
        bodies += body * bow
    bodies /= bodies.std()
    breath = .048 * noise(1740, 6700) * (.78 + moving(2.4))
    haze = field([1, .63, .4, .29, .31, .19, .18, .11, .05, .04], .76)
    light = .5 + .49 * np.sin(t * 1.07 + 3.91)
    return ((.46 + .51 * light) * bodies + .73 * haze + breath
            + .12 * noise(233, 324) + .18 * band(bodies, 1400, 3400) * (light + .53))


def vapour():
    bands = []
    for f1, f2, f3 in [(318, 765, 2281), (689, 1220, 2041), (398, 1970, 2510)]:
        amplitudes = []
        for k in range(1, 33):
            f = fundamental * k
            amplitudes.append((.19 + formant(f, f1, 133) + .77 * formant(f, f2, 211)
                              + .33 * formant(f, f3, 230)) / k ** .71)
        bands.append(field(amplitudes, 1.1))
    blend = sum(y * np.exp(-((t - (j * 2.3)) / 1.37) ** 2) for j, y in enumerate(bands))
    return blend + .38 * field([.83, .03, .9, 0, .14, .07, .035], .57) + .024 * noise(2190, 8810)


def cast(x, at, sound):
    if at < 0:
        sound = sound[-at:]
        at = 0
    n = min(len(sound), len(x) - at)
    if n > 0:
        x[at:at+n] += sound[:n]


def metal():
    # A loose stack of plates, bowed, brushed and hit in different places.
    x = np.zeros(count)
    for j in range(92):
        duration = U(.39, 2.58)
        length = int(duration * sr)
        u = t[:length]
        f = U(159, 551)
        sound = 0
        for k, ratio in enumerate([1, 1.47, 2.73, 2.799, 4.09, 5.21, 6.73, 8.47, 10.49, 13.77]):
            freq = f * ratio * U(.93, 1.075)
            decay = np.exp(-u * (4.9 + k * .92) / duration)
            sound += (np.sin(tau * freq * (u + np.sin(u * 28) * U(.00001, .00017)))
                      * decay * U(.19, .94) / (1 + .13 * k))
        if j % 3 == 0:
            sound = sound[::-1]
        place = U(-.29, t[-1])
        cast(x, int(place * sr), sound * U(.13, 1) ** 2.3)
    scuff = noise(480, 3190) * (moving(17) + 1) ** 3
    return x + .048 * scuff + .13 * np.diff(x, prepend=x[-1])


def cinders():
    x = .073 * noise(550, 1400) + .055 * noise(3600, 11050)
    x *= (.63 + moving(2.3))
    for j in range(1920):
        at = int(U(0, count))
        length = int(sr * U(.002, .042))
        u = t[:length]
        rasp = band(N(length), U(80, 1790), U(2900, 13800))
        splash = np.sin(tau * U(950, 6820) * u * (1 + U(-9.2, 27.8) * u))
        y = (.77 * rasp + .34 * splash) * np.exp(-6 * u / u[-1])
        cast(x, at, y * U(.04, 1) ** 3.8 * 1.6)
    return x + .08 * noise(140, 415) * np.maximum(0, moving(3))


def machine():
    x = .61 * noise(71, 145) + .35 * noise(180, 720) + .15 * noise(669, 2100)
    motor = np.zeros(count)
    for k in [1, 2, 3, 5, 6, 8, 9, 11, 12, 18, 22]:
        pitch = fundamental * k * (1 + .013 * moving(.88) + .0018 * moving(65))
        motor += (np.sin(tau / sr * np.cumsum(pitch) + U(0, tau))
                  * (1.4 + moving(2)) / np.sqrt(k))
    teeth = (np.sin(tau * t * 14 + moving(5) * 1.7) * .49 + .51) ** 4
    output = np.tanh(.65 * (x + motor) * (.84 + .72 * teeth))
    return output + .87 * band(output, 710, 1470) * (1.25 + moving(2))


def detritus():
    # Irregular layers of different length impulses. No bar, tempo or common
    # downbeat. A small scan can go from a dry contact to a torn, long tail.
    x = .053 * noise(280, 6200) * (moving(11) + 1)
    for i in range(175):
        at = int(U(-1024, count))
        length = int(sr * U(.025, .46))
        u = t[:length]
        body = np.sin(tau * U(83, 407) * (u - .008 * np.exp(-u * 174)))
        grit = band(N(length), U(130, 2898), U(3900, 9634))
        body = U(.16, .84) * body + .55 * grit
        env = np.exp(-6.9 * u / u[-1]) * U(.26, 1) ** 2
        piece = np.tanh(body * U(1, 2.74)) * env
        if i % 6 == 1:
            piece = piece[::-1]
        cast(x, at, piece)
    return x


def render():
    channels = []
    for generator in [strings, vapour, metal, cinders, machine, detritus]:
        x = filter_audio(generator(), 54, 'highpass')
        x = filter_audio(x, 14000, order=5)
        rms = np.sqrt(np.maximum(0, ndimage.uniform_filter1d(x*x, 15488)))
        y = np.tanh(.29 * x / (.25 * np.std(x) + .76 * rms))
        # A wrapped, equal-power seam avoids a step between the end and start.
        end = 668
        y = np.r_[y[end:], y[:end]]
        y[-end:] *= np.linspace(1, 0, end)
        y[:end] *= np.linspace(0, 1, end)
        print(f"{generator.__name__:14s} {np.std(y):.4f} RMS")
        channels.append(y)
    raw = np.hstack(channels)
    path = Path(__file__).parent
    (raw * 32766).round().astype('<i2').tofile(path / "Reels.pcm")
    if Path("build").exists():
        write("build/Reels.wav", sr, raw.astype(np.float32))


if __name__ == "__main__":
    render()
