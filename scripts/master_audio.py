#!/usr/bin/env python3
"""
Synthesize cinematic DSP starter audio assets and master all raw/AI assets into iOS AAC (.m4a).

Priority per cue ID:
  1. assets/audio_raw/<id>.{wav,mp3,m4a,flac}  (e.g. ElevenLabs SFX)
  2. assets/audio_raw_synth/<id>.wav           (locally synthesized cinematic DSP)

Mastering targets (ITU-R BS.1770 / EBU R128):
  - One-shots: trim silence -> loudnorm I=-18 TP=-1 LRA=11 -> AAC 96 kbps 44.1 kHz stereo .m4a
  - Ambiences (`amb_*`): 1.5s equal-power loop splice -> loudnorm I=-24 TP=-1.5 LRA=9 -> AAC 64 kbps 44.1 kHz .m4a
"""

from __future__ import annotations

import argparse
import hashlib
import shutil
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

REPO_ROOT = Path(__file__).resolve().parent.parent
RAW_AI_DIR = REPO_ROOT / "assets" / "audio_raw"
RAW_SYNTH_DIR = REPO_ROOT / "assets" / "audio_raw_synth"
OUT_AUDIO_DIR = REPO_ROOT / "rpg-tracker" / "rpg-tracker" / "Resources" / "Audio"

SR = 44100
RAW_EXTS = (".wav", ".mp3", ".m4a", ".flac")

BOSS_ARCHETYPES = (
    "dragon",
    "colossus",
    "brute",
    "vampire_undead",
    "abyssal_void",
    "leviathan",
)

AMBIENCE_CUES = (
    "amb_tavern",
    "amb_training_ruins",
    "amb_arena",
    "amb_clan_hall",
    "amb_mountain",
)


def resolve_tool(name: str) -> str:
    if found := shutil.which(name):
        return found
    hb = Path(f"/opt/homebrew/bin/{name}")
    if hb.exists():
        return str(hb)
    raise RuntimeError(f"Required tool {name!r} not found in PATH or /opt/homebrew/bin")


def deterministic_rng(seed_name: str) -> np.random.Generator:
    digest = hashlib.sha256(seed_name.encode("utf-8")).digest()
    seed = int.from_bytes(digest[:8], "little")
    return np.random.default_rng(seed)


def write_stereo_wav(path: Path, left: np.ndarray, right: np.ndarray | None = None) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if right is None:
        right = left
    l_clamped = np.clip(left, -1.0, 1.0)
    r_clamped = np.clip(right, -1.0, 1.0)
    peak = max(float(np.max(np.abs(l_clamped))), float(np.max(np.abs(r_clamped))), 1e-6)
    if peak > 0.92:
        scale = 0.92 / peak
        l_clamped *= scale
        r_clamped *= scale
    stereo = np.column_stack((l_clamped, r_clamped))
    pcm = (stereo * 32767.0).astype(np.int16)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


def t_axis(seconds: float) -> np.ndarray:
    return np.linspace(0.0, seconds, int(SR * seconds), endpoint=False, dtype=np.float64)


def env_ad(n: int, attack_s: float, decay_s: float | None = None) -> np.ndarray:
    a_n = max(1, int(attack_s * SR))
    a_n = min(a_n, n)
    env = np.ones(n, dtype=np.float64)
    env[:a_n] = np.linspace(0.0, 1.0, a_n)
    if decay_s is None:
        rem = n - a_n
        if rem > 0:
            env[a_n:] = np.exp(-5.0 * np.linspace(0.0, 1.0, rem))
    else:
        d_n = min(n - a_n, max(1, int(decay_s * SR)))
        if d_n > 0:
            env[a_n:a_n + d_n] = np.exp(-5.0 * np.linspace(0.0, 1.0, d_n))
            if a_n + d_n < n:
                env[a_n + d_n:] = 0.0
    return env


def biquad_lowpass(signal: np.ndarray, cutoff_hz: float, q: float = 0.707) -> np.ndarray:
    # Fast FFT brickwall/smooth lowpass for clean offline synthesis
    freqs = np.fft.rfftfreq(len(signal), 1.0 / SR)
    spec = np.fft.rfft(signal)
    response = 1.0 / np.sqrt(1.0 + (freqs / max(20.0, cutoff_hz)) ** (4.0 * max(0.5, q)))
    return np.fft.irfft(spec * response, n=len(signal))


def biquad_bandpass(signal: np.ndarray, low_hz: float, high_hz: float) -> np.ndarray:
    freqs = np.fft.rfftfreq(len(signal), 1.0 / SR)
    spec = np.fft.rfft(signal)
    hp = (freqs / max(20.0, low_hz)) ** 2 / (1.0 + (freqs / max(20.0, low_hz)) ** 2)
    lp = 1.0 / (1.0 + (freqs / max(low_hz + 10.0, high_hz)) ** 4)
    return np.fft.irfft(spec * hp * lp, n=len(signal))


def simple_reverb(signal: np.ndarray, decay: float = 0.42, wet: float = 0.25) -> tuple[np.ndarray, np.ndarray]:
    delays_l = [int(0.023 * SR), int(0.037 * SR), int(0.053 * SR), int(0.079 * SR)]
    delays_r = [int(0.029 * SR), int(0.041 * SR), int(0.061 * SR), int(0.083 * SR)]
    tail_pad = int(0.25 * SR)
    dry = np.pad(signal, (0, tail_pad))
    l_wet = np.zeros_like(dry)
    r_wet = np.zeros_like(dry)
    for idx, d in enumerate(delays_l):
        gain = (decay ** (idx + 1)) * 0.45
        l_wet[d:d + len(signal)] += signal * gain
    for idx, d in enumerate(delays_r):
        gain = (decay ** (idx + 1)) * 0.45
        r_wet[d:d + len(signal)] += signal * gain
    l_wet = biquad_lowpass(l_wet, 4200.0)
    r_wet = biquad_lowpass(r_wet, 4200.0)
    return dry * (1.0 - wet) + l_wet * wet, dry * (1.0 - wet) + r_wet * wet


def place(buf: np.ndarray, sig: np.ndarray, offset_s: float, gain: float = 1.0) -> None:
    idx = max(0, int(offset_s * SR))
    end = min(len(buf), idx + len(sig))
    if end > idx:
        buf[idx:end] += sig[:end - idx] * gain


def synth_chime_chord(freqs: list[float], dur_s: float, stagger_s: float = 0.045, shimmer: bool = True) -> tuple[np.ndarray, np.ndarray]:
    total = dur_s + len(freqs) * stagger_s + 0.3
    l_buf = np.zeros(int(total * SR), dtype=np.float64)
    r_buf = np.zeros(int(total * SR), dtype=np.float64)
    for i, f in enumerate(freqs):
        note_dur = dur_s
        t = t_axis(note_dur)
        tone = (
            0.58 * np.sin(2 * np.pi * f * t)
            + 0.24 * np.sin(2 * np.pi * f * 2.0 * t) * np.exp(-3.0 * t)
            + 0.12 * np.sin(2 * np.pi * f * 3.0 * t) * np.exp(-5.0 * t)
        )
        if shimmer:
            tone += 0.08 * np.sin(2 * np.pi * f * 1.004 * t)
        tone *= env_ad(len(t), 0.008)
        pan = 0.35 + 0.3 * (i / max(1, len(freqs) - 1))
        place(l_buf, tone, i * stagger_s, gain=(1.0 - pan) * 0.9)
        place(r_buf, tone, i * stagger_s, gain=pan * 0.9)
    l_rev, _ = simple_reverb(l_buf, decay=0.45, wet=0.28)
    _, r_rev = simple_reverb(r_buf, decay=0.45, wet=0.28)
    return l_rev, r_rev


def synth_boss_voice(archetype: str, cue: str) -> tuple[np.ndarray, np.ndarray]:
    rng = deterministic_rng(f"{archetype}_{cue}")
    dur_map = {"intro": 2.1, "telegraph": 0.95, "enrage": 2.3, "death": 2.3}
    dur = dur_map[cue]
    t = t_axis(dur)

    base_freq_map = {
        "dragon": 74.0,
        "colossus": 52.0,
        "brute": 88.0,
        "vampire_undead": 122.0,
        "abyssal_void": 46.0,
        "leviathan": 58.0,
    }
    f0 = base_freq_map[archetype]

    if cue == "intro":
        pitch_curve = f0 * (1.18 - 0.32 * (t / dur))
        attack = 0.14
    elif cue == "telegraph":
        pitch_curve = f0 * (0.95 + 0.35 * (t / dur))
        attack = 0.05
    elif cue == "enrage":
        pitch_curve = f0 * (1.28 + 0.18 * np.sin(2 * np.pi * 3.2 * t) - 0.15 * (t / dur))
        attack = 0.06
    else:  # death
        pitch_curve = f0 * (1.10 * np.exp(-0.95 * (t / dur)))
        attack = 0.08

    phase = 2.0 * np.pi * np.cumsum(pitch_curve) / SR
    # Growl AM + harmonics + breath/gravel noise
    growl_rate = 26.0 if archetype != "colossus" else 17.0
    growl = 0.65 + 0.35 * np.sin(2 * np.pi * growl_rate * t + 0.4 * np.sin(2 * np.pi * 6.0 * t))

    body = (
        0.55 * np.tanh(2.1 * np.sin(phase))
        + 0.30 * np.sin(2.0 * phase + 0.3 * np.sin(3.0 * phase))
        + 0.22 * np.sin(0.5 * phase)
    ) * growl

    raw_noise = rng.normal(0.0, 1.0, len(t))
    if archetype == "dragon":
        breath = biquad_bandpass(raw_noise, 240.0, 2600.0) * 0.55
    elif archetype == "colossus":
        breath = biquad_bandpass(raw_noise, 80.0, 900.0) * 0.65
    elif archetype == "vampire_undead":
        breath = biquad_bandpass(raw_noise, 900.0, 5200.0) * 0.55
    elif archetype == "abyssal_void":
        breath = biquad_bandpass(raw_noise, 140.0, 1900.0) * 0.60
        body = np.tanh(body * 2.6) * 0.7 + 0.25 * np.sin(phase * 1.49)
    elif archetype == "leviathan":
        breath = biquad_bandpass(raw_noise, 110.0, 1400.0) * 0.60
    else:
        breath = biquad_bandpass(raw_noise, 200.0, 2100.0) * 0.50

    if cue == "enrage":
        body = np.tanh(body * 2.5)

    sig = (body + breath) * env_ad(len(t), attack)
    sig = biquad_lowpass(sig, 4800.0)
    return simple_reverb(sig, decay=0.48, wet=0.32)


def synth_ambience(cue_id: str) -> tuple[np.ndarray, np.ndarray]:
    rng = deterministic_rng(cue_id)
    dur = 12.0
    t = t_axis(dur)
    n = len(t)

    n_l = rng.normal(0.0, 1.0, n)
    n_r = rng.normal(0.0, 1.0, n)

    if cue_id == "amb_tavern":
        # Warm low room tone + gentle crackle pops
        base_l = biquad_lowpass(n_l, 260.0) * 0.35
        base_r = biquad_lowpass(n_r, 260.0) * 0.35
        for _ in range(95):
            pos = int(rng.integers(0, n - int(0.03 * SR)))
            crackle_len = int(0.014 * SR)
            c = rng.normal(0.0, 1.0, crackle_len) * np.exp(-9.0 * np.linspace(0, 1, crackle_len))
            c = biquad_bandpass(c, 1200.0, 5500.0) * float(rng.uniform(0.08, 0.25))
            if rng.random() < 0.5:
                base_l[pos:pos + crackle_len] += c
            else:
                base_r[pos:pos + crackle_len] += c
    elif cue_id == "amb_training_ruins":
        swell = 0.55 + 0.45 * np.sin(2 * np.pi * (1.0 / 6.0) * t)
        base_l = biquad_bandpass(n_l, 180.0, 820.0) * 0.45 * swell
        base_r = biquad_bandpass(n_r, 180.0, 820.0) * 0.45 * np.roll(swell, SR * 2)
        drone = 0.04 * np.sin(2 * np.pi * 110.0 * t) + 0.03 * np.sin(2 * np.pi * 165.0 * t)
        base_l += drone
        base_r += drone
    elif cue_id == "amb_arena":
        swell = 0.65 + 0.35 * np.sin(2 * np.pi * (1.0 / 4.0) * t)
        base_l = biquad_bandpass(n_l, 90.0, 520.0) * 0.48 * swell
        base_r = biquad_bandpass(n_r, 90.0, 520.0) * 0.48 * swell
        drone = 0.06 * np.sin(2 * np.pi * 65.4 * t) + 0.03 * np.sin(2 * np.pi * 98.0 * t)
        base_l += drone
        base_r += drone
    elif cue_id == "amb_clan_hall":
        base_l = biquad_bandpass(n_l, 100.0, 440.0) * 0.35
        base_r = biquad_bandpass(n_r, 100.0, 440.0) * 0.35
        drone = 0.05 * np.sin(2 * np.pi * 82.4 * t) + 0.04 * np.sin(2 * np.pi * 123.5 * t)
        base_l += drone
        base_r += drone
    else:  # amb_mountain
        gust = 0.5 + 0.5 * np.sin(2 * np.pi * (1.0 / 6.0) * t + 0.5)
        base_l = biquad_bandpass(n_l, 70.0, 680.0) * 0.55 * gust
        base_r = biquad_bandpass(n_r, 70.0, 680.0) * 0.55 * np.roll(gust, SR * 3)
        sub = 0.07 * np.sin(2 * np.pi * 49.0 * t)
        base_l += sub
        base_r += sub

    return base_l, base_r


def synth_all_starter_wavs() -> list[str]:
    RAW_SYNTH_DIR.mkdir(parents=True, exist_ok=True)
    generated_ids: list[str] = []

    def save(cue_id: str, lr: tuple[np.ndarray, np.ndarray] | np.ndarray) -> None:
        if isinstance(lr, tuple):
            l, r = lr
        else:
            l, r = lr, lr
        write_stereo_wav(RAW_SYNTH_DIR / f"{cue_id}.wav", l, r)
        generated_ids.append(cue_id)

    # 1. Boss Voices (6 archetypes x 4 cues = 24)
    for arch in BOSS_ARCHETYPES:
        for cue in ("intro", "telegraph", "enrage", "death"):
            save(f"boss_{arch}_{cue}", synth_boss_voice(arch, cue))

    # 2. Loot Chest (8)
    rng = deterministic_rng("chest")
    # chest_drop_slam
    t = t_axis(0.9)
    slam_f = 135.0 * np.exp(-14.0 * t) + 42.0
    slam = np.sin(2 * np.pi * np.cumsum(slam_f) / SR) * np.exp(-6.5 * t)
    wood = biquad_bandpass(rng.normal(0, 1, len(t)), 140, 1400) * np.exp(-18.0 * t) * 0.7
    save("chest_drop_slam", simple_reverb(slam + wood, decay=0.35, wet=0.22))

    # chest_tap_crack
    t = t_axis(0.65)
    crack = biquad_bandpass(rng.normal(0, 1, len(t)), 700, 4800) * np.exp(-22.0 * t)
    metal = np.sin(2 * np.pi * 1480 * t) * np.exp(-18.0 * t) * 0.35
    save("chest_tap_crack", simple_reverb(crack + metal, decay=0.3, wet=0.20))

    # chest_charge_riser
    t = t_axis(0.45)
    riser_f = np.linspace(140.0, 620.0, len(t))
    riser = np.sin(2 * np.pi * np.cumsum(riser_f) / SR) * np.linspace(0.15, 1.0, len(t))
    rattle = biquad_bandpass(rng.normal(0, 1, len(t)), 400, 2800) * (0.3 + 0.7 * (t / 0.45)) * 0.35
    save("chest_charge_riser", riser + rattle)

    # chest_burst_open
    t = t_axis(1.25)
    boom = np.sin(2 * np.pi * np.cumsum(150 * np.exp(-12 * t) + 48) / SR) * np.exp(-4.5 * t)
    shimmer_l, shimmer_r = synth_chime_chord([523.25, 659.25, 783.99, 1046.5], 0.95, stagger_s=0.025)
    n_burst = max(len(boom), len(shimmer_l))
    out_l = np.zeros(n_burst)
    out_r = np.zeros(n_burst)
    place(out_l, boom, 0.0, 0.9)
    place(out_r, boom, 0.0, 0.9)
    place(out_l, shimmer_l, 0.02, 0.75)
    place(out_r, shimmer_r, 0.02, 0.75)
    save("chest_burst_open", (out_l, out_r))

    # chest_card_spin
    t = t_axis(0.75)
    whoosh_f = 350.0 + 900.0 * np.sin(np.pi * (t / 0.75))
    whoosh = biquad_bandpass(rng.normal(0, 1, len(t)), 450, 3200) * np.sin(np.pi * (t / 0.75))
    tone = 0.25 * np.sin(2 * np.pi * np.cumsum(whoosh_f) / SR) * np.sin(np.pi * (t / 0.75))
    save("chest_card_spin", simple_reverb(whoosh + tone, decay=0.35, wet=0.25))

    # chest_reveal_standard / chest_reveal_epic
    save("chest_reveal_standard", synth_chime_chord([440.0, 554.37, 659.25, 880.0], 1.1, stagger_s=0.04))
    save("chest_reveal_epic", synth_chime_chord([293.66, 440.0, 587.33, 739.99, 880.0, 1174.66], 1.7, stagger_s=0.055))

    # cat_presenter_chirp
    t = t_axis(0.45)
    meow_f = 620.0 + 280.0 * np.sin(np.pi * (t / 0.45)) - 140.0 * (t / 0.45)
    meow = (0.7 * np.sin(2 * np.pi * np.cumsum(meow_f) / SR) + 0.25 * np.sin(4 * np.pi * np.cumsum(meow_f) / SR))
    meow *= env_ad(len(t), 0.04)
    save("cat_presenter_chirp", simple_reverb(meow, decay=0.25, wet=0.18))

    # 3. Combat & Match Flow (10)
    save("combat_heal_chime", synth_chime_chord([523.25, 659.25, 783.99, 1046.50], 0.85, stagger_s=0.035))

    t = t_axis(0.45)
    sub = np.sin(2 * np.pi * np.cumsum(160 * np.exp(-16 * t) + 45) / SR) * np.exp(-7.5 * t)
    ring = (np.sin(2 * np.pi * 1320 * t) + 0.6 * np.sin(2 * np.pi * 1980 * t)) * np.exp(-14 * t) * 0.45
    save("combat_crit_layer", simple_reverb(sub + ring, decay=0.3, wet=0.2))

    t = t_axis(0.42)
    crack = biquad_bandpass(rng.normal(0, 1, len(t)), 500, 4200) * np.exp(-16 * t)
    shatter = (np.sin(2 * np.pi * 920 * t) + 0.5 * np.sin(2 * np.pi * 1490 * t)) * np.exp(-15 * t) * 0.4
    save("combat_weakness_crack", simple_reverb(crack + shatter, decay=0.28, wet=0.2))

    save("combat_combo_up", synth_chime_chord([392.0, 587.33, 783.99], 0.55, stagger_s=0.03, shimmer=False))

    t = t_axis(0.35)
    thud = np.sin(2 * np.pi * np.cumsum(125 * np.exp(-20 * t) + 42) / SR) * np.exp(-10 * t)
    clang = biquad_bandpass(rng.normal(0, 1, len(t)), 220, 1400) * np.exp(-16 * t) * 0.55
    save("combat_player_hit", thud + clang)

    t = t_axis(0.70)
    beat1 = np.sin(2 * np.pi * 55 * t) * np.exp(-18 * t)
    beat2 = np.zeros_like(t)
    shift = int(0.19 * SR)
    beat2[shift:] = np.sin(2 * np.pi * 50 * t[:-shift]) * np.exp(-18 * t[:-shift]) * 0.78
    save("combat_low_hp_pulse", biquad_lowpass(beat1 + beat2, 220.0))

    t = t_axis(0.35)
    drum = np.sin(2 * np.pi * np.cumsum(170 * np.exp(-18 * t) + 65) / SR) * np.exp(-11 * t)
    save("countdown_tick", simple_reverb(drum, decay=0.25, wet=0.18))

    t = t_axis(1.0)
    taiko = np.sin(2 * np.pi * np.cumsum(160 * np.exp(-12 * t) + 48) / SR) * np.exp(-5.0 * t)
    horn = (0.5 * np.tanh(1.8 * np.sin(2 * np.pi * 220 * t)) + 0.3 * np.sin(2 * np.pi * 330 * t)) * env_ad(len(t), 0.04) * 0.6
    save("countdown_fight", simple_reverb(taiko + horn, decay=0.45, wet=0.30))

    t = t_axis(1.9)
    bell = (
        0.55 * np.sin(2 * np.pi * 110 * t)
        + 0.30 * np.sin(2 * np.pi * 165 * t)
        + 0.25 * np.sin(2 * np.pi * 261.6 * t)
        + 0.15 * np.sin(2 * np.pi * 392 * t)
    ) * np.exp(-2.1 * t)
    save("combat_defeat_toll", simple_reverb(bell, decay=0.55, wet=0.35))

    t = t_axis(1.6)
    gong = (
        0.55 * np.sin(2 * np.pi * 146.8 * t)
        + 0.35 * np.sin(2 * np.pi * 220.0 * t)
        + 0.25 * np.sin(2 * np.pi * 293.6 * t)
        + 0.15 * np.sin(2 * np.pi * 415.3 * t)
    ) * env_ad(len(t), 0.015)
    save("dungeon_wave_gong", simple_reverb(gong, decay=0.5, wet=0.32))

    # 4. Hero & Launch (8)
    save("victory_fanfare", synth_chime_chord([261.63, 329.63, 392.00, 523.25, 659.25], 1.65, stagger_s=0.075))
    save("level_up_fanfare", synth_chime_chord([392.00, 493.88, 587.33, 783.99, 987.77], 1.45, stagger_s=0.06))

    t = t_axis(1.4)
    horn_sig = (
        0.65 * np.tanh(1.6 * np.sin(2 * np.pi * 146.83 * t))
        + 0.35 * np.sin(2 * np.pi * 293.66 * t)
        + 0.15 * np.sin(2 * np.pi * 440.0 * t)
    ) * env_ad(len(t), 0.12)
    save("duel_challenge_horn", simple_reverb(horn_sig, decay=0.52, wet=0.38))

    save("app_launch_stinger", synth_chime_chord([130.81, 196.00, 261.63, 392.00], 1.15, stagger_s=0.05))

    # Class select (4)
    t = t_axis(0.55)
    twang = np.sin(2 * np.pi * (240 + 40 * np.exp(-8 * t)) * t) * np.exp(-8 * t) * 0.55
    arrow = biquad_bandpass(rng.normal(0, 1, len(t)), 1200, 4800) * np.exp(-10 * t) * 0.65
    save("class_select_archer", simple_reverb(twang + arrow, decay=0.28, wet=0.2))

    save("class_select_mage", synth_chime_chord([440.0, 554.37, 880.0, 1108.73], 0.75, stagger_s=0.03))

    t = t_axis(0.6)
    blade = (np.sin(2 * np.pi * 1860 * t) + 0.7 * np.sin(2 * np.pi * 2790 * t)) * np.exp(-8 * t) * 0.45
    scrape = biquad_bandpass(rng.normal(0, 1, len(t)), 2200, 6200) * np.exp(-11 * t) * 0.5
    save("class_select_swordsman", simple_reverb(blade + scrape, decay=0.35, wet=0.25))

    save("class_select_healer", synth_chime_chord([349.23, 440.0, 523.25, 698.46], 0.9, stagger_s=0.04))

    # 5. UI, Progression & Camera (7)
    t = t_axis(0.055)
    click = np.sin(2 * np.pi * 460 * np.exp(-32 * t) * t) * np.exp(-52 * t) * 0.45
    save("ui_tap", click)

    t = t_axis(0.45)
    lock_a = np.sin(2 * np.pi * 784.0 * t) * env_ad(len(t), 0.005, 0.14) * 0.45
    lock_b = np.sin(2 * np.pi * 1174.66 * t) * env_ad(len(t), 0.005, 0.22) * 0.45
    lock_sig = np.zeros_like(t)
    place(lock_sig, lock_a[: int(0.16 * SR)], 0.0)
    place(lock_sig, lock_b[: int(0.28 * SR)], 0.09)
    save("camera_target_lock", simple_reverb(lock_sig, decay=0.25, wet=0.2))

    t = t_axis(0.28)
    err = (0.6 * np.sin(2 * np.pi * 175 * t) + 0.4 * np.sin(2 * np.pi * 164 * t)) * np.exp(-10 * t)
    save("ui_error_soft", err)

    save("ui_constellation_star", synth_chime_chord([880.0, 1318.5], 0.65, stagger_s=0.02))
    save("ui_shop_coins", synth_chime_chord([1567.98, 2093.00, 2637.02], 0.45, stagger_s=0.055, shimmer=False))

    t = t_axis(0.40)
    clank = (np.sin(2 * np.pi * 480 * t) + 0.6 * np.sin(2 * np.pi * 920 * t)) * np.exp(-14 * t) * 0.55
    clank += biquad_bandpass(rng.normal(0, 1, len(t)), 900, 3800) * np.exp(-22 * t) * 0.4
    save("ui_equip_clank", simple_reverb(clank, decay=0.25, wet=0.18))

    save("ui_quest_claim", synth_chime_chord([587.33, 880.0, 1174.66], 0.75, stagger_s=0.05))

    # 6. 5 Tab Companions (5)
    save("companion_arcane_guide", synth_chime_chord([783.99, 1174.66], 0.40, stagger_s=0.025))
    t = t_axis(0.32)
    rustle = biquad_bandpass(rng.normal(0, 1, len(t)), 550, 2800) * env_ad(len(t), 0.03) * 0.5
    rustle += np.sin(2 * np.pi * 330 * t) * np.exp(-12 * t) * 0.25
    save("companion_forest_sage", rustle)

    t = t_axis(0.30)
    ignis = biquad_bandpass(rng.normal(0, 1, len(t)), 1400, 5600) * np.exp(-15 * t) * 0.5 + np.sin(2 * np.pi * (500 + 300 * t) * t) * np.exp(-14 * t) * 0.35
    save("companion_ignis", ignis)

    t = t_axis(0.28)
    herald = biquad_bandpass(rng.normal(0, 1, len(t)), 300, 1900) * np.exp(-16 * t) * 0.55 + np.sin(2 * np.pi * 240 * t) * np.exp(-20 * t) * 0.4
    save("companion_guild_herald", herald)

    t = t_axis(0.32)
    bloop_f = 340.0 + 480.0 * (t / 0.32)
    save("companion_frost_slime", np.sin(2 * np.pi * np.cumsum(bloop_f) / SR) * env_ad(len(t), 0.02))

    # 7. 5 Biome Ambiences (5)
    for amb in AMBIENCE_CUES:
        save(amb, synth_ambience(amb))

    return generated_ids


def find_source_file(cue_id: str) -> tuple[Path, bool]:
    for ext in RAW_EXTS:
        ai_candidate = RAW_AI_DIR / f"{cue_id}{ext}"
        if ai_candidate.exists():
            return ai_candidate, False
    if cue_id.startswith("boss_") and cue_id.endswith("_enrage"):
        intro_id = cue_id[: -len("_enrage")] + "_intro"
        for ext in RAW_EXTS:
            intro_ai = RAW_AI_DIR / f"{intro_id}{ext}"
            if intro_ai.exists():
                return intro_ai, True
    synth_candidate = RAW_SYNTH_DIR / f"{cue_id}.wav"
    if synth_candidate.exists():
        return synth_candidate, False
    raise FileNotFoundError(f"No raw or synth source found for {cue_id}")


def probe_duration(ffprobe: str, src: Path) -> float:
    probe = subprocess.run(
        [ffprobe, "-v", "error", "-show_entries", "format=duration", "-of", "default=noprint_wrappers=1:nokey=1", str(src)],
        capture_output=True, text=True, check=True
    )
    return float(probe.stdout.strip())


def master_one_shot(ffmpeg: str, ffprobe: str, src: Path, dst: Path, derived_enrage: bool = False) -> None:
    dst.parent.mkdir(parents=True, exist_ok=True)
    dur = probe_duration(ffprobe, src)
    if derived_enrage:
        af = (
            "asetrate=44100*1.07,aresample=44100,bass=g=4:f=90,"
            "silenceremove=start_periods=1:start_duration=0:start_threshold=-55dB,"
            "areverse,"
            "silenceremove=start_periods=1:start_duration=0:start_threshold=-55dB,"
            "areverse,"
            "loudnorm=I=-17:TP=-2:LRA=11,alimiter=limit=0.70:attack=0.1:release=50:level=disabled"
        )
    elif dur < 1.20 and src.parent == RAW_SYNTH_DIR:
        af = (
            "silenceremove=start_periods=1:start_duration=0:start_threshold=-55dB,"
            "areverse,"
            "silenceremove=start_periods=1:start_duration=0:start_threshold=-55dB,"
            "areverse,"
            "volume=-3dB,alimiter=limit=0.70:attack=0.1:release=50:level=disabled"
        )
    else:
        af = (
            "silenceremove=start_periods=1:start_duration=0:start_threshold=-55dB,"
            "areverse,"
            "silenceremove=start_periods=1:start_duration=0:start_threshold=-55dB,"
            "areverse,"
            "loudnorm=I=-18:TP=-2:LRA=11,alimiter=limit=0.70:attack=0.1:release=50:level=disabled"
        )
    cmd = [
        ffmpeg, "-y", "-hide_banner", "-loglevel", "error",
        "-i", str(src),
        "-af", af,
        "-ar", "44100",
        "-ac", "2",
        "-c:a", "aac",
        "-b:a", "96k",
        "-movflags", "+faststart",
        str(dst),
    ]
    subprocess.run(cmd, check=True)


def master_ambience_loop(ffmpeg: str, ffprobe: str, src: Path, dst: Path) -> None:
    dst.parent.mkdir(parents=True, exist_ok=True)
    probe = subprocess.run(
        [ffprobe, "-v", "error", "-show_entries", "format=duration", "-of", "default=noprint_wrappers=1:nokey=1", str(src)],
        capture_output=True, text=True, check=True
    )
    dur = float(probe.stdout.strip())
    if dur > 4.0:
        fade = 1.5
        body = dur - fade
        # Split head (fade) and body, then crossfade tail into head for a seamless loop
        filter_complex = (
            f"[0:a]atrim=0:{fade:.3f},asetpts=PTS-STARTPTS[head];"
            f"[0:a]atrim={fade:.3f}:{dur:.3f},asetpts=PTS-STARTPTS[body];"
            f"[body][head]acrossfade=d={fade:.3f}:c1=qsin:c2=qsin,"
            "loudnorm=I=-24:TP=-1.5:LRA=9,alimiter=limit=0.78:attack=0.1:release=50:level=disabled[out]"
        )
        cmd = [
            ffmpeg, "-y", "-hide_banner", "-loglevel", "error",
            "-i", str(src),
            "-filter_complex", filter_complex,
            "-map", "[out]",
            "-ar", "44100",
            "-ac", "2",
            "-c:a", "aac",
            "-b:a", "64k",
            "-movflags", "+faststart",
            str(dst),
        ]
    else:
        cmd = [
            ffmpeg, "-y", "-hide_banner", "-loglevel", "error",
            "-i", str(src),
            "-af", "loudnorm=I=-24:TP=-1.5:LRA=9,alimiter=limit=0.78:attack=0.1:release=50:level=disabled",
            "-ar", "44100",
            "-ac", "2",
            "-c:a", "aac",
            "-b:a", "64k",
            "-movflags", "+faststart",
            str(dst),
        ]
    subprocess.run(cmd, check=True)


def verify_output(ffprobe: str, cue_ids: list[str]) -> bool:
    total_bytes = 0
    ok = True
    print(f"\nAudio Bundle Verification ({OUT_AUDIO_DIR.relative_to(REPO_ROOT)}):")
    for cue_id in cue_ids:
        m4a = OUT_AUDIO_DIR / f"{cue_id}.m4a"
        if not m4a.exists():
            print(f"  [MISS] {cue_id}.m4a", file=sys.stderr)
            ok = False
            continue
        size = m4a.stat().st_size
        total_bytes += size
        res = subprocess.run(
            [ffprobe, "-v", "error", "-show_entries", "stream=codec_name,sample_rate,channels", "-of", "csv=p=0", str(m4a)],
            capture_output=True, text=True
        )
        if res.returncode != 0 or not res.stdout.strip():
            print(f"  [BAD ] {cue_id}.m4a", file=sys.stderr)
            ok = False
            continue
        has_ai = any((RAW_AI_DIR / f"{cue_id}{e}").exists() for e in RAW_EXTS)
        is_derived = (
            not has_ai
            and cue_id.startswith("boss_")
            and cue_id.endswith("_enrage")
            and any((RAW_AI_DIR / f"{cue_id[:-7]}_intro{e}").exists() for e in RAW_EXTS)
        )
        src_kind = "AI" if has_ai else ("AI-DRV" if is_derived else "DSP")
        print(f"  [OK  ] {cue_id:<30} [{src_kind:<6}] {size / 1024:6.1f} KB  ({res.stdout.strip()})")
    print(f"\nTotal files: {len(cue_ids)}, Total bundle size: {total_bytes / (1024 * 1024):.2f} MB")
    return ok


def main() -> int:
    parser = argparse.ArgumentParser(description="Synthesize starter SFX and master all audio assets to .m4a.")
    parser.add_argument("--verify", action="store_true", help="Verify all output .m4a files with ffprobe and report bundle size.")
    args = parser.parse_args()

    ffmpeg = resolve_tool("ffmpeg")
    ffprobe = resolve_tool("ffprobe")

    cue_ids = synth_all_starter_wavs()
    print(f"Synthesized {len(cue_ids)} starter WAVs in {RAW_SYNTH_DIR.relative_to(REPO_ROOT)}")

    for cue_id in cue_ids:
        src, derived_enrage = find_source_file(cue_id)
        dst = OUT_AUDIO_DIR / f"{cue_id}.m4a"
        if cue_id.startswith("amb_"):
            master_ambience_loop(ffmpeg, ffprobe, src, dst)
        else:
            master_one_shot(ffmpeg, ffprobe, src, dst, derived_enrage=derived_enrage)

    if args.verify:
        if not verify_output(ffprobe, cue_ids):
            return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
