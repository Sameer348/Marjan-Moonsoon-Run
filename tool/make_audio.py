"""Synthesises every sound in the game. Original compositions, stdlib only."""
import array, math, os, random, subprocess, wave
R = 22050
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'audio')
rnd = random.Random(3)
sin, pi, exp = math.sin, math.pi, math.exp

def save(name, s, peak=.85, music=False):
    m = max(1e-6, max(abs(v) for v in s))
    a = array.array('h', (int(max(-1, min(1, v / m * peak)) * 32767) for v in s))
    p = os.path.join(OUT, name + '.wav')
    with wave.open(p, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes(a.tobytes())
    if music:
        subprocess.run(['afconvert', '-f', 'm4af', '-d', 'aac', '-b', '64000', p, p[:-3] + 'm4a'], check=True)
        os.remove(p)

def tone(sec, f): return [f(i / R) for i in range(int(sec * R))]
def noise(sec, env, lp=.3):
    y, out = 0, []
    for i in range(int(sec * R)):
        y += (rnd.uniform(-1, 1) - y) * lp
        out.append(y * env(i / R))
    return out
def mix(*parts):
    out = [0.0] * max(len(p) for p in parts)
    for p in parts:
        for i, v in enumerate(p): out[i] += v
    return out

save('hit', mix(noise(.16, lambda t: exp(-t * 30), .5), tone(.16, lambda t: sin(2 * pi * (150 - 400 * t) * t) * exp(-t * 25))))
save('crash', mix(noise(.6, lambda t: exp(-t * 7), .6), tone(.6, lambda t: (sin(2 * pi * 523 * t) + sin(2 * pi * 811 * t)) * .2 * exp(-t * 9))))
save('boom', mix(noise(1.3, lambda t: exp(-t * 3), .09), tone(1.3, lambda t: .5 * sin(2 * pi * (70 - 22 * t) * t) * exp(-t * 3))))
save('pulse', tone(.2, lambda t: sin(2 * pi * (1100 * t - 2100 * t * t)) * exp(-t * 16)), .6)
save('scatter', mix(noise(.32, lambda t: exp(-t * 13), .4), tone(.32, lambda t: .4 * sin(2 * pi * (420 * t - 560 * t * t)) * exp(-t * 12))))
save('swing', noise(.18, lambda t: sin(pi * t / .18) ** 2, .35), .4)
save('pickup', tone(.3, lambda t: sin(2 * pi * (784 if t < .09 else 1175) * t) * exp(-(t % .09 if t < .09 else t - .09) * 11)), .5)
save('cash', tone(.5, lambda t: sum(sin(2 * pi * f * t) for f in (1568, 2349, 3136)) * exp(-t * 9) * (1 if t > .06 else .5)), .45)
save('win', mix(*[[0.0] * int(i * .13 * R) + tone(.8, lambda t, f=f: (sin(2 * pi * f * t) + .3 * sin(4 * pi * f * t)) * exp(-t * 4)) for i, f in enumerate((392, 494, 587, 784))]), .6)
save('fail', mix(*[[0.0] * int(i * .2 * R) + tone(.6, lambda t, f=f: sin(2 * pi * f * t) * exp(-t * 4)) for i, f in enumerate((330, 294, 220))]), .55)
save('enter', noise(.13, lambda t: exp(-t * 40), .25), .6)
save('horn', tone(.42, lambda t: (sum(sin(2 * pi * f * k * t) / k for f in (415, 523) for k in (1, 2, 3))) * min(1, t * 60) * min(1, (.42 - t) * 30)), .5)
save('heat', tone(.7, lambda t: sin(2 * pi * (620 + 180 * (1 if (t * 5) % 1 < .5 else 0)) * t) * min(1, (.7 - t) * 8)), .4)
save('step', noise(.07, lambda t: exp(-t * 70), .2), .3)
save('siren', tone(2, lambda t: sin(2 * pi * 700 * t + 90 * (1 - math.cos(2 * pi * t))) ), .35)
# Loops: whole cycles so the seam is silent.
save('engine', tone(1, lambda t: sum(sin(2 * pi * 55 * k * t + k) / k ** .8 for k in range(1, 9)) * (1 + .3 * sin(2 * pi * 27 * t))), .5)
rainy = noise(4.4, lambda t: 1, .55); n = int(.4 * R)
for i in range(n): rainy[i] = rainy[i] * i / n + rainy[len(rainy) - n + i] * (1 - i / n)
save('rain', rainy[:-n], .35)

def song(name, bpm, scale, root, chords, seed, drums, lead_gain, bars=16):
    g = random.Random(seed); beat = 60 / bpm; total = int(bars * 4 * beat * R)
    out = [0.0] * total
    def put(at, s, gain):
        o = int(at * R)
        for i, v in enumerate(s): out[(o + i) % total] += v * gain
    hz = lambda n: root * 2 ** (n / 12)
    deg = lambda d: scale[d % len(scale)] + 12 * (d // len(scale))
    cache = {}
    def pluck(f, sec=.9):
        k = (round(f, 2), sec)
        if k not in cache:   # Karplus-Strong string
            p = int(R / f); b = [rnd.uniform(-1, 1) for _ in range(p)]; s = []
            for i in range(int(sec * R)):
                v = b[i % p]; b[i % p] = (v + b[(i + 1) % p]) * .497; s.append(v)
            cache[k] = s
        return cache[k]
    def bass(f, sec): return tone(sec, lambda t: (sin(2 * pi * f * t) + .35 * sin(4 * pi * f * t)) * min(1, t * 90) * exp(-t * 2.4))
    def pad(f, sec): return tone(sec, lambda t: (sin(2 * pi * f * t) + sin(2 * pi * f * 1.004 * t)) * sin(pi * t / sec) ** .6)
    dha = mix(tone(.32, lambda t: sin(2 * pi * (92 * t + 5 * (1 - exp(-t * 18)))) * exp(-t * 11)), noise(.03, lambda t: exp(-t * 120)))
    tin = tone(.13, lambda t: (sin(2 * pi * 415 * t) + .5 * sin(2 * pi * 640 * t)) * exp(-t * 34))
    tick = noise(.04, lambda t: exp(-t * 110), .9)
    # One four-bar melody, answered with a varied ending.
    phrase = []; d = 7
    for i in range(32):
        d = max(3, min(13, d + g.choice((-2, -1, -1, 1, 1, 2))))
        phrase.append(d if g.random() < (.85 if i % 4 == 0 else .52) else None)
    for bar in range(bars):
        c = chords[bar % len(chords)]; t0 = bar * 4 * beat
        for k in (0, 1.5, 2.5, 3): put(t0 + k * beat, bass(hz(deg(c)) / 2, beat * .95), .5)
        for k in (0, 2, 4): put(t0, pad(hz(deg(c + k)), 4 * beat), .075)
        for s in range(16):
            if drums[0][s] == 'x': put(t0 + s * beat / 4, dha, .8)
            if drums[1][s] == 'x': put(t0 + s * beat / 4, tin, .28)
            if s % 2 == 0: put(t0 + s * beat / 4, tick, .1)
        for s in range(8):
            put(t0 + s * beat / 2, pluck(hz(deg(c + (0, 2, 4, 2, 7, 4, 2, 4)[s])), .6), .13)
            m = phrase[(bar % 4) * 8 + s]
            if m is not None and bar % 8 != 7: put(t0 + s * beat / 2, pluck(hz(deg(m + (1 if bar % 8 > 3 and s > 5 else 0)) + 12)), lead_gain)
    save(name, out, .8, True)

song('title', 84, (0, 2, 3, 5, 7, 8, 10), 146.8, (0, 5, 3, 4), 21, ('x.....x...x.....', '....x.......x..x'), .34)
song('radio_bazaar', 116, (0, 1, 4, 5, 7, 8, 10), 146.8, (0, 0, 1, 0, 3, 3, 1, 0), 8, ('x..x..x.x..x.x..', '..x.xx.x..x.xx.x'), .36)
song('radio_monsoon', 92, (0, 2, 4, 6, 7, 9, 11), 130.8, (0, 4, 5, 1), 34, ('x.......x.x.....', '....x.......x...'), .33)
song('chase', 138, (0, 1, 3, 5, 7, 8, 10), 110, (0, 0, 5, 1), 55, ('x.x.x..xx.x.x.xx', '..x..xx...x..xxx'), .26)
