#!/usr/bin/env python3
"""Verify FitRPG App Store icons and screenshots for RGB color mode, zero alpha, and valid dimensions."""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP_ICON_DIR = ROOT / "rpg-tracker" / "rpg-tracker" / "Assets.xcassets" / "AppIcon.appiconset"
SCREENSHOT_ROOT = ROOT / "marketing" / "ASC-UPLOAD"
PBXPROJ_PATH = ROOT / "rpg-tracker" / "rpg-tracker.xcodeproj" / "project.pbxproj"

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


def inspect_image(path: Path) -> tuple[int, int, bool, str]:
    out = subprocess.check_output(
        ["sips", "-g", "pixelWidth", "-g", "pixelHeight", "-g", "hasAlpha", "-g", "space", str(path)],
        text=True,
    )
    width = height = 0
    has_alpha = False
    space = ""
    for line in out.splitlines():
        line = line.strip()
        if line.startswith("pixelWidth:"):
            width = int(line.split(":", 1)[1].strip())
        elif line.startswith("pixelHeight:"):
            height = int(line.split(":", 1)[1].strip())
        elif line.startswith("hasAlpha:"):
            has_alpha = line.split(":", 1)[1].strip().lower() == "yes"
        elif line.startswith("space:"):
            space = line.split(":", 1)[1].strip()
    return width, height, has_alpha, space


def detect_targeted_device_families() -> set[str]:
    """Read TARGETED_DEVICE_FAMILY values from project.pbxproj (e.g. {'1', '2'} for Universal)."""
    if not PBXPROJ_PATH.exists():
        return set()
    text = PBXPROJ_PATH.read_text(encoding="utf-8", errors="ignore")
    families: set[str] = set()
    for match in re.finditer(r'TARGETED_DEVICE_FAMILY\s*=\s*"?([0-9,\s]+)"?\s*;', text):
        for token in match.group(1).split(","):
            tok = token.strip()
            if tok:
                families.add(tok)
    return families


def display_path(path: Path) -> str:
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


def main() -> int:
    errors: list[str] = []

    marketing_icon = APP_ICON_DIR / "Icon-ios-marketing-1024x1024@1x.png"
    if not marketing_icon.exists():
        errors.append(f"MISSING AppIcon: {display_path(marketing_icon)}")
    else:
        w, h, alpha, space = inspect_image(marketing_icon)
        if (w, h) != (1024, 1024):
            errors.append(f"BAD ICON SIZE {display_path(marketing_icon)}: {(w, h)} != (1024, 1024)")
        if alpha:
            errors.append(f"ALPHA CHANNEL PRESENT on {display_path(marketing_icon)}")
        if space and space.upper() != "RGB":
            errors.append(f"NON-RGB COLOR SPACE ({space}) on {display_path(marketing_icon)}")

    checked_shots = 0
    valid_iphone_shots = 0
    valid_ipad_shots = 0

    if not SCREENSHOT_ROOT.exists():
        errors.append(f"MISSING SCREENSHOT DIRECTORY: {display_path(SCREENSHOT_ROOT)}")
    else:
        for png in sorted(SCREENSHOT_ROOT.rglob("*.png")):
            checked_shots += 1
            w, h, alpha, space = inspect_image(png)
            rel = display_path(png)
            shot_ok = True
            if alpha:
                errors.append(f"ALPHA CHANNEL PRESENT (ASC will reject): {rel}")
                shot_ok = False
            if space and space.upper() != "RGB":
                errors.append(f"NON-RGB COLOR SPACE ({space}) on {rel}")
                shot_ok = False

            rel_lower = rel.lower()
            if "ipad" in rel_lower:
                if (w, h) not in ALLOWED_IPAD_SIZES:
                    errors.append(f"INVALID iPad SIZE {rel}: {(w, h)}")
                    shot_ok = False
                elif shot_ok:
                    valid_ipad_shots += 1
            elif "iphone" in rel_lower:
                if (w, h) not in ALLOWED_IPHONE_SIZES:
                    errors.append(f"INVALID iPhone SIZE {rel}: {(w, h)}")
                    shot_ok = False
                elif shot_ok:
                    valid_iphone_shots += 1
            else:
                if (w, h) in ALLOWED_IPHONE_SIZES and shot_ok:
                    valid_iphone_shots += 1
                elif (w, h) in ALLOWED_IPAD_SIZES and shot_ok:
                    valid_ipad_shots += 1
                else:
                    errors.append(f"UNRECOGNIZED DEVICE/SIZE {rel}: {(w, h)}")

    if checked_shots == 0:
        errors.append(
            f"NO ASC SCREENSHOTS FOUND under {display_path(SCREENSHOT_ROOT)}/ (refusing false-green pass)."
        )

    families = detect_targeted_device_families()
    if "1" in families and valid_iphone_shots == 0:
        errors.append(
            'MISSING VALID iPhone SCREENSHOTS under marketing/ASC-UPLOAD/ (project.pbxproj has TARGETED_DEVICE_FAMILY including "1").'
        )
    if "2" in families and valid_ipad_shots == 0:
        errors.append(
            'MISSING VALID iPad SCREENSHOTS under marketing/ASC-UPLOAD/ (project.pbxproj has TARGETED_DEVICE_FAMILY = "1,2").'
        )

    if errors:
        print("FAIL:")
        for err in errors:
            print(f"  - {err}")
        return 1

    print(
        f"OK: Marketing AppIcon (1024x1024, RGB, no alpha) and {checked_shots} ASC screenshots "
        f"({valid_iphone_shots} iPhone, {valid_ipad_shots} iPad) verified cleanly."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
