"""Synthesizes the soundtrack for the PlugGuard demo video. Usage: audio.py OUT.wav"""
import sys, wave
import numpy as np

SR = 44100
DUR = 28.0
N = int(SR * DUR)
rng = np.random.default_rng(7)
out = np.zeros(N)

def at(t): return int(t * SR)
def add(sig, t, gain=1.0):
    i = at(t); j = min(N, i + len(sig))
    out[i:j] += sig[: j - i] * gain
def env(n, a=0.005, r=0.05):
    e = np.ones(n); na = max(1, int(a * SR)); nr = max(1, int(r * SR))
    e[:na] = np.linspace(0, 1, na); e[-nr:] *= np.linspace(1, 0, nr); return e
def tone(freq, dur, kind="sine"):
    n = int(dur * SR); tt = np.arange(n) / SR
    f = np.full(n, freq) if np.isscalar(freq) else np.interp(tt, np.linspace(0, dur, len(freq)), freq)
    ph = 2 * np.pi * np.cumsum(f) / SR
    if kind == "sine": return np.sin(ph)
    if kind == "square": return np.tanh(4 * np.sin(ph))
    if kind == "saw": return 2 * ((ph / (2 * np.pi)) % 1) - 1
def lowpass(x, a):  # one-pole
    y = np.empty_like(x); acc = 0.0
    for i in range(len(x)): acc += a * (x[i] - acc); y[i] = acc
    return y
def noise(dur): return rng.standard_normal(int(dur * SR))

# --- café ambience: low murmur + room tone, all but the title card ---
amb_len = 24.5
room = lowpass(noise(amb_len), 0.02) * 0.6
murmur = lowpass(noise(amb_len), 0.08)
mod = 0.5 + 0.5 * np.sin(2 * np.pi * np.arange(len(murmur)) / SR * 1.7) * np.sin(2 * np.pi * np.arange(len(murmur)) / SR * 0.43)
amb = (room + murmur * mod * 0.5)
amb /= np.abs(amb).max()
amb *= env(len(amb), 0.5, 0.8)
add(amb, 0, 0.10)
# occasional cup clinks
for t in (1.3, 5.2, 9.0, 13.8, 23.4):
    c = (tone(2600, 0.25) + 0.5 * tone(3900, 0.25)) * np.exp(-np.arange(int(0.25 * SR)) / SR * 18)
    add(c, t, 0.05)

# --- typing ---
t = 0.2
while t < 3.4:
    click = noise(0.025) * np.exp(-np.arange(int(0.025 * SR)) / SR * 220)
    add(lowpass(click, 0.5), t, 0.25)
    t += rng.uniform(0.07, 0.16)

# --- stomach rumble ---
n = int(1.1 * SR); tt = np.arange(n) / SR
gurgle = np.sin(2 * np.pi * (70 + 30 * np.sin(2 * np.pi * 5 * tt)) * tt) * (0.5 + 0.5 * np.sin(2 * np.pi * 9 * tt)) * env(n, 0.05, 0.3)
gurgle += lowpass(noise(1.1), 0.03) * 2 * env(n, 0.05, 0.3)
add(gurgle, 3.7, 0.45)
# sad trombone "wah wah"
for i, (f0, f1) in enumerate(((247, 233), (233, 220), (220, 196))):
    dur = 0.32 if i < 2 else 0.7
    s = tone([f0, f1], dur, "saw") * env(int(dur * SR), 0.02, 0.1)
    if i == 2: s *= 1 + 0.3 * np.sin(2 * np.pi * 6 * np.arange(len(s)) / SR)
    add(lowpass(s, 0.15), 4.9 + i * 0.36, 0.35)
# thought bubble pops
for t in (4.6, 6.2):
    add(tone([300, 900], 0.08) * env(int(0.08 * SR), 0.002, 0.03), t, 0.3)
# "nope" buzzer when the pack-up bubble is crossed out
add(tone(110, 0.35, "square") * env(int(0.35 * SR), 0.01, 0.05), 6.6, 0.15)

# --- close-up: clicks, lock chime ---
for t in (8.25, 8.85):
    add(noise(0.012) * np.exp(-np.arange(int(0.012 * SR)) / SR * 400), t, 0.5)
add((tone(880, 0.25) + tone(1320, 0.25) * 0.5) * np.exp(-np.arange(int(0.25 * SR)) / SR * 10), 8.87, 0.25)
add((tone(660, 0.35) + tone(990, 0.35) * 0.4) * np.exp(-np.arange(int(0.35 * SR)) / SR * 8), 9.55, 0.25)

# --- run: whoosh + quick footsteps + door slam ---
n = int(0.8 * SR)
wh = lowpass(noise(0.8), 0.25) * np.sin(np.linspace(0, np.pi, n)) ** 2
add(wh, 10.2, 0.5)
for k in range(7):
    add(lowpass(noise(0.05), 0.08) * np.exp(-np.arange(int(0.05 * SR)) / SR * 60), 10.2 + k * 0.1, 0.6)
add(lowpass(noise(0.25), 0.04) * np.exp(-np.arange(int(0.25 * SR)) / SR * 18) * 3, 11.35, 0.6)

# --- tiptoe pizzicato (Karplus-Strong) ---
def pluck(freq, dur=0.35):
    n = int(dur * SR); p = int(SR / freq)
    buf = rng.uniform(-1, 1, p); y = np.empty(n)
    for i in range(n):
        y[i] = buf[i % p]; buf[i % p] = 0.996 * 0.5 * (buf[i % p] + buf[(i + 1) % p])
    return y
notes = [196, 233, 262, 294, 262, 233, 196, 233]
for k, t in enumerate(np.arange(12.1, 14.6, 0.3)):
    add(pluck(notes[k % len(notes)]), t, 0.35)
# hand-rub sneaky "hehe" squeak
add(tone([900, 1300, 900, 1300], 0.4) * env(int(0.4 * SR), 0.02, 0.1), 14.7, 0.08)

# --- yoink pop ---
add(tone([1200, 300], 0.12) * env(int(0.12 * SR), 0.002, 0.04), 15.55, 0.5)
add(noise(0.05) * np.exp(-np.arange(int(0.05 * SR)) / SR * 90), 15.55, 0.3)

# --- SIREN (same sweep as the app) 16.2 .. 22.0 ---
sdur = 22.0 - 16.2
n = int(sdur * SR); tt = np.arange(n) / SR
tri = np.abs(((tt % 1.0) * 2) - 1)            # 1 -> 0 -> 1
freq = 650 + 900 * (1 - tri)
ph = 2 * np.pi * np.cumsum(freq) / SR
siren = np.tanh(4 * np.sin(ph)) * env(n, 0.01, 0.02)
siren = lowpass(siren, 0.55)
add(siren, 16.2, 0.55)

# --- thief: boing + whoosh away ---
n = int(0.6 * SR); tt = np.arange(n) / SR
boing = np.sin(2 * np.pi * np.cumsum(220 + 160 * np.exp(-tt * 6) * np.sin(2 * np.pi * 14 * tt)) / SR) * np.exp(-tt * 4)
add(boing, 18.2, 0.45)
add(wh, 18.8, 0.55)
for k in range(8):
    add(lowpass(noise(0.05), 0.08) * np.exp(-np.arange(int(0.05 * SR)) / SR * 60), 18.8 + k * 0.09, 0.5)

# --- flush ---
n = int(1.2 * SR)
fl = lowpass(noise(1.2), 0.12) * np.sin(np.linspace(0, np.pi, n)) * (1 + 0.4 * np.sin(2 * np.pi * 7 * np.arange(n) / SR))
add(fl, 20.4, 0.25)
# hurried footsteps back
for k in range(6):
    add(lowpass(noise(0.05), 0.08) * np.exp(-np.arange(int(0.05 * SR)) / SR * 60), 21.0 + k * 0.1, 0.6)

# --- disarm: success arpeggio, then relieved sip ---
for k, f in enumerate((523, 659, 784, 1047)):
    add((tone(f, 0.5) + 0.3 * tone(2 * f, 0.5)) * np.exp(-np.arange(int(0.5 * SR)) / SR * 5), 22.0 + k * 0.08, 0.22)
n = int(0.5 * SR)
sip = lowpass(noise(0.5), 0.3) * np.sin(np.linspace(0, np.pi, n)) ** 3
add(sip, 23.2, 0.25)
# contented "ahh": vowel-ish formant on a falling saw
ah = tone([180, 140], 0.9, "saw")
ah = lowpass(ah, 0.12) * env(len(ah), 0.08, 0.4)
add(ah, 23.8, 0.2)

# --- title jingle ---
for k, f in enumerate((392, 523, 659, 784)):
    dur = 0.22 if k < 3 else 0.9
    s = (tone(f, dur, "square") * 0.4 + tone(f, dur)) * env(int(dur * SR), 0.01, 0.15)
    add(lowpass(s, 0.3), 24.6 + k * 0.18, 0.18)

out /= max(1e-9, np.abs(out).max())
out *= 0.89
pcm = (out * 32767).astype(np.int16)
stereo = np.stack([pcm, pcm], axis=1)
with wave.open(sys.argv[1], "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(stereo.tobytes())
print("ok")
