#!/usr/bin/env python3
"""
Digitizes rpg-tracker background artworks into edge-aware, color-calibrated
ASCII matrices (rpg_ascii_backgrounds.json) and optionally renders PNG previews.
"""

from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
from typing import Dict, List, Tuple

from PIL import Image, ImageEnhance, ImageOps

ASSETS_MAP: List[Tuple[str, str]] = [
    ("rpg_bg_wilderness", "rpg_bg_wilderness.imageset/rpg_bg_wilderness.png"),
    ("bg_tavern", "bg_tavern.imageset/bg_tavern.png"),
    ("bg_training_ruins", "bg_training_ruins.imageset/bg_training_ruins.png"),
    ("bg_arena", "bg_arena.imageset/bg_arena.png"),
    ("bg_clan_hall", "bg_clan_hall.imageset/bg_clan_hall.png"),
    ("bg_valley_mountains", "bg_valley_mountains.imageset/bg_valley_mountains.png"),
    ("bg_green_forest", "bg_green_forest.imageset/bg_green_forest.png"),
    ("bg_village", "bg_village.imageset/bg_village.png"),
    ("bg_castle", "bg_castle.imageset/bg_castle.png"),
    ("bg_shop", "bg_shop.imageset/bg_shop.png"),
]

# Ordered from dark void to peak highlight (avoid whitespace clipping by keeping index 0 as space)
LUMA_RAMP = " .,:;-=+*#%@"

# Biome tint anchors to ensure dark areas remain cohesive OLED tones while keeping original artwork colors
BIOME_SHADOW_FLOOR: Dict[str, Tuple[int, int, int]] = {
    "bg_tavern": (18, 13, 10),
    "bg_arena": (18, 10, 12),
    "bg_training_ruins": (10, 18, 14),
    "bg_clan_hall": (15, 13, 22),
    "bg_valley_mountains": (10, 16, 22),
    "bg_green_forest": (10, 18, 13),
    "bg_village": (12, 16, 14),
    "bg_castle": (14, 12, 20),
    "bg_shop": (18, 14, 10),
    "rpg_bg_wilderness": (10, 15, 20),
}


def crop_to_portrait_aspect(img: Image.Image, target_aspect: float = 0.62) -> Image.Image:
    """Center-crops image gently toward portrait framing while keeping focal architecture."""
    w, h = img.size
    current = w / max(1, h)
    if current > target_aspect:
        new_w = max(16, int(round(h * target_aspect)))
        left = (w - new_w) // 2
        return img.crop((left, 0, left + new_w, h))
    elif current < target_aspect * 0.85:
        new_h = max(16, int(round(w / target_aspect)))
        top = (h - new_h) // 2
        return img.crop((0, top, w, top + new_h))
    return img


def boost_color_for_oled(r: int, g: int, b: int, luma: float, floor_rgb: Tuple[int, int, int]) -> Tuple[int, int, int]:
    """Lifts color vibrancy slightly so monospaced ASCII glyphs glow cleanly on dark canvas."""
    avg = (r + g + b) / 3.0
    sat_boost = 1.28
    nr = avg + (r - avg) * sat_boost
    ng = avg + (g - avg) * sat_boost
    nb = avg + (b - avg) * sat_boost

    # Keep glyphs readable even in shadowed regions by lifting toward biome floor + subtle gain
    gain = 1.15 if luma > 0.25 else 1.35
    nr = max(floor_rgb[0], min(255, int(round(nr * gain))))
    ng = max(floor_rgb[1], min(255, int(round(ng * gain))))
    nb = max(floor_rgb[2], min(255, int(round(nb * gain))))
    return nr, ng, nb


def digitize_image(
    path: Path,
    key: str,
    cols: int = 52,
    rows: int = 54,
) -> Dict[str, object]:
    with Image.open(path) as raw:
        rgb_img = raw.convert("RGB")
        # Gentle contrast & sharpness boost before sampling
        rgb_img = crop_to_portrait_aspect(rgb_img, target_aspect=0.64)
        rgb_img = ImageEnhance.Contrast(rgb_img).enhance(1.18)
        rgb_img = ImageEnhance.Color(rgb_img).enhance(1.15)
        small = rgb_img.resize((cols, rows), Image.Resampling.LANCZOS)

    pixels = small.load()
    gray = [[0.0] * cols for _ in range(rows)]
    all_vals: List[float] = []

    for y in range(rows):
        for x in range(cols):
            r, g, b = pixels[x, y]
            y_val = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
            gray[y][x] = y_val
            all_vals.append(y_val)

    sorted_vals = sorted(all_vals)
    lo = sorted_vals[max(0, int(len(sorted_vals) * 0.03))]
    hi = sorted_vals[min(len(sorted_vals) - 1, int(len(sorted_vals) * 0.98))]
    span = max(0.08, hi - lo)

    norm = [[0.0] * cols for _ in range(rows)]
    for y in range(rows):
        for x in range(cols):
            v = (gray[y][x] - lo) / span
            v = max(0.0, min(1.0, v))
            # Mild gamma lift for dark RPG backgrounds
            norm[y][x] = math.pow(v, 0.84)

    floor_rgb = BIOME_SHADOW_FLOOR.get(key, (12, 14, 20))
    char_rows: List[str] = []
    color_rows: List[str] = []
    hotspot_candidates: List[Tuple[float, int, int]] = []

    for y in range(rows):
        chars: List[str] = []
        colors: List[str] = []
        for x in range(cols):
            luma = norm[y][x]
            # Sobel gradient for structural silhouette edges
            xm = max(0, x - 1)
            xp = min(cols - 1, x + 1)
            ym = max(0, y - 1)
            yp = min(rows - 1, y + 1)

            gx = (
                -norm[ym][xm] + norm[ym][xp]
                - 2.0 * norm[y][xm] + 2.0 * norm[y][xp]
                - norm[yp][xm] + norm[yp][xp]
            )
            gy = (
                -norm[ym][xm] - 2.0 * norm[ym][x] - norm[ym][xp]
                + norm[yp][xm] + 2.0 * norm[yp][x] + norm[yp][xp]
            )
            grad = math.hypot(gx, gy)

            if grad > 0.70 and luma > 0.16:
                angle = abs(math.atan2(gy, gx))
                if angle < math.pi / 8 or angle > 7 * math.pi / 8:
                    ch = "|"
                elif math.pi / 8 <= angle < 3 * math.pi / 8:
                    ch = "/" if (gx * gy) < 0 else "\\"
                elif 3 * math.pi / 8 <= angle < 5 * math.pi / 8:
                    ch = "-"
                else:
                    ch = "\\" if (gx * gy) > 0 else "/"
            else:
                # Softly subdue flat ultra-bright sky fills (low gradient near top) so focal silhouettes pop on OLED dark mode
                effective_luma = luma
                if grad < 0.22 and luma > 0.72 and y < rows * 0.42:
                    effective_luma = 0.28 + (luma - 0.72) * 0.45
                idx = min(len(LUMA_RAMP) - 1, max(0, int(round(effective_luma * (len(LUMA_RAMP) - 1)))))
                # Ensure tiny ambient dot texture instead of completely empty voids except darkest corners
                if idx == 0 and luma > 0.05:
                    idx = 1
                ch = LUMA_RAMP[idx]

            r, g, b = pixels[x, y]
            or_, og, ob = boost_color_for_oled(r, g, b, luma, floor_rgb)
            if grad < 0.22 and luma > 0.72 and y < rows * 0.42:
                or_ = int(or_ * 0.62)
                og_scale = 0.68
                og = int(og * og_scale)
                ob = int(ob * 0.78)
            # 12-bit RGB hex (3 chars per cell -> 3x smaller JSON, crisp 4,096 colors)
            hex3 = f"{or_ >> 4:x}{og >> 4:x}{ob >> 4:x}"
            chars.append(ch)
            colors.append(hex3)

            score = luma * 0.65 + min(1.0, grad * 0.5) * 0.35
            if score > 0.42:
                hotspot_candidates.append((score, x, y))

        char_rows.append("".join(chars))
        color_rows.append("".join(colors))

    # Pick well-distributed top living hotspot cells for 24fps glyph shimmer
    hotspot_candidates.sort(reverse=True)
    hotspots: List[List[int]] = []
    seen_buckets = set()
    for score, x, y in hotspot_candidates:
        bucket = (x // 2, y // 2)
        if bucket in seen_buckets and len(hotspots) < 160:
            continue
        seen_buckets.add(bucket)
        intensity = max(1, min(9, int(round(score * 9))))
        hotspots.append([x, y, intensity])
        if len(hotspots) >= 180:
            break

    return {
        "cols": cols,
        "rows": rows,
        "glyphs": char_rows,
        "colors": color_rows,
        "hotspots": hotspots,
    }


def render_preview_png(entry: Dict[str, object], out_path: Path) -> None:
    """Renders a crisp visual PNG preview of a digitized ASCII background."""
    from PIL import ImageDraw, ImageFont

    cols = int(entry["cols"])
    rows = int(entry["rows"])
    glyphs: List[str] = entry["glyphs"]  # type: ignore[assignment]
    colors: List[str] = entry["colors"]  # type: ignore[assignment]

    cell_w, cell_h = 10, 17
    img = Image.new("RGB", (cols * cell_w, rows * cell_h), (8, 11, 17))
    draw = ImageDraw.Draw(img)
    try:
        font = ImageFont.truetype("/System/Library/Fonts/Menlo.ttc", 14)
    except Exception:
        font = ImageFont.load_default()

    for y, (g_row, c_row) in enumerate(zip(glyphs, colors)):
        for x, ch in enumerate(g_row):
            if ch == " ":
                continue
            h3 = c_row[x * 3 : x * 3 + 3]
            r = int(h3[0], 16) * 17
            g = int(h3[1], 16) * 17
            b = int(h3[2], 16) * 17
            draw.text((x * cell_w, y * cell_h), ch, fill=(r, g, b), font=font)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    img.save(out_path)


def main() -> None:
    parser = argparse.ArgumentParser(description="Digitize rpg-tracker backgrounds into living ASCII JSON.")
    parser.add_argument(
        "--assets-dir",
        type=Path,
        default=Path("/Users/ilakazdan/Documents/rpg-fitness/rpg-tracker/rpg-tracker/Assets.xcassets"),
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=Path("/Users/ilakazdan/Documents/rpg-fitness/rpg-tracker/rpg-tracker/Helpers/rpg_ascii_backgrounds.json"),
    )
    parser.add_argument("--cols", type=int, default=52)
    parser.add_argument("--rows", type=int, default=54)
    parser.add_argument("--preview-dir", type=Path, default=None)
    args = parser.parse_args()

    scenes: Dict[str, object] = {}
    for key, rel_path in ASSETS_MAP:
        src = args.assets_dir / rel_path
        if not src.exists():
            raise FileNotFoundError(f"Missing source background: {src}")
        entry = digitize_image(src, key=key, cols=args.cols, rows=args.rows)
        scenes[key] = entry
        if args.preview_dir is not None:
            render_preview_png(entry, args.preview_dir / f"{key}_ascii.png")

    payload = {
        "version": 1,
        "generator": "ascii-magic-digitizer-glavnyy-dizayner",
        "scenes": scenes,
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(payload, separators=(",", ":"), ensure_ascii=False), encoding="utf-8")
    print(f"Generated {len(scenes)} digitized ASCII backgrounds -> {args.output}")


if __name__ == "__main__":
    main()
