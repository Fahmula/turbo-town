"""Synthesised vehicle sounds for build_audio.py: the ones that are naturally
electronic or noise-like, where synthesis is as good as a recording (reverse
beeper, wind, road roar, air brakes, turbo whine and blow-off,
exhaust pops, suspension knocks, splashes, shift clunks), plus fallbacks.

Every function is deterministic (fixed seeds) and returns mono float32 at
dsp.RATE. Loops have an exact length, and their periodic parts complete a
whole number of cycles, so they loop without a seam.
"""
import math

import numpy as np

import dsp

R = dsp.RATE


def _t(seconds):
    return np.arange(int(seconds * R)) / R


def _loop_sine(freq, seconds, phase=0.0):
    """A sine with a whole number of cycles in `seconds` (rounds `freq`)."""
    cycles = max(1, round(freq * seconds))
    return np.sin(2 * np.pi * cycles * _t(seconds) / seconds + phase)


def _lfo(seconds, cycles, phase=0.0):
    """Slow modulation that completes `cycles` whole cycles over the loop."""
    return np.sin(2 * np.pi * cycles * _t(seconds) / seconds + phase)


# ------------------------------------------------------------------ loops --

def reverse_beeper():
    """Truck / bus reversing beeper: 1.1 kHz piezo, 0.5 s on, 0.5 s off."""
    s = 1.0
    t = _t(s)
    tone = _loop_sine(1100, s) + 0.18 * _loop_sine(2200, s) + 0.08 * _loop_sine(3300, s)
    gate = np.where(t < 0.5, 1.0, 0.0)
    ramp = int(0.006 * R)
    on = np.convolve(gate, np.ones(ramp) / ramp, mode="same")
    return dsp.normalize_peak(tone * on, -3.0)


def wind(seconds=6.0):
    """Air rush at speed: low roar with slow gusts and a faint mirror whistle."""
    n = int(seconds * R)
    roar = dsp.noise(n, 11, "brown") * 0.7 + dsp.noise(n, 12, "pink") * 0.5
    roar = dsp.peaks(dsp.lowpass(roar, 1100, 2), [(280, 1.2, 1.0), (700, 1.5, 0.5), (60, 2.0, 0.3)])
    gust = 1.0 + 0.25 * _lfo(seconds, 2, 0.3) + 0.15 * _lfo(seconds, 5, 1.1) + 0.08 * _lfo(seconds, 11, 2.0)
    whistle = dsp.peaks(dsp.noise(n, 13), [(2300, 18.0, 1.0), (3400, 22.0, 0.5)])
    whistle *= 0.5 + 0.5 * _lfo(seconds, 3, 0.7)
    x = roar * gust + dsp.normalize_rms(whistle, dsp.db(dsp.rms(roar)) - 24)
    return dsp.normalize_rms(x, -20.0)


def road_roar(seconds=6.0):
    """Tyre roll on asphalt, as heard from the chase camera: a soft, dark
    roar (most of it 60-500 Hz, a tread hum around 800 Hz so small speakers
    like the Steam Deck's still carry it, nothing hissy above ~2 kHz) that
    swells and settles slowly like a changing road surface. Meant to sit
    under the engine (the owner found the earlier hissy roar annoying,
    2026-10-02)."""
    n = int(seconds * R)
    rumble = dsp.lowpass(dsp.noise(n, 22, "brown"), 250, 2)
    body = dsp.peaks(dsp.noise(n, 21, "pink"), [(200, 1.2, 0.7), (400, 1.3, 1.0), (800, 1.5, 0.6)])
    body = dsp.lowpass(body, 1400, 4)
    x = dsp.normalize_rms(rumble, -24) + dsp.normalize_rms(body, -21)
    # Surface texture: slow, irregular swells (patches, joints), not a beat.
    swell = dsp.lowpass(dsp.noise(n, 25), 1.5, 2)
    x *= 1.0 + 0.18 * swell / (np.max(np.abs(swell)) + 1e-9)
    x = dsp.highpass(x, 35, 2)  # no sub-bass mud
    return dsp.normalize_rms(x, -20.0)


def gravel_roll(seconds=4.0, seed=31):
    """Fallback gravel crunch: dense random stone clicks over a dusty roar."""
    n = int(seconds * R)
    rng = np.random.default_rng(seed)
    clicks = np.zeros(n, dtype=np.float32)
    count = int(seconds * 2600)
    idx = rng.integers(0, n, count)
    clicks[idx] = rng.standard_normal(count) * rng.random(count) ** 2.5
    clicks = dsp.peaks(clicks, [(1800, 0.9, 1.0), (4200, 1.2, 0.6), (650, 1.0, 0.4)])
    roar = dsp.lowpass(dsp.noise(n, seed + 1, "pink"), 900, 2)
    x = dsp.normalize_rms(clicks, -22) + dsp.normalize_rms(roar, -26)
    return dsp.normalize_rms(x, -20.0)


def tyre_squeal(seconds=3.0, seed=41):
    """Fallback squeal: several strained partials (rubber stick-slip at a few
    contact patches) whose pitch and level wobble independently, over a
    rubbery hiss; whole thing seamlessly looped."""
    n = int(seconds * R)
    rng = np.random.default_rng(seed)
    x = np.zeros(n)
    for k, (f0, amp) in enumerate(((1050, 1.0), (1290, 0.7), (1760, 0.45), (2380, 0.3), (880, 0.35))):
        wob = dsp.lowpass(rng.standard_normal(n).astype(np.float32), 7 + 3 * k, 2)
        wob = wob / (np.max(np.abs(wob)) + 1e-9)
        f = f0 * (1.0 + 0.03 * wob)
        ph = 2 * np.pi * np.cumsum(f) / R + rng.uniform(0, 6.28)
        am = dsp.lowpass(rng.standard_normal(n).astype(np.float32), 18, 2)
        am = np.clip(0.6 + 2.5 * am / (np.max(np.abs(am)) + 1e-9), 0.05, 1.5)
        x += amp * am * (np.sin(ph) + 0.35 * np.sin(2 * ph + 0.5) + 0.12 * np.sin(3 * ph + 1.3))
    hiss = dsp.peaks(dsp.noise(n, seed + 2), [(2400, 1.5, 1.0), (5200, 2.0, 0.5)])
    x = dsp.normalize_rms(x.astype(np.float32), -20) + dsp.normalize_rms(hiss, -28)
    xf = int(0.15 * R)
    x = dsp.make_loop(np.concatenate([x, x[:xf]]), n - xf, xf)
    return dsp.normalize_rms(x, -18.0)


def metal_scrape(seconds=3.0, seed=51):
    """Fallback bodywork grinding: rough grit through inharmonic metal-panel
    resonances, with uneven pressure."""
    n = int(seconds * R)
    rng = np.random.default_rng(seed)
    grit = rng.standard_normal(n).astype(np.float32) * (rng.random(n) ** 4).astype(np.float32)
    modes = [(820, 14, 0.6), (1370, 16, 1.0), (2210, 18, 0.8), (3150, 20, 0.7), (4480, 22, 0.5), (6010, 25, 0.35)]
    ring = dsp.peaks(grit, modes)
    rumble = dsp.lowpass(dsp.noise(n, seed + 1, "brown"), 250, 2)
    press = 0.7 + 0.3 * _lfo(seconds, 3, 0.2) + 0.15 * _lfo(seconds, 13, 1.3)
    x = (dsp.normalize_rms(ring, -20) + dsp.normalize_rms(rumble, -27)) * press
    return dsp.normalize_rms(x, -18.0)


def whine(freq, seconds=1.0, harmonics=((2, 0.25), (3, 0.08)), noise_db=-26.0, seed=61):
    """Turbo / supercharger whine: a pure tone with a few harmonics and a
    narrow band of air noise around it."""
    n = int(seconds * R)
    x = _loop_sine(freq, seconds)
    for k, a in harmonics:
        x = x + a * _loop_sine(freq * k, seconds, 0.4 * k)
    air = dsp.peaks(dsp.noise(n, seed), [(freq, 8.0, 1.0), (freq * 2, 10.0, 0.3)])
    x = dsp.normalize_rms(x, -20) + dsp.normalize_rms(air, -20 + noise_db + 20)
    return dsp.normalize_rms(x, -18.0)


def propeller(rpm=2400.0, blades=2, seconds=1.6, seed=65):
    """A light plane's propeller, steady at `rpm`: the blade-pass tone (rpm /
    60 x blades, 80 Hz for two blades at 2400 rpm) and its harmonics, which
    the Steam Deck's speakers keep from the 4th up, plus air noise pulsing
    once per blade ("whop-whop"). Whole cycles over the loop: seamless."""
    n = int(seconds * R)
    bpf = rpm / 60.0 * blades
    rng = np.random.default_rng(seed)
    tone = np.zeros(n)
    for k in range(1, 25):
        tone += _loop_sine(bpf * k, seconds, rng.uniform(0, 2 * np.pi)) / k ** 0.75
    pulse = (0.5 + 0.5 * _loop_sine(bpf, seconds, 0.3)) ** 3
    air = dsp.bandpass(dsp.noise(n, seed + 1, "pink"), 400, 3200, 2) * (0.35 + 0.65 * pulse)
    thrum = dsp.lowpass(dsp.noise(n, seed + 2, "brown"), 180, 2)
    x = dsp.normalize_rms(tone, -22) + dsp.normalize_rms(air, -21) + dsp.normalize_rms(thrum, -30)
    return dsp.normalize_rms(x, -18.0)


def rotor(rpm=400.0, blades=2, tail_rpm=2300.0, tail_blades=2, seconds=3.0, seed=67):
    """A light helicopter's rotors at flying speed: the main rotor's blade
    slap ("whop-whop", 13 a second for two blades at 400 rpm) and the tail
    rotor's buzz on top, plus the rotor wash. The slap's beat sits in the
    100-1500 Hz harmonics and a pulsing band of air noise, so the Steam
    Deck's speakers (nothing much below ~200 Hz) still carry the rhythm.
    Whole cycles over the loop (and FFT-filtered noise, which is periodic):
    seamless."""
    n = int(seconds * R)
    t = _t(seconds)
    bpf = round(rpm / 60.0 * blades * seconds) / seconds
    rng = np.random.default_rng(seed)
    # The slap: a sharp pulse once per blade pass as harmonics of the beat.
    slap = np.zeros(n)
    k = 1
    while bpf * k < 1800.0:
        slap += np.sin(2 * np.pi * bpf * k * t + rng.uniform(-0.2, 0.2)) / k ** 0.55
        k += 1
    phase = (t * bpf) % 1.0
    env = np.exp(-phase / 0.09)
    swish = dsp.bandpass(dsp.noise(n, seed + 1, "pink"), 250, 2600, 2) * (0.25 + 0.75 * env)
    whoosh = dsp.lowpass(dsp.noise(n, seed + 2, "pink"), 900, 2) * (0.6 + 0.4 * np.exp(-((phase - 0.5) % 1.0) / 0.25))
    tbpf = round(tail_rpm / 60.0 * tail_blades * seconds) / seconds
    tail = np.zeros(n)
    for j in range(1, 22):
        tail += np.sin(2 * np.pi * tbpf * j * t + 0.37 * j) / j ** 0.9
    tail = dsp.peaks(tail.astype(np.float32), [(tbpf * 4, 2.0, 0.6), (tbpf * 8, 2.0, 0.4)])
    x = (dsp.normalize_rms(slap.astype(np.float32), -21) + dsp.normalize_rms(swish, -21)
         + dsp.normalize_rms(whoosh, -25) + dsp.normalize_rms(tail, -29))
    return dsp.normalize_rms(x, -18.0)


def turbine(rpm, seconds=1.0, seed=111):
    """A helicopter's turboshaft at `rpm` (Helicopter.engine_rpm: about 1,500
    starting up, 5,600-6,000 flying): the compressor's whine (rpm x 0.55 Hz),
    the gearbox's tone, combustion roar and a high hiss, the roar growing
    with rpm."""
    n = int(seconds * R)
    f = rpm * 0.55
    whine = _loop_sine(f, seconds) + 0.3 * _loop_sine(f * 2, seconds, 0.7) + 0.1 * _loop_sine(f * 3, seconds, 1.9)
    air = dsp.peaks(dsp.noise(n, seed), [(f, 10.0, 1.0), (f * 2, 12.0, 0.4)])
    gear = _loop_sine(rpm * 0.075, seconds) + 0.5 * _loop_sine(rpm * 0.15, seconds, 0.4)
    roar = dsp.peaks(dsp.lowpass(dsp.noise(n, seed + 1, "pink"), 1600, 2), [(420, 1.2, 0.6)])
    hiss = dsp.bandpass(dsp.noise(n, seed + 2), 4500, 9000, 2)
    loud = min(rpm / 6000.0, 1.0)
    x = (dsp.normalize_rms(whine, -24) + dsp.normalize_rms(air, -32) + dsp.normalize_rms(gear, -30)
         + dsp.normalize_rms(roar, -19 - 9 * (1 - loud)) + dsp.normalize_rms(hiss, -31))
    return dsp.normalize_rms(x, -18.0)


def turbine_start(seed=121):
    """Starting the turboshaft (3.2 s): the starter's whine winding up,
    light-off (a soft whoomp of roar), then the whine climbing toward the
    1,500 rpm loop it hands over to. (It had igniter ticks too: on speakers
    they were the loudest thing in it, a "tap tap tap" the owner took for a
    glitch, 2026-11-09.)"""
    s = 3.2
    n = int(s * R)
    starter = _sweep(lambda tt: np.interp(tt, [0.0, 1.1, 1.4, 3.2], [60.0, 380.0, 430.0, 1500 * 0.55]), s, harmonics=6)
    starter = starter * dsp.envelope(n, [(0, 0), (0.15, 0.7), (1.2, 1.0), (3.2, 0.8)])
    roar = dsp.lowpass(dsp.noise(n, seed, "pink"), 1400, 2) * dsp.envelope(n, [(0, 0), (1.3, 0), (1.6, 1.2), (2.0, 0.8), (3.2, 0.9)])
    x = dsp.normalize_rms(starter, -24) + dsp.normalize_rms(roar, -22)
    # The level it had beside the ticks: VehicleAudio plays it at -7 dB to
    # hand over to the idle loop.
    return dsp.fade(dsp.normalize_peak(x, -11.65), 0.01, 0.15)


ELECTRIC_HZ_PER_RPM = 0.065


def electric(rpm, seconds=1.0, seed=131):
    """The electric SUV's motor at `rpm` (Vehicle.engine_rpm: 300 standing
    still, about 7,900 at 100 km/h, 15,000 flat out at 190 km/h). Every
    partial is a multiple of f0 = rpm x 0.065 Hz, so the loops agree when
    VehicleAudio pitches one toward the next. Low down it's a soft two-note hum, like a
    real electric car's pedestrian warning sound (330 and 440 Hz standing
    still, rising with speed: kept above ~300 Hz so the Steam Deck's small
    speakers still play it); with speed the motor's whine takes over (its
    2nd and 3rd orders, a faint inharmonic "singing" partial) over a breath
    of cooling air."""
    n = int(seconds * R)
    f0 = rpm * ELECTRIC_HZ_PER_RPM
    hum_amount = max(0.0, 1.0 - rpm / 3500.0) ** 1.5
    whine_amount = min(rpm / 7000.0, 1.0)
    hum = _loop_sine(17 * f0, seconds) + 0.8 * _loop_sine(22.6 * f0, seconds, 0.9) + 0.25 * _loop_sine(34 * f0, seconds, 0.3)
    hum = hum * (0.85 + 0.15 * _lfo(seconds, 3))
    whine = (0.35 * _loop_sine(f0, seconds) + _loop_sine(2 * f0, seconds, 0.4) + 0.55 * _loop_sine(3 * f0, seconds, 1.1)
             + 0.18 * _loop_sine(6.5 * f0, seconds, 2.0))
    whine = whine * (0.9 + 0.1 * _lfo(seconds, 7, 0.5))
    air = dsp.peaks(dsp.noise(n, seed), [(max(4 * f0, 600.0), 3.0, 1.0)])
    x = dsp.normalize_rms(air, -36)
    if hum_amount > 0.0:
        x = x + dsp.normalize_rms(hum, -20 + 20 * math.log10(max(hum_amount, 1e-3)))
    if whine_amount > 0.05:
        x = x + dsp.normalize_rms(whine, -20 + 20 * math.log10(whine_amount))
    return dsp.normalize_rms(x, -18.0)


def electric_start(seed=141):
    """The electric SUV switching on (1.4 s): a soft two-note chime, then the
    standing-still hum fading in to hand over to its loop."""
    s = 1.4
    n = int(s * R)
    t = _t(s)
    x = np.zeros(n, dtype=np.float32)
    for (f, at) in ((660.0, 0.0), (880.0, 0.22)):
        tt = np.maximum(t - at, 0.0)
        env = np.where(t >= at, np.minimum(tt / 0.01, 1.0) * np.exp(-tt / 0.35), 0.0)
        x += (env * (np.sin(2 * np.pi * f * tt) + 0.2 * np.sin(2 * np.pi * 2 * f * tt))).astype(np.float32)
    f0 = 300 * ELECTRIC_HZ_PER_RPM
    hum = np.sin(2 * np.pi * 17 * f0 * t) + 0.8 * np.sin(2 * np.pi * 22.6 * f0 * t + 0.9)
    hum = hum * dsp.envelope(n, [(0, 0), (0.5, 0), (1.2, 0.18), (1.4, 0.18)])
    x = x + hum.astype(np.float32)
    return dsp.fade(dsp.normalize_peak(x, -9.0), 0.005, 0.05)


def outboard(rpm, seconds=1.0, seed=151):
    """The speedboat's outboard motor (a V6 four-stroke) at `rpm`
    (Boat.engine_rpm: 750 idling, 6,000 flat out): firing pulses three times
    a turn (rpm / 20 Hz) as a buzzy note with one bank of cylinders a little
    stronger (a third sub-harmonic: the lumpy idle), the exhaust bubbling
    out through the propeller hub (a wet burble that fades as the revs
    climb), the gearcase's whine and the intake's hiss on top. Cut below
    ~70 Hz and lifted round 300-600 Hz so the Steam Deck's small speakers
    still carry it (owner, 2026-10-02)."""
    n = int(seconds * R)
    t = _t(seconds)
    cycles = max(3, round(rpm / 20.0 * seconds / 3.0) * 3)
    f = cycles / seconds
    buzz = np.zeros(n)
    for k in range(1, 48):
        if f * k > 9000.0:
            break
        buzz += np.sin(2 * np.pi * f * k * t + 0.7 * k) / k ** 0.8
    lump = _loop_sine(f / 3.0, seconds) + 0.6 * _loop_sine(2.0 * f / 3.0, seconds, 0.4)
    buzz = buzz * (1.0 + 0.25 * _lfo(seconds, cycles // 3, 0.9))
    pulse = (0.5 + 0.5 * np.sin(2 * np.pi * f * t)) ** 4
    burble = dsp.lowpass(dsp.noise(n, seed, "pink"), 900, 2) * (0.35 + pulse)
    whine = _loop_sine(rpm / 60.0 * 14.0, seconds) + 0.3 * _loop_sine(rpm / 60.0 * 28.0, seconds, 0.6)
    hiss = dsp.bandpass(dsp.noise(n, seed + 1), 3000, 8000, 2)
    hi = min(rpm / 6000.0, 1.0)
    x = (dsp.normalize_rms(buzz, -20) + dsp.normalize_rms(lump, -27 + 4 * (1 - hi))
         + dsp.normalize_rms(burble, -22 - 8 * hi) + dsp.normalize_rms(whine, -36 + 6 * hi)
         + dsp.normalize_rms(hiss, -40 + 8 * hi))
    x = dsp.peaks(dsp.highpass(x, 70, 2), [(420, 1.0, 0.5)])
    return dsp.normalize_rms(x, -18.0)


def outboard_start(seed=171):
    """The outboard starting (1.3 s): the starter cranking it over (a whirr
    and compression pulses), it catches with a burst of revs and settles to
    the 750 rpm loop it hands over to."""
    s = 1.3
    n = int(s * R)
    t = _t(s)
    crank = _sweep(lambda tt: np.full_like(tt, 13.0), s, harmonics=20) * dsp.envelope(n, [(0, 0), (0.05, 1), (0.55, 1), (0.62, 0)])
    whirr = _sweep(lambda tt: np.interp(tt, [0.0, 0.5], [700.0, 1000.0]), s, harmonics=4) * dsp.envelope(n, [(0, 0), (0.04, 0.5), (0.55, 0.5), (0.6, 0)])
    # Firing rate (rpm / 20 Hz): 300 rpm cranking, a burst to 1,900, then 760.
    catch = _sweep(lambda tt: np.interp(tt, [0.0, 0.55, 0.75, 1.3], [15.0, 15.0, 95.0, 38.0]), s, harmonics=40)
    catch = catch * dsp.envelope(n, [(0, 0), (0.55, 0), (0.6, 1.0), (1.3, 0.8)])
    burble = dsp.lowpass(dsp.noise(n, seed, "pink"), 900, 2) * dsp.envelope(n, [(0, 0), (0.58, 0), (0.7, 1.0), (1.3, 0.7)])
    x = (dsp.normalize_rms(crank, -26) + dsp.normalize_rms(whirr, -32) + dsp.normalize_rms(catch, -20)
         + dsp.normalize_rms(burble, -24))
    x = dsp.highpass(x, 70, 2)
    return dsp.fade(dsp.normalize_peak(x, -9.0), 0.005, 0.08)


def water_wash(seconds=4.0, seed=181):
    """Water rushing along a hull, as heard from the chase camera: a dark,
    swelling wash with soft slaps of chop against the bow. Kept dark (no
    hiss on top: the owner dislikes road hiss, 2026-10-02)."""
    n = int(seconds * R)
    rng = np.random.default_rng(seed)
    wash = dsp.bandpass(dsp.noise(n, seed, "pink"), 180, 1500, 2)
    swell = 1.0 + 0.3 * _lfo(seconds, 3, 0.2) + 0.18 * _lfo(seconds, 7, 1.3)
    slap = np.zeros(n)
    m = int(0.14 * R)
    tt = np.arange(m) / R
    env = np.minimum(tt / 0.012, 1.0) * np.exp(-tt * 22.0)      # soft onset: thumps, not clicks
    for _ in range(int(seconds * 5)):
        idx = (int(rng.integers(0, n)) + np.arange(m)) % n     # wraps: seamless
        slap[idx] += rng.standard_normal(m) * env * rng.uniform(0.3, 1.0)
    slap = dsp.lowpass(slap.astype(np.float32), 900, 2)
    x = dsp.normalize_rms(wash * swell, -21) + dsp.normalize_rms(slap, -29)
    return dsp.normalize_rms(dsp.highpass(x, 60, 2), -20.0)


def thruster(seconds=4.0, seed=191):
    """The flying roadster's cold-gas thrusters running, as heard from the
    chase camera: a full, steady jet roar with a fast flutter, kept dark (no
    hiss on top: the owner dislikes hiss, 2026-10-02) so it reads as power,
    not as a leak. Its body sits round 350-800 Hz, where the Steam Deck's
    small speakers still carry it, with only a little below 200 Hz."""
    n = int(seconds * R)
    roar = dsp.noise(n, seed, "brown") * 0.6 + dsp.noise(n, seed + 1, "pink") * 0.6
    roar = dsp.peaks(dsp.lowpass(roar, 1600, 2), [(380, 1.4, 1.0), (760, 1.8, 0.5), (180, 2.0, 0.35)])
    flutter = 1.0 + 0.12 * _lfo(seconds, 41, 0.4) + 0.06 * _lfo(seconds, 87, 1.7) + 0.05 * _lfo(seconds, 3, 2.2)
    x = dsp.highpass(roar * flutter, 90, 2)
    return dsp.normalize_rms(x, -20.0)


def thruster_burst(seed=195):
    """The thrusters firing up (lift-off, pushing off a wall): a soft low
    thump into a whoosh that dies away in about a second."""
    dur = 1.2
    n = int(dur * R)
    t = _t(dur)
    src = dsp.noise(n, seed, "pink") * 0.6 + dsp.noise(n, seed + 1, "brown") * 0.8
    body = dsp.lowpass(src, 1500, 2)
    thump = np.sin(2 * np.pi * (70 - 25 * np.clip(t / 0.25, 0, 1)) * t) * np.exp(-t * 9.0)
    env = np.clip(t / 0.02, 0, 1) * np.exp(-t * 3.2)
    x = body * env + 0.6 * thump * np.clip(t / 0.005, 0, 1)
    return dsp.fade(dsp.normalize_peak(dsp.highpass(x, 40, 2), -2.0), 0.002, 0.15)


def horn(freqs, seconds=1.0, formants=((1600, 2.0, 1.0), (3100, 3.0, 0.6)), brass=0.0, seed=71):
    """Horn loop: buzzy (sawtooth-like, band-limited) tones through the
    diaphragm/trumpet formants. Electric car horns are two tones a third or
    so apart; air horns are a deeper chord with some breath. `freqs` are
    rounded to whole cycles per loop."""
    n = int(seconds * R)
    x = np.zeros(n)
    for i, f in enumerate(freqs):
        cycles = round(f * seconds)
        for k in range(1, 40):
            fk = cycles * k / seconds
            if fk > 9000:
                break
            amp = 1.0 / k ** (1.1 - 0.3 * brass)
            x += amp * np.sin(2 * np.pi * cycles * k * _t(seconds) / seconds + 0.7 * k + i)
    x = dsp.peaks(x.astype(np.float32), list(formants) + [(freqs[0] * 2, 3.0, 0.5)])
    x = x + 0.6 * dsp.highpass(x, 300)
    if brass > 0:
        air = dsp.peaks(dsp.noise(n, seed), [(freqs[0] * 3, 4.0, 1.0)])
        x = x + dsp.normalize_rms(air, dsp.db(dsp.rms(x)) - 26)
    x = dsp.soft_clip(dsp.normalize_peak(x, -2.0), 1.6)
    return dsp.normalize_rms(x, -14.0)


# ------------------------------------------------------------ garage horns --
# Fun horns for the garage's EXTRAS tab (PartsCatalog.HORNS). They loop while
# the horn is held and restart from the top on each press, so patterned ones
# (klaxon, tune, honks) end in a short gap.

def _sweep(freq_fn, seconds, harmonics=30, fmax=9000.0):
    """A buzzy tone whose pitch follows freq_fn(t) (Hz), band-limited."""
    t = _t(seconds)
    f = freq_fn(t)
    phase = 2 * np.pi * np.cumsum(f) / R
    x = np.zeros(len(t))
    for k in range(1, harmonics + 1):
        x += np.where(f * k < fmax, 1.0 / k, 0.0) * np.sin(k * phase)
    return x.astype(np.float32)


def _gate(t, on, off, ramp=0.012):
    return np.clip((t - on) / ramp, 0, 1) * np.clip((off - t) / ramp, 0, 1)


def klaxon():
    """Old-timer "ah-oo-gah": a rasping buzzer that whoops up, holds, and
    drops at the end."""
    s = 1.05
    t = _t(s)
    f = np.interp(t, [0.0, 0.32, 0.58, 0.72, 0.8], [150, 330, 340, 230, 200])
    x = _sweep(lambda _t: f, s)
    x *= 1.0 + 0.35 * np.sin(2 * np.pi * 58 * t)                 # the motor's rasp
    x = dsp.peaks(x, [(850, 2.0, 1.4), (2300, 2.5, 0.8), (3600, 3.0, 0.4)])
    x *= _gate(t, 0.0, 0.8, 0.02)
    x = dsp.soft_clip(dsp.normalize_peak(x, -2.0), 1.8)
    return dsp.normalize_rms(x, -16.0)


def tune():
    """A made-up fanfare (a rising major arpeggio and a held top note) on a
    two-tone electric horn timbre."""
    notes = [(523.25, 0.15), (659.25, 0.15), (783.99, 0.15), (1046.5, 0.42), (783.99, 0.15), (1046.5, 0.55)]
    gap = 0.3
    s = sum(d for _, d in notes) + gap
    t = _t(s)
    f = np.zeros(len(t))
    env = np.zeros(len(t))
    at = 0.0
    for (hz, d) in notes:
        on = (t >= at) & (t < at + d)
        f[on] = hz
        env += _gate(t, at, at + d - 0.02, 0.01)
        at += d
    f[f == 0] = notes[-1][0]
    x = _sweep(lambda _t: f, s, harmonics=16) + 0.6 * _sweep(lambda _t: f * 1.26, s, harmonics=12)
    x = dsp.peaks(x, [(1500, 2.0, 1.0), (3000, 3.0, 0.5)])
    x *= env
    x = dsp.soft_clip(dsp.normalize_peak(x, -2.0), 1.3)
    return dsp.normalize_rms(x, -17.0)


def clown():
    """A rubber-bulb horn: two quick nasal honks."""
    s = 0.72
    t = _t(s)
    f = np.full(len(t), 470.0)
    env = np.zeros(len(t))
    for on in (0.0, 0.3):
        seg = (t >= on) & (t < on + 0.24)
        f[seg] = np.interp(t[seg] - on, [0.0, 0.05, 0.24], [380, 520, 430])
        env += _gate(t, on, on + 0.24, 0.015) * np.interp(t - on, [0.0, 0.05, 0.24], [0.6, 1.0, 0.7])
    x = _sweep(lambda _t: f, s, harmonics=24)
    x = dsp.peaks(x, [(1100, 2.5, 1.6), (2600, 3.0, 0.9)])
    x *= env
    x = dsp.soft_clip(dsp.normalize_peak(x, -2.0), 2.2)
    return dsp.normalize_rms(x, -17.0)


def train():
    """A three-chime air horn chord (steady, loops while held)."""
    return horn((277.2, 349.2, 415.3), seconds=1.0, formants=((900, 2.0, 1.0), (2200, 3.0, 0.5)), brass=1.0, seed=73)


# -------------------------------------------------------------- one-shots --

def air_brake(seed=81):
    """Air-brake release: a valve chuff, then a bright hiss that dies away."""
    n = int(1.3 * R)
    t = _t(1.3)
    hiss = dsp.bandpass(dsp.noise(n, seed), 1600, 9500, 2)
    hiss *= np.exp(-t * 2.6) * np.clip(t / 0.012, 0, 1)
    hiss *= 1.0 + 0.15 * np.sin(2 * np.pi * 31 * t)
    chuff = dsp.lowpass(dsp.noise(n, seed + 1), 900, 2) * np.exp(-t * 40.0)
    x = dsp.normalize_rms(hiss, -16) + dsp.normalize_rms(chuff, -24)
    return dsp.fade(dsp.normalize_peak(x, -1.0), 0.002, 0.15)


def blowoff(seed=91):
    """Turbo blow-off valve: a fluttering 'pssh' falling in pitch."""
    dur = 0.55
    n = int(dur * R)
    t = _t(dur)
    src = dsp.noise(n, seed)
    lo = dsp.bandpass(src, 1200, 3000)
    hi = dsp.bandpass(src, 3000, 8000)
    sweep = np.clip(t / dur, 0, 1)
    x = hi * (1 - sweep) + lo * sweep
    flutter = 0.65 + 0.35 * np.sign(np.sin(2 * np.pi * 22 * t)) * np.exp(-t * 3)
    env = np.clip(t / 0.01, 0, 1) * np.exp(-t * 5.5)
    return dsp.fade(dsp.normalize_peak(x * flutter * env, -2.0), 0.001, 0.08)


def exhaust_pop(seed):
    """An exhaust pop/crackle: a sharp crack over a short low 'bap'."""
    rng = np.random.default_rng(seed)
    dur = 0.18
    n = int(dur * R)
    t = _t(dur)
    crack = dsp.bandpass(dsp.noise(n, seed), 1500, 7000) * np.exp(-t * rng.uniform(90, 160))
    body_f = rng.uniform(85, 150)
    body = np.sin(2 * np.pi * body_f * t * (1 - 0.6 * t)) * np.exp(-t * rng.uniform(28, 45))
    rumble = dsp.lowpass(dsp.noise(n, seed + 7), 400, 2) * np.exp(-t * 30)
    x = dsp.normalize_peak(crack, -6) * rng.uniform(0.5, 1.0) + dsp.normalize_peak(body, -3) + dsp.normalize_peak(rumble, -8)
    return dsp.fade(dsp.normalize_peak(dsp.soft_clip(x, 1.5), -1.0), 0.0005, 0.03)


def knock(seed, heavy=False):
    """Suspension knock over a bump (heavy = a landing): a low thump, a
    rubbery clunk and a light metallic rattle."""
    rng = np.random.default_rng(seed)
    dur = 0.45 if heavy else 0.22
    n = int(dur * R)
    t = _t(dur)
    f0 = rng.uniform(55, 70) if heavy else rng.uniform(80, 110)
    thump = np.sin(2 * np.pi * f0 * t * (1 - 0.35 * t / dur)) * np.exp(-t * (14 if heavy else 26))
    clunk = dsp.bandpass(dsp.noise(n, seed), 250, 1400) * np.exp(-t * (45 if heavy else 70))
    rattle = dsp.peaks(dsp.noise(n, seed + 3) * (rng.random(n) > 0.995), [(2600, 10, 1), (4100, 12, 0.6)])
    rattle *= np.exp(-t * (10 if heavy else 25))
    x = dsp.normalize_peak(thump, -2) + dsp.normalize_peak(clunk, -7 if heavy else -5) + dsp.normalize_peak(rattle, -18)
    return dsp.fade(dsp.normalize_peak(x, -1.0), 0.0005, 0.05)


def splash(seed):
    """Car into water: a heavy whoosh and spray, then bubbles."""
    rng = np.random.default_rng(seed)
    dur = 1.6
    n = int(dur * R)
    t = _t(dur)
    whoosh = dsp.lowpass(dsp.noise(n, seed, "pink"), 2500, 2) * (np.clip(t / 0.02, 0, 1) * np.exp(-t * 3.5))
    spray = dsp.bandpass(dsp.noise(n, seed + 1), 2000, 9000) * np.clip(t / 0.03, 0, 1) * np.exp(-t * 4.0)
    thump = np.sin(2 * np.pi * 45 * t) * np.exp(-t * 9)
    bubbles = np.zeros(n)
    for _ in range(70):
        start = rng.uniform(0.1, 1.3)
        f = rng.uniform(250, 1300)
        d = rng.uniform(0.02, 0.07)
        i0 = int(start * R)
        m = int(d * R)
        if i0 + m >= n:
            continue
        tt = np.arange(m) / R
        bubbles[i0:i0 + m] += np.sin(2 * np.pi * f * tt * (1 + 3 * tt)) * np.exp(-tt * 60) * rng.uniform(0.2, 1.0)
    bubbles *= np.exp(-t * 1.5)
    x = dsp.normalize_peak(whoosh, -3) + dsp.normalize_peak(spray, -8) + dsp.normalize_peak(thump, -6) + dsp.normalize_peak(bubbles, -14)
    return dsp.fade(dsp.normalize_peak(x, -1.0), 0.001, 0.3)


def shift_clunk(seed=101):
    """A gear change: two quick mechanical clicks and a soft thud."""
    dur = 0.16
    n = int(dur * R)
    t = _t(dur)
    x = np.zeros(n)
    for k, (at, f) in enumerate(((0.0, 1900), (0.045, 1400))):
        i0 = int(at * R)
        m = n - i0
        tt = np.arange(m) / R
        x[i0:] += dsp.peaks(dsp.noise(m, seed + k), [(f, 6, 1.0), (f * 2.3, 8, 0.5)]) * np.exp(-tt * 140)
    x += np.sin(2 * np.pi * 95 * t) * np.exp(-t * 40) * 0.6
    return dsp.fade(dsp.normalize_peak(x, -1.0), 0.0005, 0.02)


# --------------------------------------------------------------- fuelling --
# The fuel pumps and chargers (FuelPump). Mid-range on purpose: the Steam
# Deck's small speakers lose everything under ~300 Hz.

def nozzle_click(seed=701):
    """A fuel nozzle clicking into a filler (or out of its holster; the
    charging plug plays it pitched): a bright metal click and a short hollow
    knock."""
    dur = 0.2
    n = int(dur * R)
    t = _t(dur)
    click = dsp.peaks(dsp.noise(n, seed), [(3200, 8.0, 1.0), (5200, 10.0, 0.6)]) * np.exp(-t * 260)
    knock = np.sin(2 * np.pi * 520 * t) * np.exp(-t * 45) + 0.5 * np.sin(2 * np.pi * 1240 * t) * np.exp(-t * 70)
    x = dsp.normalize_peak(click, -3) + dsp.normalize_peak(knock, -6)
    return dsp.fade(dsp.normalize_peak(x, -1.0), 0.0005, 0.03)


def fill_ding():
    """The pump's "full" ding: two soft bell notes going up (E6, A6)."""
    s = 1.3
    n = int(s * R)
    t = _t(s)
    x = np.zeros(n, dtype=np.float32)
    for f, at, amp in ((1318.5, 0.0, 1.0), (1760.0, 0.16, 0.85)):
        tt = np.maximum(t - at, 0.0)
        env = np.where(t >= at, np.minimum(tt / 0.004, 1.0) * np.exp(-tt / 0.42), 0.0)
        tone = np.sin(2 * np.pi * f * tt) + 0.3 * np.sin(2 * np.pi * 2 * f * tt) * np.exp(-tt * 6) \
            + 0.1 * np.sin(2 * np.pi * 2.4 * f * tt) * np.exp(-tt * 9)
        x += (amp * env * tone).astype(np.float32)
    return dsp.fade(dsp.normalize_peak(x, -2.0), 0.001, 0.2)


def fuel_flow(seconds=3.0, seed=711):
    """Fuel running into a tank (loop): a liquid rush (band-limited noise
    with a slow wobble) and bubbles gurgling up the filler neck. The noise is
    filtered circularly and the bubbles wrap round, so it loops seamlessly."""
    n = int(seconds * R)
    rush = dsp.bandpass(dsp.noise(n, seed, "pink"), 350, 2600, 2)
    rush = rush * (1.0 + 0.2 * _lfo(seconds, 3) + 0.1 * _lfo(seconds, 7, 1.3))
    rng = np.random.default_rng(seed + 1)
    bubbles = np.zeros(n)
    for _ in range(int(seconds * 22)):
        start = rng.uniform(0.0, seconds)
        f = rng.uniform(380.0, 1100.0)
        d = rng.uniform(0.03, 0.08)
        m = int(d * R)
        tt = np.arange(m) / R
        b = np.sin(2 * np.pi * f * tt * (1.0 + 2.5 * tt / d)) * np.sin(np.pi * tt / d) ** 2 * rng.uniform(0.3, 1.0)
        idx = (int(start * R) + np.arange(m)) % n
        bubbles[idx] += b
    x = dsp.normalize_rms(rush, -20) + dsp.normalize_rms(bubbles.astype(np.float32), -22)
    return dsp.normalize_rms(x, -18.0)


def charger_hum(seconds=2.0, seed=721):
    """An EV charger at work (loop): a soft electronic hum, a faint high
    whine from the power electronics and its cooling fan."""
    n = int(seconds * R)
    hum = _loop_sine(330, seconds) + 0.5 * _loop_sine(660, seconds, 0.4) + 0.25 * _loop_sine(990, seconds, 1.0)
    hum = hum * (0.85 + 0.15 * _lfo(seconds, 2))
    whine = _loop_sine(4200, seconds) * (0.7 + 0.3 * _lfo(seconds, 3, 0.5))
    fan = dsp.bandpass(dsp.noise(n, seed, "pink"), 400, 3000, 2)
    x = dsp.normalize_rms(hum, -22) + dsp.normalize_rms(whine, -40) + dsp.normalize_rms(fan, -30)
    return dsp.normalize_rms(x, -18.0)

