# Motion & ASCII Technical Reference (Главный дизайнер)

## 1. ASCII Magic Digitization Mapping (`rpg_ascii_backgrounds.json`)
- **Source assets:** `rpg-tracker/rpg-tracker/Assets.xcassets/*.imageset/*.png`
  1. `rpg_bg_wilderness` -> `.general`
  2. `bg_tavern` -> `.tavern`
  3. `bg_training_ruins` -> `.trainingRuins`
  4. `bg_arena` -> `.arena`
  5. `bg_clan_hall` -> `.clanHall`
  6. `bg_valley_mountains` -> `.mountain`
  7. `bg_green_forest` -> `.forest`
  8. `bg_village` -> `.village`
  9. `bg_castle` -> `.castle`
  10. `bg_shop` -> `.shop`
- **Grid dimensions:** `52 cols x 54 rows` (calibrated for monospace glyph ratio `~0.58` -> `~9:16` mobile aspect without vertical stretching).
- **Glyph Look Modes (inspired by `ascii-magic-art` `--look`):**
  - `classic`: luminance ramp ` .,:;-=+*#%@` + Sobel structural edges `/`, `\`, `|`, `-`
  - `dots`: Unicode Braille density `⠀⠁⠃⠇⠏⠟⠿⣿`
  - `binary`: ` `, `·`, `0`, `1`
  - `runic`: ` `, `·`, `:`, `×`, `+`, `ᛟ`, `ᚦ`, `ᚱ`, `◈`, `✦`

## 2. ubernatural Motion Language (`UbernaturalMotion.swift`)
- **Expo-Out Editorial Curve:** `Animation.timingCurve(0.16, 1.0, 0.3, 1.0, duration: ...)`
- **Tactile Spring:** `Animation.spring(response: 0.42, dampingFraction: 0.78)`
- **Stagger Window:** `min(Double(index) * 0.055, 0.38)` seconds
- **Scroll Depth (`iOS 17+` `.scrollTransition(.interactive)`):**
  - Scale range: `1.0` at center -> `0.965` at edges
  - Opacity range: `1.0` at center -> `0.86` at edges
  - Vertical parallax micro-shift: `-6pt * phase.value`
- **Accessibility:** All entrance, scroll depth, orbital rotation, and timeline animations strictly guard against `@Environment(\.accessibilityReduceMotion)`.
