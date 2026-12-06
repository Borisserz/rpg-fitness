#!/usr/bin/env python3
"""Helper for generating seamless 9:16 ambient video loops from RPG backgrounds via Veo 3 Image-to-Video (each::labs).

Requires `EACHLABS_API_KEY` and public/presigned `image_url` for each artwork asset in `Assets.xcassets`.
Output `.mp4` files named `bg_<biome>_loop.mp4` placed in the app bundle are automatically played
by `AnimatedBackgroundView.swift` via `AVPlayerLooper` (muted, battery-aware).
"""

import json
import os
import sys
import urllib.request

PROMPTS = {
    "bg_tavern": {
        "prompt": "Locked static tripod camera, subtle realistic fantasy tavern ambience: roaring orange fireplace flames flickering naturally, steam gently rising from ale mugs and iron cauldron, bearded warrior slowly lifting mug in a warm toast, old wizard subtly nodding over map, warm glowing wall torches and floating embers, seamless calm loop.",
        "aspect_ratio": "9:16",
    },
    "bg_training_ruins": {
        "prompt": "Locked static tripod camera, serene magical forest ruins ambience: crystal waterfall cascading smoothly into shimmering turquoise pool with concentric ripples and fine mist, fern leaves and hanging moss vines swaying calmly in a gentle breeze, volumetric golden sunlight shafts slowly drifting, glowing floor runes softly pulsing, seamless calm loop.",
        "aspect_ratio": "9:16",
    },
    "bg_arena": {
        "prompt": "Locked static tripod camera, epic medieval coliseum sunset ambience: real turbulent golden flames flickering inside foreground stone braziers and wall torches without moving the masonry, battle banners whipping calmly in the warm wind, distant gladiators shifting stance in combat stance with faint golden sand dust drifting, slow birds high in sunset clouds, seamless calm loop.",
        "aspect_ratio": "9:16",
    },
    "bg_clan_hall": {
        "prompt": "Locked static tripod camera, royal medieval guild hall ambience: colorful stained glass light rays drifting imperceptibly, glowing blue runes pulsing softly on stone columns, table candelabra flames and wall torches flickering realistically, subtle dust motes floating in golden light, knights standing guard with calm natural breathing, seamless calm loop.",
        "aspect_ratio": "9:16",
    },
    "bg_shop": {
        "prompt": "Locked static tripod camera, cozy fantasy armory and forge ambience: blacksmith raising hammer and striking glowing metal on anvil with realistic bright sparks bouncing on wooden floor, forge fire blazing warmly inside brick hearth, enchanting blue and golden armor sets shimmering subtly, adventurer and merchant breathing calmly, seamless calm loop.",
        "aspect_ratio": "9:16",
    },
    "rpg_bg_wilderness": {
        "prompt": "Locked static tripod camera, atmospheric midnight mountain wilderness ambience: two-tone emerald and indigo aurora borealis curtains undulating majestically across starry sky, distant cliff waterfall flowing smoothly with soft mist, warm lanterns glowing on mountain path, cold mist and sparse leaves drifting gently in night wind, seamless calm loop.",
        "aspect_ratio": "9:16",
    },
}


def build_payload(biome: str, image_url: str) -> dict:
    cfg = PROMPTS[biome]
    return {
        "model": "veo-3-image-to-video",
        "version": "0.0.1",
        "input": {
            "image_url": image_url,
            "prompt": cfg["prompt"],
            "aspect_ratio": cfg["aspect_ratio"],
            "resolution": "1080p",
            "generate_audio": False,
        },
    }


def main() -> int:
    if len(sys.argv) < 3:
        print("Usage: generate_veo3_loops.py <biome> <public_image_url> [--submit]")
        print("Available biomes:", ", ".join(PROMPTS.keys()))
        return 1

    biome, image_url = sys.argv[1], sys.argv[2]
    if biome not in PROMPTS:
        print(f"Unknown biome '{biome}'. Valid: {', '.join(PROMPTS.keys())}")
        return 1

    payload = build_payload(biome, image_url)
    if "--submit" not in sys.argv:
        print(json.dumps(payload, indent=2))
        return 0

    api_key = os.environ.get("EACHLABS_API_KEY", "").strip()
    if not api_key:
        print("Error: EACHLABS_API_KEY is not set.")
        return 2

    req = urllib.request.Request(
        "https://api.eachlabs.ai/v1/prediction",
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json", "X-API-Key": api_key},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        print(resp.read().decode("utf-8"))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
