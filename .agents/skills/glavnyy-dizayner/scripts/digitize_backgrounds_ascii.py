#!/usr/bin/env python3
"""
High-resolution aspect-matched halftone/Braille background digitizer for FitRPG (`rpg-tracker`).
Converts all 10 source background illustrations in Assets.xcassets into clean, luminous
micro-halftone matrices + atmospheric hotspot coordinates without coarse Sobel sticks (`| / \\ -`)
or cluttered `@` / `;` glyphs. Uses pure Python + Pillow (no numpy required).
"""

from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
from typing import Dict, List, Tuple

from PIL import Image, ImageDraw, ImageEnhance, ImageFont

# Balanced typographic ASCII ramp (zero Sobel sticks | / \ - ; and zero @ %).
# Continuous tone progression so looping frame animation smoothly morphs characters across cells.
LUMA_RAMP = " .,:+*ox#"

# Monospace cell proportions matching UIKit `monospacedSystemFont` aspect (~0.60).
CELL_W = 8.0
CELL_H = 13.4
CELL_ASPECT = CELL_H / CELL_W

ASSETS_SPEC: List[Tuple[str, Tuple[int, int, int]]] = [
    ("bg_tavern", (22, 16, 12)),
    ("bg_arena", (22, 14, 10)),
    ("bg_training_ruins", (10, 20, 16)),
    ("bg_clan_hall", (14, 15, 22)),
    ("bg_valley_mountains", (10, 18, 22)),
    ("bg_green_forest", (8, 20, 12)),
    ("bg_village", (14, 18, 12)),
    ("bg_castle", (20, 12, 10)),
    ("bg_shop", (20, 16, 12)),
    ("rpg_bg_wilderness", (10, 18, 20)),
]


def clamp_byte(val: float) -> int:
    return 0 if val < 0 else (255 if val > 255 else int(val))


def find_asset_file(assets_dir: Path, name: str) -> Path:
    imageset = assets_dir / f"{name}.imageset"
    if imageset.is_dir():
        for ext in ("png", "jpg", "jpeg", "webp"):
            candidate = imageset / f"{name}.{ext}"
            if candidate.is_file():
                return candidate
        for child in sorted(imageset.iterdir()):
            if child.suffix.lower() in {".png", ".jpg", ".jpeg", ".webp"}:
                return child
    raise FileNotFoundError(f"Could not find background image asset for '{name}' under {assets_dir}")


def boost_color_for_oled(
    r: int,
    g: int,
    b: int,
    luma: float,
    floor_rgb: Tuple[int, int, int],
) -> Tuple[int, int, int]:
    """Preserve true artwork palette hues with warm/crisp OLED highlight separation."""
    mx = max(r, g, b)
    if mx > 0:
        avg = (r + g + b) / 3.0
        sat_boost = 1.24
        r = clamp_byte(avg + (r - avg) * sat_boost)
        g = clamp_byte(avg + (g - avg) * sat_boost)
        b = clamp_byte(avg + (b - avg) * sat_boost)

    scale = 0.78 + 0.44 * min(1.0, luma * 1.08)
    fr, fg, fb = floor_rgb
    nr = clamp_byte(max(fr * 0.65, r * scale))
    ng = clamp_byte(max(fg * 0.65, g * scale))
    nb = clamp_byte(max(fb * 0.65, b * scale))
    return nr, ng, nb


def target_grid_for_aspect(img_w: int, img_h: int, base_rows: int) -> Tuple[int, int]:
    """Match rendered ASCII grid aspect `(cols * CELL_W) / (rows * CELL_H)` to source image `w / h`."""
    aspect = max(0.5, float(img_w) / max(1.0, float(img_h)))
    rows = base_rows if aspect <= 1.2 else max(40, int(round(base_rows * 0.80)))
    cols = int(round(rows * CELL_ASPECT * aspect))
    cols = max(72, min(136, cols))
    return cols, rows


def percentile_sorted(sorted_vals: List[float], pct: float) -> float:
    if not sorted_vals:
        return 0.0
    pos = (pct / 100.0) * (len(sorted_vals) - 1)
    lo_idx = int(pos)
    hi_idx = min(len(sorted_vals) - 1, lo_idx + 1)
    frac = pos - lo_idx
    return sorted_vals[lo_idx] * (1.0 - frac) + sorted_vals[hi_idx] * frac


def digitize_image(
    image_path: Path,
    base_rows: int,
    floor_rgb: Tuple[int, int, int],
    max_hotspots: int = 32,
) -> Tuple[Dict[str, object], Image.Image]:
    src = Image.open(image_path).convert("RGB")
    cols, rows = target_grid_for_aspect(src.width, src.height, base_rows)

    enhanced = ImageEnhance.Contrast(src).enhance(1.10)
    resized = enhanced.resize((cols, rows), Image.Resampling.LANCZOS)
    pixels = list(resized.getdata())

    raw_lumas = [(0.299 * r + 0.587 * g + 0.114 * b) / 255.0 for (r, g, b) in pixels]
    sorted_lumas = sorted(raw_lumas)
    lo = percentile_sorted(sorted_lumas, 3.0)
    hi = percentile_sorted(sorted_lumas, 92.0)
    span = max(0.18, hi - lo)

    glyph_rows: List[str] = []
    color_rows: List[str] = []
    hotspot_candidates: List[Tuple[float, int, int, int]] = []

    ramp_len = len(LUMA_RAMP) - 1
    for y in range(rows):
        g_chars: List[str] = []
        c_hex: List[str] = []
        row_offset = y * cols
        for x in range(cols):
            idx_px = row_offset + x
            r, g, b = pixels[idx_px]
            raw_lu = raw_lumas[idx_px]
            lu = min(1.0, max(0.0, (raw_lu - lo) / span)) ** 0.92

            if lu < 0.03:
                g_chars.append(" ")
                c_hex.append("000")
                continue

            mapped = (lu - 0.03) / 0.97
            ramp_idx = 1 + int(round(mapped * (ramp_len - 1)))
            ramp_idx = max(1, min(ramp_len, ramp_idx))
            g_chars.append(LUMA_RAMP[ramp_idx])

            nr, ng, nb = boost_color_for_oled(r, g, b, lu, floor_rgb)
            c_hex.append(f"{nr >> 4:x}{ng >> 4:x}{nb >> 4:x}")

            if lu >= 0.60:
                sat = (max(r, g, b) - min(r, g, b)) / 255.0
                score = lu * 0.78 + sat * 0.22
                brightness_10 = max(4, min(10, int(round(lu * 10))))
                hotspot_candidates.append((score, x, y, brightness_10))

        glyph_rows.append("".join(g_chars))
        color_rows.append("".join(c_hex))

    hotspot_candidates.sort(key=lambda item: item[0], reverse=True)
    selected_hotspots: List[List[int]] = []
    min_dist_sq = max(25.0, (cols * rows) / 140.0)
    for _, hx, hy, hb in hotspot_candidates:
        if all((hx - sx) ** 2 + (hy - sy) ** 2 >= min_dist_sq for sx, sy, _ in selected_hotspots):
            selected_hotspots.append([hx, hy, hb])
            if len(selected_hotspots) >= max_hotspots:
                break

    entry: Dict[str, object] = {
        "cols": cols,
        "rows": rows,
        "glyphs": glyph_rows,
        "colors": color_rows,
        "hotspots": selected_hotspots,
    }
    return entry, src


def render_ascii_layer(
    entry: Dict[str, object],
    font_size: int = 13,
    transparent: bool = False,
    phase: float = 0.0,
) -> Image.Image:
    cols = int(entry["cols"])
    rows = int(entry["rows"])
    glyphs: List[str] = entry["glyphs"]  # type: ignore[assignment]
    colors: List[str] = entry["colors"]  # type: ignore[assignment]

    cell_w = max(8, int(round(font_size * 0.64)))
    cell_h = max(13, int(round(font_size * 1.15)))
    bg = (0, 0, 0, 0) if transparent else (8, 10, 14, 255)
    img = Image.new("RGBA", (cols * cell_w, rows * cell_h), bg)
    draw = ImageDraw.Draw(img)

    font = None
    for path in (
        "/System/Library/Fonts/Menlo.ttc",
        "/System/Library/Fonts/Supplemental/Courier New Bold.ttf",
        "/Library/Fonts/SF-Mono-Medium.otf",
    ):
        if Path(path).exists():
            try:
                font = ImageFont.truetype(path, font_size)
                break
            except OSError:
                continue
    if font is None:
        font = ImageFont.load_default()

    ramp_tail = LUMA_RAMP[1:]
    ramp_index = {ch: i for i, ch in enumerate(ramp_tail)}

    for y, (row_glyphs, row_colors) in enumerate(zip(glyphs, colors)):
        py = y * cell_h
        ny = y / max(1.0, float(rows))
        scan = 0.90 if (y % 2 == 0) else 1.06
        for x, ch in enumerate(row_glyphs):
            if ch == " ":
                continue
            nx = x / max(1.0, float(cols))
            wave = math.sin(phase - ny * 7.5 + math.sin(nx * 6.0) * 1.4) + 0.55 * math.cos(phase * 2.0 + nx * 11.0 - ny * 4.0)
            base_idx = ramp_index.get(ch, 2)
            anim_idx = max(0, min(len(ramp_tail) - 1, int(round(base_idx + wave * 1.35))))
            out_ch = ramp_tail[anim_idx]

            token = row_colors[x * 3 : x * 3 + 3]
            gain = scan * (0.88 + 0.24 * (0.5 + 0.5 * math.sin(phase + nx * 5.0 - ny * 4.0)))
            r = clamp_byte((int(token[0], 16) * 17) * gain)
            g = clamp_byte((int(token[1], 16) * 17) * gain)
            b = clamp_byte((int(token[2], 16) * 17) * gain)
            draw.text((x * cell_w, py), out_ch, fill=(r, g, b, 242), font=font)

    return img


def render_hybrid_preview(entry: Dict[str, object], src_rgb: Image.Image, phase: float = 0.0) -> Image.Image:
    ascii_rgba = render_ascii_layer(entry, font_size=13, transparent=True, phase=phase)
    base_resized = ImageEnhance.Brightness(src_rgb.resize(ascii_rgba.size, Image.Resampling.LANCZOS)).enhance(0.28).convert("RGBA")
    return Image.alpha_composite(base_resized, ascii_rgba).convert("RGB")


def main() -> None:
    parser = argparse.ArgumentParser(description="Digitize FitRPG backgrounds into aspect-aligned ASCII video/GIF matrices.")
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
    parser.add_argument("--base-rows", type=int, default=52)
    parser.add_argument("--preview-dir", type=Path, default=None)
    args = parser.parse_args()

    scenes: Dict[str, Dict[str, object]] = {}
    if args.preview_dir is not None:
        args.preview_dir.mkdir(parents=True, exist_ok=True)

    for name, floor_rgb in ASSETS_SPEC:
        img_path = find_asset_file(args.assets_dir, name)
        entry, src_rgb = digitize_image(img_path, base_rows=args.base_rows, floor_rgb=floor_rgb)
        scenes[name] = entry
        print(
            f"Digitized {name:20s} <- {img_path.name:26s} "
            f"[{entry['cols']}x{entry['rows']} | hotspots={len(entry['hotspots'])}]"
        )
        if args.preview_dir is not None:
            gif_frames = [
                render_hybrid_preview(entry, src_rgb, phase=(2.0 * math.pi * f) / 8.0)
                for f in range(8)
            ]
            gif_frames[0].save(args.preview_dir / f"{name}_hybrid.png")
            gif_frames[0].save(
                args.preview_dir / f"{name}.gif",
                save_all=True,
                append_images=gif_frames[1:],
                duration=100,
                loop=0,
            )
            render_ascii_layer(entry, transparent=False).convert("RGB").save(args.preview_dir / f"{name}_digital.png")

    payload = {
        "version": 4,
        "generator": "ascii-magic-video-loop-v4",
        "scenes": scenes,
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(payload, separators=(",", ":"), ensure_ascii=False))
    size_kb = args.output.stat().st_size / 1024.0
    print(f"Wrote {args.output} ({size_kb:.1f} KB)")


if __name__ == "__main__":
    main()
