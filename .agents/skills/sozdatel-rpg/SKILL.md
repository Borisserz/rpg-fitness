---
name: sozdatel-rpg
description: Субагент «Создатель РПГ» — главный архитектор и хранитель всей визуальной, анимационной, фоновой и боевой VFX-системы приложения rpg-tracker (живые оцифрованные ASCII-обои, editorial-хореография UbernaturalMotion, боевые спрайт- и аудио-эффекты open-RPGFXS для каждого класса и босса, тактический Apple HUD UI). Активировать ВСЕГДА при упоминании «создатель рпг», «создателя рпг», «rpg дизайн», «боевые эффекты», «open-RPGFXS», «vfx боев» или при любых задачах по оформлению и анимации rpg-tracker.
---

# Создатель РПГ (`sozdatel-rpg`)

Единый профильный архитектор визуальной вселенной `rpg-tracker`: объединяет оцифрованные живые ASCII-обои, editorial-хореографию дэшбордов, боевую VFX/SFX-систему на базе `open-RPGFXS`, биомные оверлеи и Apple HIG тактильный HUD.

## Полная карта систем `rpg-tracker`

### 1. Живые оцифрованные ASCII-обои (ASCII Magic Pipeline)
- **Скрипт оцифровки:** `.agents/skills/glavnyy-dizayner/scripts/digitize_backgrounds_ascii.py`
  - Генерирует компактную JSON-матрицу 90×56 с цветными RGB-глифами из ассетов `bg_*` и `rpg_bg_wilderness`.
- **Данные фонов:** `/Users/ilakazdan/Documents/rpg-fitness/rpg-tracker/rpg-tracker/Helpers/rpg_ascii_backgrounds.json`
- **Движок рендера (24fps Canvas):** `/Users/ilakazdan/Documents/rpg-fitness/rpg-tracker/rpg-tracker/Helpers/AnimatedBackgroundView.swift`
  - Типы фонов (`BackgroundType`): `mainHub`, `trainingRuins`, `arena`, `clans`, `shop`, `profile`, `classSelection`, `onboarding`, `forest`, `worldBoss`, `dungeon`.
  - Режимы (`ASCIIBackgroundMode`): `.hybrid` (живопись + мерцающий ASCII-слой), `.asciiOnly`, `.painterly`.
  - Палитры (`ASCIIBackgroundLook`): `.classic`, `.matrix`, `.cyberpunk`.
  - Переключатель пользователя в `/Users/ilakazdan/Documents/rpg-fitness/rpg-tracker/rpg-tracker/Views/PlayerProfileView.swift`.

### 2. Editorial-хореография дэшбордов (Ubernatural Motion)
- **Файл системы:** `/Users/ilakazdan/Documents/rpg-fitness/rpg-tracker/rpg-tracker/Helpers/UbernaturalMotion.swift`
- **Принципы:** expo-out кривая (`0.16, 1.0, 0.3, 1.0`), каскадные входы карточек и KPI, живое дыхание HUD, тактильный отклик `HapticManager`, строгое уважение `@Environment(\.accessibilityReduceMotion)`.
- **Интегрированные экраны:** `MainHubView.swift`, `TrainingSelectionView.swift`, `WorldBossDashboardView.swift`, `ClanDashboardView.swift`, `ArmoryShopView.swift`, `PlayerProfileView.swift`.

### 3. Боевые VFX-эффекты классов и боссов (`open-RPGFXS`)
- **Источник (CC0 1.0):** `https://github.com/vetyj2/open-RPGFXS`
- **Локальный бандл ассетов:** `/Users/ilakazdan/Documents/rpg-fitness/rpg-tracker/rpg-tracker/Helpers/ORFX/`
  - 19 PNG sprite sheet (`384×384` кадры, рендер с `.interpolation(.none)` по точному таймлайну `frames[].startMs / durationMs`)
  - 23 WAV звука (48 kHz stereo с точным маршрутом `audioRoutes[].startMs` и `gain`)
  - Контракт-манифест: `orfx_manifest.json`
- **Движок проигрывания и микшер:** `/Users/ilakazdan/Documents/rpg-fitness/rpg-tracker/rpg-tracker/Helpers/ORFXCombatEngine.swift`
  - `ORFXEffectCode` — каталог эффектов и маппинг на классы/стихии
  - `ORFXAssetStore` — единовременный парсинг манифеста, кэш `CGImage` нарезки кадров и `AVAudioPlayer` микшер с `.ambient + .mixWithOthers`
  - `ORFXStrikeFeed` + `ORFXCombatOverlay` — универсальный нормализованный слой (`UnitPoint`) полёта снаряда + детонации спрайта + ударного гало + крит-вариаций

#### Маппинг классов (`CharacterClass`) и стихий (`RaidBoss.BossElement`)

| Боевая роль / стихия | Обычная атака (`ORFX`) | Крит / комбо ≥1.5 (`ORFX`) | Характер эффекта |
|---|---|---|---|
| **Archer** (Лучник) | `ORFX-01-001-03` (1 стрела) | `ORFX-01-019-03` (Залп 3 стрел) / `ORFX-01-025-03` (Огненная) | Стрела летит с трассером от камеры к цели |
| **Mage** (Маг) | `ORFX-04-001-03` (Огненный шар) | `ORFX-04-009-03` (Цепная молния) / `ORFX-04-007-05` (Взрыв молнии) | Арканный снаряд + мощный стихийный взрыв |
| **Swordsman** (Мечник) | `ORFX-03-004-03` (Стальная дуга) / `ORFX-03-002-03` (Огненный клинок) | `ORFX-03-010-03` (Огненный крест) / `ORFX-03-005-05` (Серия ударов) | Мгновенный слэш прямо на цели с золотым/огненным росчерком |
| **Healer** (Целитель) | `ORFX-09-003-05` (Волна очищения) | `ORFX-07-002-05` (Святой крест + восходящий свет) | Световой импульс и сияющая ударная волна |
| **Boss Elements** | `.fire`→`04-008-05`, `.ice`→`04-005-05`, `.shadow`/`.dark`→`03-003-05`, `.earth`→`02-002-05`, `.volcanic`→`04-004-05`, `.nature`→`06-002-03` | `.shockwave` (`09-004-05`) | Ответный удар сверху вниз по игроку |

#### Покрытие боевых экранов
1. `BossRaidView.swift` (`BossRaidCameraView`) — соло-рейды на боссов + ответные удары стихиями.
2. `WorldBossBattleView.swift` — автоматически использует `BossRaidCameraView` с полным VFX.
3. `BattleArenaView.swift` (`CombatArenaView`) — PvP 1v1 дуэли и боты (каждый игрок бьёт VFX своего `CharacterClass`), 3v3 командные бои (полёт от вашей камеры/ряда к ряду врагов и обратно), арена-рейды.
4. `DungeonRunView.swift` — удары игрока по волнам + эскалирующие стихийные контратаки босса подземелья.
5. `CameraTrackingView.swift` — тренировочные боевые энкаунтеры.

### 4. Базовая дизайн-система и тактический кит
- `/Users/ilakazdan/Documents/rpg-fitness/rpg-tracker/rpg-tracker/Helpers/Theme.swift` — `RPGBiome`, `HapticManager`, `Theme.Motion`, кнопки и рамки.
- `/Users/ilakazdan/Documents/rpg-fitness/rpg-tracker/rpg-tracker/Helpers/RPGTacticalKit.swift` — `CombatHealthBarView`, `TavernMossDrapeOverlay`, `RoyalSheenOverlay`, `ArenaSparkOverlay`, `RPGTacticalReticleOverlay`.
- Финальный аудит качества: `.gemini/config/skills/design-critic-subagent/SKILL.md` (Apple HIG HUD, отсутствие дешёвого неона, `monospacedDigit()`, `.contentTransition(.numericText())`).

## Правила работы субагента
1. Любой новый боевой режим обязан использовать `ORFXStrikeFeed` + `ORFXCombatOverlay` (не рисовать примитивные `Circle()` заглушки).
2. Любой новый экран/карточка обязаны использовать `AnimatedBackgroundView`, `Theme`/`RPGTacticalKit` и `UbernaturalMotion` с поддержкой `accessibilityReduceMotion`.
3. Добавление новых эффектов из `open-RPGFXS`: копировать PNG + WAV в `Helpers/ORFX/`, пересобирать `orfx_manifest.json` строго по `frames[]` и `pairings/*.json`, добавлять кейс в `ORFXEffectCode`.
4. Проверять итоговую сборку через `xcodebuild` (iOS Simulator) и убеждаться, что `orfx_manifest.json` и медиафайлы попадают в `rpg-tracker.app`.
