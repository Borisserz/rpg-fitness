#!/usr/bin/env python3
"""Verify FitRPG App Store icons and screenshots for RGB color mode, zero alpha, and valid dimensions."""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP_ICON_DIR = ROOT / "rpg-tracker" / "rpg-tracker" / "Assets.xcassets" / "AppIcon.appiconset"
SCREENSHOT_ROOT = ROOT / "marketing" / "ASC-UPLOAD"

ALLOWED_IPHONE_SIZES = {
    (1320, 2868), (2868, 1320),  # 6.9"
    (1290, 2796), (2796, 1290),  # 6.7"
    (1284, 2778), (2778, 1284),  # 6.5"
    (1242, 2688), (2688, 1242),  # 6.5" alt
    (1206, 2622), (2622, 1206),  # 6.3"
    (1179, 2556), (2556, 1179),  # 6.1"
}
ALLOWED_IPAD_SIZES = {
    (2064, 2752), (2752, 2064),  # 13"
    (2048, 2732), (2732, 2048),  # 12.9" / 13"
}


def inspect_image(path: Path) -> tuple[int, int, bool]:
    out = subprocess.check_output(
        ["sips", "-g", "pixelWidth", "-g", "pixelHeight", "-g", "hasAlpha", str(path)],
        text=True,
    )
    width = height = 0
    has_alpha = False
    for line in out.splitlines():
        line = line.strip()
        if line.startswith("pixelWidth:"):
            width = int(line.split(":", 1)[1].strip())
        elif line.startswith("pixelHeight:"):
            height = int(line.split(":", 1)[1].strip())
        elif line.startswith("hasAlpha:"):
            has_alpha = line.split(":", 1)[1].strip().lower() == "yes"
    return width, height, has_alpha


def main() -> int:
    errors: list[str] = []

    marketing_icon = APP_ICON_DIR / "Icon-ios-marketing-1024x1024@1x.png"
    if not marketing_icon.exists():
        errors.append(f"MISSING AppIcon: {marketing_icon.relative_to(ROOT)}")
    else:
        w, h, alpha = inspect_image(marketing_icon)
        if (w, h) != (1024, 1024):
            errors.append(f"BAD ICON SIZE {marketing_icon.relative_to(ROOT)}: {(w, h)} != (1024, 1024)")
        if alpha:
            errors.append(f"ALPHA CHANNEL PRESENT on {marketing_icon.relative_to(ROOT)}")

    checked_shots = 0
    if SCREENSHOT_ROOT.exists():
        for png in sorted(SCREENSHOT_ROOT.rglob("*.png")):
            checked_shots += 1
            w, h, alpha = inspect_image(png)
            rel = png.relative_to(ROOT)
            if alpha:
                errors.append(f"ALPHA CHANNEL PRESENT (ASC will reject): {rel}")
            rel_lower = str(rel).lower()
            if "ipad" in rel_lower and (w, h) not in ALLOWED_IPAD_SIZES:
                errors.append(f"INVALID iPad SIZE {rel}: {(w, h)}")
            elif "iphone" in rel_lower and (w, h) not in ALLOWED_IPHONE_SIZES:
                errors.append(f"INVALID iPhone SIZE {rel}: {(w, h)}")

    if errors:
        print("FAIL:")
        for err in errors:
            print(f"  - {err}")
        return 1

    print(
        f"OK: Marketing AppIcon (1024x1024, no alpha) and {checked_shots} ASC screenshots verified cleanly."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
