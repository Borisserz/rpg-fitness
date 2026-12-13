#!/usr/bin/env python3
"""
Generate cinematic RPG sound effects via ElevenLabs Sound Generation API (Free Tier friendly).

Reads ELEVENLABS_API_KEY from environment or .env in repo root.
Outputs raw MP3 files to assets/audio_raw/<id>.mp3 without modifying existing files unless --force is passed.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import urllib.error
import urllib.request
from dataclasses import dataclass
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
RAW_DIR = REPO_ROOT / "assets" / "audio_raw"
ENV_FILES = [REPO_ROOT / ".env", REPO_ROOT / ".env.local"]
ENDPOINT = "https://api.elevenlabs.io/v1/sound-generation"


@dataclass(frozen=True)
class SFXPrompt:
    cue_id: str
    group: str
    duration_seconds: float
    prompt_influence: float
    prompt: str

    @property
    def estimated_credits(self) -> int:
        # ElevenLabs bills ~40 credits/sec on explicit durations, with ~200 credit floor on short SFX.
        return max(200, int(round(self.duration_seconds * 40)))


CATALOG: tuple[SFXPrompt, ...] = (
    # Bosses (18)
    SFXPrompt("boss_dragon_intro", "bosses", 2.4, 0.45, "Deep cinematic dragon roar with fiery breath rumble, ancient wyrm awakening in a stone cavern, dark fantasy RPG, no music"),
    SFXPrompt("boss_dragon_telegraph", "bosses", 1.1, 0.45, "Sharp aggressive dragon snarl and throat growl before fire strike, punchy dark fantasy sound effect, no music"),
    SFXPrompt("boss_dragon_death", "bosses", 2.5, 0.45, "Massive dying dragon screech fading into heavy ground collapse and dissipating embers, cinematic RPG, no music"),
    SFXPrompt("boss_colossus_intro", "bosses", 2.4, 0.45, "Gargantuan stone and iron golem awakening, tectonic grinding boulders and deep sub-bass rumble, cinematic RPG, no music"),
    SFXPrompt("boss_colossus_telegraph", "bosses", 1.1, 0.45, "Heavy metallic stone colossus grunt and hydraulic slam wind-up, dark fantasy sound effect, no music"),
    SFXPrompt("boss_colossus_death", "bosses", 2.5, 0.45, "Giant stone golem shattering and crumbling into heavy falling rocks with deep bass drop, no music"),
    SFXPrompt("boss_brute_intro", "bosses", 2.2, 0.45, "Ferocious giant orc warlord battle roar, guttural beastly bellow in an arena, dark fantasy RPG, no music"),
    SFXPrompt("boss_brute_telegraph", "bosses", 1.0, 0.45, "Short savage orc brute grunt and snort before heavy club swing, crisp sound effect, no music"),
    SFXPrompt("boss_brute_death", "bosses", 2.2, 0.45, "Defeated monstrous orc warlord groan collapsing heavily to the floor, cinematic RPG, no music"),
    SFXPrompt("boss_vampire_undead_intro", "bosses", 2.3, 0.45, "Sinister vampire lord hissing shriek layered with ghostly cathedral reverb, dark gothic fantasy, no music"),
    SFXPrompt("boss_vampire_undead_telegraph", "bosses", 1.0, 0.45, "Quick venomous vampire hiss and sharp dark wind slash cue, crisp sound effect, no music"),
    SFXPrompt("boss_vampire_undead_death", "bosses", 2.4, 0.45, "Wraithlike vampire lord screech dissolving into swirling ash and eerie whisper, dark fantasy, no music"),
    SFXPrompt("boss_abyssal_void_intro", "bosses", 2.5, 0.45, "Cosmic eldritch void monster bellow, distorted reverse sub-bass and dimensional tear, dark sci-fi fantasy, no music"),
    SFXPrompt("boss_abyssal_void_telegraph", "bosses", 1.1, 0.45, "Warped abyssal void pulse and eerie alien screech before cosmic strike, punchy sound effect, no music"),
    SFXPrompt("boss_abyssal_void_death", "bosses", 2.5, 0.45, "Cosmic void titan imploding with deep gravity suction and echoing spectral roar, no music"),
    SFXPrompt("boss_leviathan_intro", "bosses", 2.4, 0.45, "Deep oceanic sea monster leviathan roar with distant thunder crack and surging water, dark fantasy, no music"),
    SFXPrompt("boss_leviathan_telegraph", "bosses", 1.1, 0.45, "Resonant underwater beast growl charged with electric storm crackle, crisp sound effect, no music"),
    SFXPrompt("boss_leviathan_death", "bosses", 2.4, 0.45, "Colossal storm leviathan bellow fading into rushing waves and dissipating thunder, no music"),
    # Loot Chest (5)
    SFXPrompt("chest_drop_slam", "chest", 1.2, 0.50, "Heavy iron-bound wooden treasure chest slamming onto a stone tavern floor with a resonant thud, cinematic foley, no music"),
    SFXPrompt("chest_tap_crack", "chest", 1.0, 0.50, "Heavy metal padlock snapping and wood splintering with a brief magical sparkle leak, crisp game foley, no music"),
    SFXPrompt("chest_charge_riser", "chest", 0.8, 0.50, "Short intense magical energy build-up riser with trembling wood and metallic rattle, 0.8 seconds, no music"),
    SFXPrompt("chest_burst_open", "chest", 1.5, 0.50, "Explosive treasure chest lid bursting open with golden shimmer burst and heavy iron latch fly-off, cinematic, no music"),
    SFXPrompt("chest_reveal_epic", "chest", 2.6, 0.45, "Triumphant cinematic fantasy brass and celestial harp chord burst for legendary loot reveal, crisp ending"),
    # Hero Moments (3)
    SFXPrompt("victory_fanfare", "hero", 2.8, 0.45, "Short heroic cinematic brass horn and war drum victory fanfare stinger, triumphant fantasy RPG, clean ending"),
    SFXPrompt("level_up_fanfare", "hero", 2.2, 0.45, "Uplifting radiant fantasy level up chime with warm orchestral swell and crystalline sparkle, short stinger"),
    SFXPrompt("duel_challenge_horn", "hero", 2.0, 0.50, "Deep medieval war horn single call announcing a duel challenge in an arena, reverberant, no music"),
    # Biome Ambiences (5)
    SFXPrompt("amb_tavern", "ambience", 12.0, 0.40, "Warm cozy medieval tavern fireplace crackling gently with very subtle distant wood creaks, seamless ambient soundscape, no music"),
    SFXPrompt("amb_training_ruins", "ambience", 12.0, 0.40, "Soft wind blowing across ancient moss stone ruins with subtle mystical air resonance, seamless ambient soundscape, no music"),
    SFXPrompt("amb_arena", "ambience", 12.0, 0.40, "Night colosseum wind with very distant low torch flicker and subtle tense crowd murmur, seamless ambient soundscape, no music"),
    SFXPrompt("amb_clan_hall", "ambience", 12.0, 0.40, "Grand stone guild hall room tone with gentle wall torch flame and soft cathedral air reverb, seamless ambient soundscape, no music"),
    SFXPrompt("amb_mountain", "ambience", 12.0, 0.40, "High mountain peak dark storm wind with very distant low thunder rumble, seamless ambient soundscape, no music"),
)


def load_api_key() -> str | None:
    if env_val := os.environ.get("ELEVENLABS_API_KEY"):
        return env_val.strip()
    for env_path in ENV_FILES:
        if not env_path.exists():
            continue
        for raw_line in env_path.read_text(encoding="utf-8").splitlines():
            line = raw_line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            k, v = line.split("=", 1)
            if k.strip() == "ELEVENLABS_API_KEY":
                return v.strip().strip('"').strip("'")
    return None


def generate_clip(item: SFXPrompt, api_key: str, out_path: Path) -> None:
    payload = json.dumps(
        {
            "text": item.prompt,
            "duration_seconds": item.duration_seconds,
            "prompt_influence": item.prompt_influence,
        }
    ).encode("utf-8")

    req = urllib.request.Request(
        ENDPOINT,
        data=payload,
        method="POST",
        headers={
            "xi-api-key": api_key,
            "Content-Type": "application/json",
            "Accept": "audio/mpeg",
        },
    )

    with urllib.request.urlopen(req, timeout=150) as resp:
        audio_bytes = resp.read()
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(audio_bytes)


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate FitRPG SFX via ElevenLabs API.")
    parser.add_argument("--list", action="store_true", help="List catalog and estimated credit usage without calling API.")
    parser.add_argument("--group", choices=("bosses", "chest", "hero", "ambience", "all"), default="all")
    parser.add_argument("--only", help="Generate a single cue ID.")
    parser.add_argument("--force", action="store_true", help="Overwrite existing raw files.")
    parser.add_argument("--dry-run", action="store_true", help="Print what would be generated without calling API.")
    args = parser.parse_args()

    selected = [
        item
        for item in CATALOG
        if (args.group == "all" or item.group == args.group)
        and (args.only is None or item.cue_id == args.only)
    ]

    if not selected:
        print(f"No matching cues for group={args.group!r}, only={args.only!r}", file=sys.stderr)
        return 1

    total_credits = sum(item.estimated_credits for item in selected)

    if args.list or args.dry_run:
        print(f"ElevenLabs SFX Catalog ({len(selected)} cues, est. <= {total_credits} credits / 10,000 Free Tier):")
        for item in selected:
            exists = (RAW_DIR / f"{item.cue_id}.mp3").exists()
            status = "EXISTS" if exists else "PENDING"
            print(f"  - {item.cue_id:<32} [{item.group:<8}] {item.duration_seconds:4.1f}s  ~{item.estimated_credits:3d} cr  ({status})")
        return 0

    api_key = load_api_key()
    if not api_key:
        print("ELEVENLABS_API_KEY not found in environment or .env/.env.local.", file=sys.stderr)
        return 2

    print(f"Estimated max credits for selection: {total_credits}")
    RAW_DIR.mkdir(parents=True, exist_ok=True)

    generated = 0
    skipped = 0
    for item in selected:
        out_path = RAW_DIR / f"{item.cue_id}.mp3"
        if out_path.exists() and not args.force:
            print(f"[SKIP] {item.cue_id} (already exists)")
            skipped += 1
            continue
        print(f"[GEN ] {item.cue_id} ({item.duration_seconds}s)...", flush=True)
        try:
            generate_clip(item, api_key, out_path)
            generated += 1
            print(f"[OK  ] -> {out_path.relative_to(REPO_ROOT)} ({out_path.stat().st_size} bytes)")
        except urllib.error.HTTPError as exc:
            body = exc.read().decode("utf-8", errors="replace")
            print(f"[ERR ] {item.cue_id}: HTTP {exc.code} {body}", file=sys.stderr)
            return 1
        except Exception as exc:  # noqa: BLE001
            print(f"[ERR ] {item.cue_id}: {exc}", file=sys.stderr)
            return 1

    print(f"Done. Generated={generated}, Skipped={skipped}. Next: python3 scripts/master_audio.py --verify")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
