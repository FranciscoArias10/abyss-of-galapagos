# Synthesises every sound of the game into assets/audio/*.wav (pure Python,
# no external packages, deterministic). Music loops are rendered with their
# reverb tail wrapped to the start so they loop seamlessly.
#   python tools/gen_audio.py            -> all
#   python tools/gen_audio.py bite menu  -> only names containing these words
import math, os, random, struct, sys, wave

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "audio")
TAU = 2 * math.pi


def note(n):  # MIDI note -> Hz
    return 440.0 * 2 ** ((n - 69) / 12.0)


def zeros(sec):
    return [0.0] * int(sec * SR)


def lowpass(x, cutoff):
    """One-pole lowpass; cutoff may be a number or a per-sample list."""
    y = [0.0] * len(x)
    s = 0.0
    if isinstance(cutoff, (int, float)):
        a = 1 - math.exp(-TAU * cutoff / SR)
        for i, v in enumerate(x):
            s += a * (v - s)
            y[i] = s
    else:
        for i, v in enumerate(x):
            a = 1 - math.exp(-TAU * cutoff[i] / SR)
            s += a * (v - s)
            y[i] = s
    return y


def highpass(x, cutoff):
    lp = lowpass(x, cutoff)
    return [a - b for a, b in zip(x, lp)]


def bandpass(x, lo, hi):
    return lowpass(highpass(x, lo), hi)


def svf_band(x, freq, q=4.0):
    """State-variable band-pass with a per-sample (or fixed) centre frequency."""
    y = [0.0] * len(x)
    low = band = 0.0
    fixed = isinstance(freq, (int, float))
    damp = 1.0 / q
    for i, v in enumerate(x):
        f = 2 * math.sin(math.pi * min((freq if fixed else freq[i]), SR * 0.2) / SR)
        high = v - low - damp * band
        band += f * high
        low += f * band
        y[i] = band
    return y


def noise(n, seed):
    r = random.Random(seed)
    return [r.uniform(-1, 1) for _ in range(n)]


def env_adsr(n, a, d, s, r_):
    e = [0.0] * n
    A, D, R = int(a * SR), int(d * SR), int(r_ * SR)
    for i in range(n):
        if i < A:
            v = i / max(A, 1)
        elif i < A + D:
            v = 1 - (1 - s) * (i - A) / max(D, 1)
        else:
            v = s
        if i > n - R:
            v *= max(0.0, (n - i) / max(R, 1))
        e[i] = v
    return e


def mix_into(dst, src, at=0, gain=1.0):
    for i, v in enumerate(src):
        j = at + i
        if j >= len(dst):
            break
        dst[j] += v * gain


def reverb(x, wet=0.35, size=1.0, damp=0.3, seed=0):
    """Small Schroeder reverb (4 combs + 2 allpasses)."""
    combs = [int(SR * t * size) for t in (0.0297, 0.0371, 0.0411, 0.0437)]
    fb = 0.84
    out = [0.0] * len(x)
    for d in combs:
        buf = [0.0] * d
        idx = 0
        f = 0.0
        for i, v in enumerate(x):
            o = buf[idx]
            f = o * (1 - damp) + f * damp
            buf[idx] = v + f * fb
            idx = (idx + 1) % d
            out[i] += o * 0.25
    for d, g in ((int(SR * 0.005), 0.7), (int(SR * 0.0017), 0.7)):
        buf = [0.0] * d
        idx = 0
        for i, v in enumerate(out):
            b = buf[idx]
            y = -g * v + b
            buf[idx] = v + g * y
            idx = (idx + 1) % d
            out[i] = y
    return [a * (1 - wet) + b * wet for a, b in zip(x, out)]


def delay_echo(x, t, fb, mix):
    d = int(t * SR)
    y = list(x)
    for i in range(d, len(y)):
        y[i] += y[i - d] * fb
    return [a * (1 - mix) + b * mix for a, b in zip(x, y)]


def loopify(x, length_sec):
    """Fold everything past the loop length back onto the start."""
    n = int(length_sec * SR)
    y = x[:n] + [0.0] * max(0, n - len(x))
    for i in range(n, len(x)):
        y[i % n] += x[i]
    return y


def normalize(x, peak=0.89):
    m = max(1e-9, max(abs(v) for v in x))
    g = peak / m
    return [math.tanh(v * g * 1.15) / math.tanh(1.15) for v in x]


def save(name, ch_l, ch_r=None):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(2 if ch_r else 1)
        w.setsampwidth(2)
        w.setframerate(SR)
        if ch_r:
            data = b"".join(struct.pack("<hh", int(max(-1, min(1, a)) * 32767), int(max(-1, min(1, b)) * 32767)) for a, b in zip(ch_l, ch_r))
        else:
            data = b"".join(struct.pack("<h", int(max(-1, min(1, a)) * 32767)) for a in ch_l)
        w.writeframes(data)
    print("wrote", name, "%.1fs" % (len(ch_l) / SR))


# ------------------------------------------------------------------ voices

def pad_voice(freq, dur, seed, bright=1.0):
    """Warm detuned pad note: 3 detuned voices of soft saw (few harmonics)."""
    n = int(dur * SR)
    r = random.Random(seed)
    out = [0.0] * n
    for det in (-0.006, 0.0, 0.0065):
        f = freq * (1 + det)
        ph = r.random()
        harm = [(1, 1.0), (2, 0.45 * bright), (3, 0.22 * bright), (4, 0.1 * bright)]
        inc = f / SR
        for i in range(n):
            ph += inc
            p = ph * TAU
            out[i] += sum(a * math.sin(p * h) for h, a in harm) / 3.0
    e = env_adsr(n, dur * 0.35, dur * 0.2, 0.8, dur * 0.4)
    return [a * b for a, b in zip(out, e)]


def bell(freq, dur, seed=0):
    n = int(dur * SR)
    out = [0.0] * n
    parts = [(1.0, 1.0, 2.2), (2.76, 0.35, 4.0), (5.4, 0.15, 7.0), (2.0, 0.2, 3.0)]
    for ratio, amp, dk in parts:
        f = freq * ratio
        for i in range(n):
            t = i / SR
            out[i] += amp * math.sin(TAU * f * t) * math.exp(-dk * t)
    att = int(0.004 * SR)
    for i in range(min(att, n)):
        out[i] *= i / att
    return out


def glide_tone(f0, f1, dur, vib=4.0, seed=0):
    """Whale-like song: sine glide with vibrato and a soft second harmonic."""
    n = int(dur * SR)
    out = [0.0] * n
    ph = 0.0
    for i in range(n):
        u = i / n
        f = f0 * (f1 / f0) ** (0.5 - 0.5 * math.cos(math.pi * u))
        f *= 1 + 0.012 * math.sin(TAU * vib * i / SR)
        ph += f / SR
        a = math.sin(math.pi * u) ** 1.5
        out[i] = a * (math.sin(TAU * ph) + 0.25 * math.sin(2 * TAU * ph))
    return out


# ------------------------------------------------------------------ music

def music_menu():
    L = 48.0
    l = zeros(L + 8)
    r = zeros(L + 8)
    # Dm(add9) - Bbmaj7 - Fmaj7/A - C(sus2), 6 s each, twice
    chords = [[50, 57, 62, 65, 69], [46, 53, 57, 62, 65], [45, 53, 57, 60, 64], [48, 55, 60, 62, 67]]
    for k in range(8):
        ch = chords[k % 4]
        for j, nn in enumerate(ch):
            v = pad_voice(note(nn), 7.5, k * 10 + j, bright=0.7)
            pan = (j / (len(ch) - 1)) * 0.8 + 0.1
            mix_into(l, v, int(k * 6 * SR), 0.11 * (1 - pan) * 2)
            mix_into(r, v, int(k * 6 * SR), 0.11 * pan * 2)
        bass = pad_voice(note(ch[0] - 12), 7.0, 99 + k, bright=0.3)
        mix_into(l, bass, int(k * 6 * SR), 0.16)
        mix_into(r, bass, int(k * 6 * SR), 0.16)
    # sparse bell melody (D dorian)
    mel = [(1.5, 74), (3.0, 72), (4.5, 69), (7.5, 77), (9.0, 76), (10.5, 72), (13.5, 74), (15.0, 69), (16.5, 67),
           (19.5, 72), (21.0, 74), (25.5, 81), (27.0, 79), (28.5, 76), (31.5, 77), (33.0, 74), (37.5, 72), (39.0, 74),
           (40.5, 76), (43.5, 69), (45.0, 74)]
    for i, (t, nn) in enumerate(mel):
        b = bell(note(nn), 3.5, i)
        pan = 0.3 + 0.4 * ((i * 7) % 5) / 4
        mix_into(l, b, int(t * SR), 0.09 * (1 - pan) * 2)
        mix_into(r, b, int(t * SR), 0.09 * pan * 2)
    l = lowpass(l, 3200)
    r = lowpass(r, 3200)
    l = reverb(delay_echo(l, 0.43, 0.35, 0.3), 0.45, 1.3, 0.35)
    r = reverb(delay_echo(r, 0.57, 0.35, 0.3), 0.45, 1.37, 0.35)
    save("music_menu", normalize(loopify(l, L), 0.8), normalize(loopify(r, L), 0.8))


def music_ambient():
    L = 64.0
    n = int((L + 8) * SR)
    l = [0.0] * n
    r = [0.0] * n
    # ocean rumble: filtered noise with slow swell
    rum = lowpass(noise(n, 1), 90)
    rum = lowpass(rum, 140)
    for i in range(n):
        s = 0.55 + 0.45 * math.sin(TAU * i / SR / 16.0)
        l[i] += rum[i] * 2.2 * s
        r[i] += rum[i] * 2.2 * (1.45 - s)
    # deep drone A1 + E2 with slow beating
    for nn, g in ((33, 0.16), (40, 0.09), (45, 0.05)):
        f = note(nn)
        for i in range(n):
            t = i / SR
            v = math.sin(TAU * f * t + 0.6 * math.sin(TAU * 0.07 * t)) * g * (0.75 + 0.25 * math.sin(TAU * t / 21.0 + nn))
            l[i] += v
            r[i] += v * 0.95
    # pad swells (Am - F - Dm - Em), very slow
    chords = [[57, 60, 64], [53, 57, 60], [50, 57, 62], [52, 55, 59]]
    for k in range(4):
        for j, nn in enumerate(chords[k]):
            v = pad_voice(note(nn), 18.0, 300 + k * 5 + j, bright=0.4)
            mix_into(l, v, int(k * 16 * SR), 0.05 if j % 2 else 0.035)
            mix_into(r, v, int(k * 16 * SR), 0.035 if j % 2 else 0.05)
    # whale songs and distant sonar pings
    for t, f0, f1, d, pan in ((6, 180, 320, 4.5, 0.2), (21, 260, 140, 5.0, 0.8), (38, 150, 230, 3.5, 0.4), (52, 300, 210, 4.0, 0.7)):
        w = glide_tone(f0, f1, d, seed=int(t))
        mix_into(l, w, int(t * SR), 0.06 * (1 - pan) * 2)
        mix_into(r, w, int(t * SR), 0.06 * pan * 2)
    for t in (12.0, 30.0, 47.0, 60.0):
        p = bell(note(84), 2.5, int(t))
        mix_into(l, p, int(t * SR), 0.03)
        mix_into(r, p, int(t * SR + 0.15 * SR), 0.03)
    l = lowpass(l, 2400)
    r = lowpass(r, 2400)
    l = reverb(l, 0.5, 1.5, 0.45)
    r = reverb(r, 0.5, 1.56, 0.45)
    save("music_ambient", normalize(loopify(l, L), 0.75), normalize(loopify(r, L), 0.75))


def music_danger():
    bpm = 104.0
    beat = 60.0 / bpm
    L = beat * 32  # 8 bars
    n = int((L + 4) * SR)
    l = [0.0] * n
    r = [0.0] * n
    # pulsing low ostinato (E1 / F1)
    pattern = [28, 28, 28, 29, 28, 28, 31, 29]
    for k in range(32):
        nn = pattern[k % 8]
        d = int(beat * 0.9 * SR)
        f = note(nn)
        v = [0.0] * d
        ph = 0.0
        for i in range(d):
            ph += f / SR
            sw = sum(math.sin(TAU * ph * h) / h for h in range(1, 7))
            v[i] = sw * math.exp(-3.0 * i / SR) * min(1.0, i / 200.0)
        v = lowpass(v, 420)
        mix_into(l, v, int(k * beat * SR), 0.5)
        mix_into(r, v, int(k * beat * SR), 0.5)
    # heartbeat thumps (lub-dub) every 2 beats
    for k in range(16):
        for off, g in ((0.0, 1.0), (0.22, 0.7)):
            d = int(0.25 * SR)
            v = [math.sin(TAU * (55 - 25 * i / d) * i / SR) * math.exp(-14 * i / SR) for i in range(d)]
            mix_into(l, v, int((k * 2 * beat + off) * SR), 0.55 * g)
            mix_into(r, v, int((k * 2 * beat + off) * SR), 0.55 * g)
    # dissonant string cluster with tremolo, swelling over 4 bars
    cl = [64, 65, 71, 72]
    for j, nn in enumerate(cl):
        f = note(nn)
        for i in range(n):
            t = i / SR
            sw = (0.5 - 0.5 * math.cos(TAU * t / (beat * 16))) ** 2
            trem = 0.6 + 0.4 * math.sin(TAU * 7.0 * t + j)
            v = math.sin(TAU * f * t + 0.3 * math.sin(TAU * 5.3 * t)) * sw * trem * 0.035
            if j % 2:
                l[i] += v
            else:
                r[i] += v
    # metallic hits every 4 bars
    for k in (0, 16):
        h = bell(note(40), 3.0, k)
        h = [v * 0.7 for v in h]
        mix_into(l, h, int(k * beat * SR), 0.2)
        mix_into(r, h, int(k * beat * SR + 200), 0.2)
    l = reverb(lowpass(l, 3000), 0.3, 1.1, 0.4)
    r = reverb(lowpass(r, 3000), 0.3, 1.15, 0.4)
    save("music_danger", normalize(loopify(l, L), 0.85), normalize(loopify(r, L), 0.85))


# ------------------------------------------------------------------ sfx

def sfx_swim(v):
    dur = 0.9
    n = int(dur * SR)
    x = noise(n, 40 + v)
    cen = [900 - 600 * (i / n) + 150 * v for i in range(n)]
    y = svf_band(x, cen, 1.6)
    e = [math.sin(math.pi * min(1.0, (i / n) / 0.85)) ** 1.6 for i in range(n)]
    y = [a * b for a, b in zip(y, e)]
    # a little gurgle
    r = random.Random(v)
    for k in range(4):
        t = r.uniform(0.2, 0.6)
        mix_into(y, bubble(r.uniform(350, 700), 0.06, k + v * 10), int(t * SR), 0.25)
    y = lowpass(y, 2500)
    save("swim_%d" % v, normalize(reverb(y, 0.2, 0.8), 0.7))


def bubble(f, dur, seed):
    n = int(dur * SR)
    out = [0.0] * n
    ph = 0.0
    for i in range(n):
        t = i / SR
        ff = f * (1 + 2.5 * t / dur)
        ph += ff / SR
        out[i] = math.sin(TAU * ph) * math.exp(-t / dur * 4.0) * min(1.0, i / 30.0)
    return out


def sfx_bubbles(v):
    dur = 1.7
    n = int(dur * SR)
    y = [0.0] * n
    r = random.Random(70 + v)
    # regulator exhaust: dense burst of bubbles, then tailing off
    for k in range(70):
        t = (r.random() ** 1.6) * 1.3
        f = r.uniform(250, 1100) * (0.8 if r.random() < 0.3 else 1.0)
        mix_into(y, bubble(f, r.uniform(0.03, 0.09), k), int(t * SR), r.uniform(0.15, 0.4))
    rum = lowpass(noise(n, 90 + v), 300)
    for i in range(n):
        y[i] += rum[i] * 1.2 * max(0.0, 1 - i / (1.2 * SR))
    y = lowpass(y, 3000)
    save("bubbles_%d" % v, normalize(reverb(y, 0.25, 0.9), 0.65))


def sfx_inhale():
    dur = 1.1
    n = int(dur * SR)
    x = noise(n, 5)
    y = svf_band(x, [1800 + 600 * (i / n) for i in range(n)], 2.5)
    e = [math.sin(math.pi * i / n) ** 1.2 for i in range(n)]
    save("inhale", normalize(lowpass([a * b for a, b in zip(y, e)], 4000), 0.4))


def sfx_bite():
    dur = 0.9
    n = int(dur * SR)
    y = [0.0] * n
    # jaw snap: sharp click
    mix_into(y, highpass([v * math.exp(-i / 60.0) for i, v in enumerate(noise(600, 11))], 1500), 0, 1.0)
    # bone crunch: gated noise grains
    r = random.Random(3)
    for k in range(14):
        t = 0.02 + r.random() * 0.3
        g = int(r.uniform(0.006, 0.02) * SR)
        grain = bandpass(noise(g, 20 + k), 600, 3500)
        grain = [v * math.sin(math.pi * i / g) for i, v in enumerate(grain)]
        mix_into(y, grain, int(t * SR), r.uniform(0.4, 0.9))
    # heavy thump with pitch drop
    th = int(0.6 * SR)
    ph = 0.0
    thump = [0.0] * th
    for i in range(th):
        t = i / SR
        ph += (90 * math.exp(-t * 6) + 38) / SR
        thump[i] = math.sin(TAU * ph) * math.exp(-t * 5.0)
    mix_into(y, thump, 0, 1.3)
    y = lowpass(y, 5000)
    save("bite", normalize(reverb(y, 0.25, 1.0), 0.95))


def growl(dur, f0, f1, seed, scream=0.0):
    n = int(dur * SR)
    r = random.Random(seed)
    out = [0.0] * n
    ph = 0.0
    for i in range(n):
        t = i / SR
        u = i / n
        f = f0 + (f1 - f0) * u + 6 * math.sin(TAU * 7.3 * t) + 4 * math.sin(TAU * 13.1 * t + 1)
        ph += f / SR
        saw = sum(math.sin(TAU * ph * h) / h for h in range(1, 12))
        rough = 1 + 0.5 * math.sin(TAU * (f * 0.5) * t)  # subharmonic roughness
        a = math.sin(math.pi * u) ** 0.7 * (0.75 + 0.25 * math.sin(TAU * 11 * t))
        out[i] = saw * rough * a
    nz = lowpass(noise(n, seed + 1), 500)
    out = [a + b * 1.5 * math.sin(math.pi * i / n) for i, (a, b) in enumerate(zip(out, nz))]
    # throat formant (and an optional screech formant sweeping up)
    form = svf_band(out, [380 + 120 * math.sin(TAU * 1.3 * i / SR) for i in range(n)], 3.0)
    y = [a * 0.5 + b * 0.9 for a, b in zip(lowpass(out, 700), form)]
    if scream > 0:
        sc = svf_band(out, [700 + 1600 * (i / n) ** 0.7 for i in range(n)], 6.0)
        y = [a + b * scream for a, b in zip(y, sc)]
    return y


def sfx_growl():
    y = growl(2.6, 48, 40, 21)
    save("wraith_growl", normalize(reverb(lowpass(y, 1600), 0.4, 1.4, 0.4), 0.9))
    y = growl(1.9, 55, 95, 31, scream=0.8)
    save("wraith_roar", normalize(reverb(lowpass(y, 2600), 0.35, 1.3, 0.4), 0.95))


def sfx_hurt():
    dur = 0.6
    n = int(dur * SR)
    ph = 0.0
    y = [0.0] * n
    for i in range(n):
        t = i / SR
        ph += (120 * math.exp(-t * 8) + 50) / SR
        y[i] = math.sin(TAU * ph) * math.exp(-t * 7)
    mix_into(y, lowpass([v * math.exp(-i / (0.08 * SR)) for i, v in enumerate(noise(n, 8))], 900), 0, 0.8)
    save("hurt", normalize(reverb(y, 0.2), 0.85))


def sfx_harvest():
    y = zeros(1.0)
    mix_into(y, bell(note(84), 0.9, 1), 0, 0.5)
    mix_into(y, bell(note(91), 0.8, 2), int(0.09 * SR), 0.45)
    clink = [v * math.exp(-i / 300.0) for i, v in enumerate(highpass(noise(2000, 4), 2500))]
    mix_into(y, clink, 0, 0.4)
    save("harvest", normalize(reverb(y, 0.3), 0.7))


def sfx_ui():
    n = int(0.05 * SR)
    y = [math.sin(TAU * 1800 * i / SR) * math.exp(-i / (0.008 * SR)) for i in range(n)]
    save("ui_hover", normalize(y, 0.35))
    n = int(0.18 * SR)
    y = [0.0] * n
    for f, g in ((660, 0.6), (990, 0.4)):
        for i in range(n):
            y[i] += math.sin(TAU * f * i / SR) * math.exp(-i / (0.04 * SR)) * g
    mix_into(y, [v * math.exp(-i / 40.0) for i, v in enumerate(noise(400, 6))], 0, 0.3)
    save("ui_click", normalize(reverb(y, 0.15), 0.5))


def rubber(dur, f0, f1, seed, rate):
    """Silicone dragging on skin: narrow-band noise that sticks and slips."""
    n = int(dur * SR)
    y = svf_band(noise(n, seed), [f0 + (f1 - f0) * i / n for i in range(n)], 5.0)
    return [v * math.sin(math.pi * i / n) * (0.55 + 0.45 * math.sin(TAU * rate * i / SR)) for i, v in enumerate(y)]


def pop(dur, f0, f1, decay):
    n = int(dur * SR)
    y, ph = [0.0] * n, 0.0
    for i in range(n):
        ph += (f1 + (f0 - f1) * math.exp(-i / (0.014 * SR))) / SR
        y[i] = math.sin(TAU * ph) * math.exp(-i / (decay * SR)) * min(1.0, i / (0.0015 * SR))
    return y


def sfx_mask():
    # off: the seal lets go with a pop, the silicone drags, the strap slaps, a few drops
    y = zeros(0.95)
    mix_into(y, normalize(rubber(0.09, 700, 1250, 31, 70), 1.0), 0, 0.30)
    mix_into(y, pop(0.16, 430, 125, 0.034), int(0.06 * SR), 0.85)
    mix_into(y, normalize(rubber(0.24, 950, 560, 32, 48), 1.0), int(0.09 * SR), 0.28)
    slap = [v * math.exp(-i / 160.0) for i, v in enumerate(bandpass(noise(1400, 33), 500, 3200))]
    mix_into(y, normalize(slap, 1.0), int(0.30 * SR), 0.30)
    for k, t in enumerate((0.40, 0.53, 0.60)):
        mix_into(y, bubble(980 + 260 * k, 0.045, 34 + k), int(t * SR), 0.10)
    save("mask_off", normalize(reverb(lowpass(y, 5000), 0.14, 0.7), 0.6))
    # on: a soft thud against the face, the silicone settling, the strap snapping tight
    y = zeros(0.75)
    mix_into(y, pop(0.18, 210, 92, 0.045), 0, 0.8)
    mix_into(y, normalize(lowpass([v * math.exp(-i / 260.0) for i, v in enumerate(noise(1600, 41))], 1500), 1.0), 0, 0.22)
    mix_into(y, normalize(rubber(0.20, 620, 420, 42, 42), 1.0), int(0.05 * SR), 0.28)
    snap = [v * math.exp(-i / 110.0) for i, v in enumerate(bandpass(noise(1000, 43), 700, 3600))]
    mix_into(y, normalize(snap, 1.0), int(0.24 * SR), 0.26)
    save("mask_on", normalize(reverb(lowpass(y, 5000), 0.12, 0.7), 0.6))


def sfx_splash():
    dur = 1.4
    n = int(dur * SR)
    x = noise(n, 12)
    y = highpass(x, 500)
    e = [min(1.0, i / 300.0) * math.exp(-i / (0.35 * SR)) for i in range(n)]
    y = [a * b for a, b in zip(y, e)]
    r = random.Random(12)
    for k in range(30):
        mix_into(y, bubble(r.uniform(400, 1400), 0.05, k), int(r.uniform(0.05, 0.8) * SR), 0.2)
    save("splash", normalize(lowpass(y, 6000), 0.7))


def sfx_slap():
    # a ray that falls flat on the sea: the clap of its belly, the thud under it, the water after it
    dur = 1.3
    n = int(dur * SR)
    clap = bandpass(noise(n, 71), 500, 4200)
    y = [v * (min(1.0, i / 18.0) * math.exp(-i / (0.022 * SR)) + 0.30 * math.exp(-i / (0.075 * SR))) for i, v in enumerate(clap)]
    y = normalize(y, 1.0)
    mix_into(y, pop(0.20, 150, 62, 0.06), 0, 0.9)
    tail = highpass(noise(n, 72), 700)
    tail = [v * min(1.0, i / (0.05 * SR)) * math.exp(-i / (0.26 * SR)) for i, v in enumerate(tail)]
    mix_into(y, normalize(tail, 1.0), int(0.03 * SR), 0.34)
    r = random.Random(73)
    for k in range(22):
        mix_into(y, bubble(r.uniform(500, 1700), 0.04, k + 90), int(r.uniform(0.18, 1.0) * SR), 0.12)
    save("slap", normalize(lowpass(y, 6500), 0.8))


def sfx_alarm():
    y = zeros(0.55)
    for k in range(2):
        n = int(0.12 * SR)
        beep = [(math.sin(TAU * 880 * i / SR) + 0.3 * math.sin(TAU * 1760 * i / SR)) * min(1, i / 100, (n - i) / 100) for i in range(n)]
        mix_into(y, beep, int(k * 0.2 * SR), 0.6)
    save("alarm", normalize(y, 0.5))


def sfx_build():
    dur = 1.2
    n = int(dur * SR)
    y = [0.0] * n
    for ratio, amp, dk in ((1.0, 1.0, 5), (2.31, 0.6, 7), (3.87, 0.4, 9), (5.12, 0.25, 12)):
        f = 140 * ratio
        for i in range(n):
            t = i / SR
            y[i] += amp * math.sin(TAU * f * t) * math.exp(-dk * t)
    mix_into(y, lowpass([v * math.exp(-i / 500.0) for i, v in enumerate(noise(4000, 9))], 1200), 0, 1.2)
    save("build", normalize(reverb(lowpass(y, 3000), 0.3, 1.1), 0.8))


def sfx_death():
    dur = 3.0
    n = int(dur * SR)
    y = [0.0] * n
    ph = 0.0
    for i in range(n):
        t = i / SR
        ph += (110 * math.exp(-t * 0.6)) / SR
        y[i] = (math.sin(TAU * ph) + 0.4 * math.sin(TAU * ph * 1.5)) * math.sin(math.pi * min(1.0, t / dur)) ** 0.5
    mix_into(y, lowpass(noise(n, 77), 200), 0, 2.0)
    save("death", normalize(reverb(lowpass(y, 1200), 0.5, 1.5), 0.8))


def sfx_heart():
    # one beat heard from the inside: a deep double thump
    dur = 0.62
    n = int(dur * SR)
    y = [0.0] * n
    for at, f0, amp in ((0.0, 74, 1.0), (0.17, 60, 0.62)):
        ph = 0.0
        k0 = int(at * SR)
        for i in range(n - k0):
            t = i / SR
            ph += (f0 * math.exp(-t * 9) + 36) / SR
            y[k0 + i] += math.sin(TAU * ph) * math.exp(-t * 15) * min(1.0, i / 60.0) * amp
    mix_into(y, lowpass([v * math.exp(-i / (0.03 * SR)) for i, v in enumerate(noise(n, 41))], 140), 0, 1.6)
    save("heartbeat", normalize(lowpass(y, 260), 0.85))


def sfx_drown():
    # the last air goes: a choked gulp, the burst of bubbles running off to a few
    # stray ones, and a low swell under a far, thin tone as everything fades
    dur = 6.0
    n = int(dur * SR)
    y = [0.0] * n
    m = int(0.9 * SR)
    gulp = svf_band(noise(m, 61), [430 - 260 * (i / m) for i in range(m)], 5.0)
    for i in range(m):
        t = i / SR
        jerk = sum(math.exp(-((t - c) / w) ** 2) * g for c, w, g in ((0.10, 0.05, 1.0), (0.34, 0.07, 0.8), (0.66, 0.09, 0.45)))
        y[i] += gulp[i] * jerk * 2.2
    r = random.Random(907)
    for k in range(120):
        t = 0.06 + (r.random() ** 1.7) * 1.7
        mix_into(y, bubble(r.uniform(150, 820), r.uniform(0.04, 0.13), k), int(t * SR), r.uniform(0.12, 0.42) * (1.0 - 0.35 * t))
    for k in range(26):
        t = 1.6 + (r.random() ** 1.4) * 3.0
        mix_into(y, bubble(r.uniform(260, 1000), r.uniform(0.03, 0.08), 200 + k), int(t * SR), r.uniform(0.05, 0.16) * (1.0 - (t - 1.6) / 3.4))
    rum = lowpass(noise(n, 63), 220)
    ph = 0.0
    for i in range(n):
        t = i / SR
        ph += (54 - 20 * t / dur) / SR
        y[i] += rum[i] * 1.3 * max(0.0, 1 - t / 1.5)
        y[i] += math.sin(TAU * ph) * 0.42 * math.sin(math.pi * min(1.0, t / dur)) ** 1.5
    mix_into(y, [v * math.sin(math.pi * i / (3.6 * SR)) for i, v in enumerate(glide_tone(620, 415, 3.6, 2.5, 5)[:int(3.6 * SR)])], int(1.3 * SR), 0.075)
    save("drown", normalize(reverb(lowpass(y, 2600), 0.42, 1.5), 0.85))


def sfx_step(v):
    # footstep on lava gravel / sand: soft heel thump + short gritty crunch
    dur = 0.32
    n = int(dur * SR)
    y = [0.0] * n
    ph = 0.0
    for i in range(n):
        t = i / SR
        ph += (70 + 30 * v - 40 * t) / SR
        y[i] = math.sin(TAU * ph) * math.exp(-t * 28) * 0.9
    r = random.Random(300 + v)
    for k in range(10 + 3 * v):
        g = int(r.uniform(0.003, 0.012) * SR)
        grain = bandpass(noise(g, 310 + k + 20 * v), 900, 5000)
        grain = [s * math.sin(math.pi * i / g) for i, s in enumerate(grain)]
        mix_into(y, grain, int(r.uniform(0.005, 0.09) * SR), r.uniform(0.25, 0.6))
    save("step_%d" % v, normalize(lowpass(y, 4500), 0.6))


def cry(dur, pitch, seed, breath, mouth):
    """One cry of a bird: the buzz of its syrinx (pitch: Hz over 0..1 of its length) through a
    throat whose first formant is `mouth` (also over 0..1), with so much breath in it."""
    n = int(dur * SR)
    r = random.Random(seed)
    src = [0.0] * n
    ph = wob = 0.0
    for i in range(n):
        u = i / n
        wob += (r.uniform(-1, 1) - wob) * 0.012
        f = pitch(u) * (1 + 0.22 * wob)
        ph += f / SR
        s = sum(math.sin(TAU * ph * h) / h ** 0.75 for h in range(1, 16) if h * f < SR * 0.45)
        rattle = 1 + 0.55 * math.sin(TAU * ph * 0.5 + 0.6)      # the two halves of it, not quite together
        src[i] = s * rattle * min(1.0, u / 0.10, (1 - u) / 0.22) ** 0.8
    air = [v * math.sin(math.pi * i / n) for i, v in enumerate(bandpass(noise(n, seed + 1), 700, 4500))]
    src = [a * (1 - breath) + b * breath * 6 for a, b in zip(src, air)]
    first = svf_band(src, [mouth(i / n) for i in range(n)], 3.2)
    second = svf_band(src, [1250 + 0.9 * mouth(i / n) for i in range(n)], 5.0)
    third = svf_band(src, 3300, 6.0)
    return [a + 0.65 * b + 0.3 * c for a, b, c in zip(first, second, third)]


def sfx_bray():
    # the Galapagos penguin brays like a small donkey: short haws, each after a sharp breath in,
    # then two long ones (penguin.gd, BRAY, opens its bill with them)
    y = zeros(4.1)
    haw = lambda top, end: lambda u: 235 + (top - 235) * math.sin(math.pi * min(1.0, 1.25 * u)) ** 0.6 - end * u * u
    for k, (at, dur) in enumerate([(0.0, 0.13), (0.30, 0.13), (0.60, 0.14), (1.02, 0.80), (2.18, 0.85), (3.38, 0.42)]):
        long = dur > 0.5
        v = cry(dur, haw(335 if long else 290, 55), 700 + k, 0.10, lambda u: 560 + 420 * math.sin(math.pi * u) ** 0.5)
        mix_into(y, v, int(at * SR), 1.0 if long else 0.55 + 0.1 * k)
    for k, (at, dur) in enumerate([(0.17, 0.10), (0.47, 0.10), (0.79, 0.17), (1.88, 0.24), (3.09, 0.24)]):
        v = cry(dur, lambda u: 430 + 190 * u, 730 + k, 0.55, lambda u: 900 + 500 * u)
        mix_into(y, v, int(at * SR), 0.42)
    save("penguin_bray", normalize(reverb(highpass(y, 180), 0.10, 0.7), 0.85))


JOBS = {
    "music_menu": music_menu, "music_ambient": music_ambient, "music_danger": music_danger,
    "swim": lambda: [sfx_swim(v) for v in range(3)], "bubbles": lambda: [sfx_bubbles(v) for v in range(2)],
    "inhale": sfx_inhale, "bite": sfx_bite, "growl": sfx_growl, "hurt": sfx_hurt, "harvest": sfx_harvest,
    "ui": sfx_ui, "mask": sfx_mask, "step": lambda: [sfx_step(v) for v in range(4)], "splash": sfx_splash, "slap": sfx_slap, "alarm": sfx_alarm, "build": sfx_build, "death": sfx_death, "bray": sfx_bray,
    "heartbeat": sfx_heart, "drown": sfx_drown,
}

if __name__ == "__main__":
    want = sys.argv[1:]
    for name, fn in JOBS.items():
        if not want or any(w in name for w in want):
            fn()
