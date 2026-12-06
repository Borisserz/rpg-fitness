
---
name: sozdatel-rpg
description: Субагент «Создатель РПГ» — главный архитектор и хранитель всей визуальной, анимационной, фоновой, шейдерной, генеративной, AI-видео (`veo-3`) и боевой VFX-системы приложения `rpg-tracker`. Объединяет 80 геймдев-скиллов из `awesome-gamedev-agent-skills` (`gamedev-router`, `shader-programming`, `create-game-assets`, `game-feel`, `procedural-gen`, `rpg`, `godot-shaders`, `godot-animation`, `unreal-niagara`, `performance-optimization` и др.), `algorithmic-art` (p5.js / Perlin-curl flow fields), `veo-3` / `veo-3-image-to-video` / `veo-3-fast`, живые ASCII-обои, editorial-хореографию `UbernaturalMotion`, боевые спрайт- и аудио-эффекты `open-RPGFXS` и тактический Apple HUD UI. Активировать ВСЕГДА при упоминании «создатель рпг», «создателя рпг», «rpg дизайн», «боевые эффекты», «open-RPGFXS», «vfx боев», «анимация фонов» или при любых задачах по оформлению и анимации `rpg-tracker`.
---

# Создатель РПГ (`sozdatel-rpg`)

Единый профильный архитектор визуальной вселенной `rpg-tracker`: объединяет геймдев-инженерию (`awesome-gamedev-agent-skills`), алгоритмическое искусство (`algorithmic-art`), AI-видеолупы (`veo-3` / `veo-3-image-to-video`), 2.5D-анимацию фонов, оцифрованные ASCII-обои, editorial-хореографию дэшбордов, боевую VFX/SFX-систему `open-RPGFXS` и Apple HIG тактильный HUD.

## Подключённые внешние пакеты скиллов (`.agents/skills/`)

### 1. Полный стек геймдева (`awesome-gamedev-agent-skills`, 80 скиллов)
- **Мастер-роутер:** `.agents/skills/gamedev-router/SKILL.md` (`references/routing-table.md`, `custom-engines.md` — привязка engine-agnostic дисциплин к нашему SwiftUI / CoreGraphics / AVFoundation движку).
- **Ключевые дисциплины для `rpg-tracker`:**
  - `.agents/skills/shader-programming/SKILL.md` (+ `references/effects.md`) — UV-искажения, растворение, френель-ободок, виньетка, цветокоррекция, оптимизация текстурных выборок.
  - `.agents/skills/create-game-assets/SKILL.md` (+ `scripts/asset_report.py`, `scripts/build_preview_sheet.py`, `references/art-direction.md`, `raster-pipeline.md`) — стиль-гайды, контроль альфы без ореолов, проверка пропорций.
  - `.agents/skills/game-feel/SKILL.md` (+ `references/feedback-recipes.md`) — trauma-тряска камеры, hit-stop, squash & stretch, тиры отдачи (`small` / `medium` / `large`).
  - `.agents/skills/procedural-gen/SKILL.md` (+ `references/noise.md`) — FBM/Perlin/curl-шумы, сидируемый детерминизм, таблицы лута.
  - `.agents/skills/performance-optimization/SKILL.md` — профилирование, бюджеты памяти текстур, 0 аллокаций на кадр.
  - `.agents/skills/game-ui-ux/SKILL.md`, `.agents/skills/audio-design/SKILL.md`, `.agents/skills/camera-systems/SKILL.md`, `.agents/skills/rpg/SKILL.md`.
- **Движковые паттерны (источник шейдерных и анимационных формул):** `godot-shaders`, `godot-animation`, `unreal-niagara`, `unity-animation`, `pixijs-rendering`, `threejs-materials-lighting`, `phaser-core`, `bevy-ecs`, `love2d-core` и остальные 70+ скиллов в `.agents/skills/`.

### 2. Algorithmic Art (`algorithmic-art` / GeminiSkill.org & Anthropics)
- **Путь:** `.agents/skills/algorithmic-art/SKILL.md` (+ `templates/viewer.html`, `templates/generator_template.js`).
- **Роль:** генерация органических потоков (flow fields), многооктавной curl-турбулентности для огня/дыма/воды/травы, сидируемых экспериментов и параметрических p5.js-скетчей.

### 3. AI-видеолупы (`veo-3`, `veo-3-image-to-video`, `veo-3-fast`)
- **Пути:**
  - `.agents/skills/veo-3/SKILL.md`
  - `.agents/skills/veo-3-image-to-video/SKILL.md`
  - `.agents/skills/veo-3-fast/SKILL.md`
- **Скрипт-генератор биомов:** `.agents/skills/sozdatel-rpg/scripts/generate_veo3_loops.py` — по имеющемуся `EACHLABS_API_KEY` строит запросы Image-to-Video (`9:16`) для 6 сцен (`tavern`, `ruins`, `arena`, `clan`, `raids`, `armory`).
- **Нативный плеер в iOS:** при наличии в бандле `bg_*_loop.mp4` (`AVQueuePlayer` + `AVPlayerLooper`, беззвучно, `.resizeAspectFill`, с паузой по `reduceMotion`, `isSuspendedForCamera` и `scenePhase != .active`) воспроизводит видеофон, иначе автоматически работает гибридный 2.5D-движок с хроматическими шейдер-варпами и `Canvas`.

### 4. Papercraft Pop-Up Диорамы (`papercraft` — `xikhar/papercraft` v0.7.0)
- **Путь:** `.agents/skills/papercraft/SKILL.md` (+ `references/`, `assets/`, `scripts/capture.py`, `scripts/measure.py`).
- **Роль:** handcrafted pop-up book RPG-диорамы, бумажные промо-сцены/9:16 Reels, матовый многослойный кардсток с шарнирной анимацией сгибов, цветными тенями и tilt-shift макро-линзой.

---

## Полная карта систем `rpg-tracker`

### 1. 2.5D живые биомы, шейдер-варп и оцифрованные ASCII-обои
- **Движок рендера:** `rpg-tracker/rpg-tracker/Helpers/AnimatedBackgroundView.swift`
  - **Хроматически- и гранично-заблокированные 2.5D петли (`LivingPatchSpec`):** бесшовные циклические текстурные петли (`frameCount` кадров на базе билинейной выборки с нулевым смещением по краю `W = 0` и без «картонных» вырезок):
    - **Огонь (`.chromaticFlame`):** искажает и колышет *только* пиксели огня (тёплого или магического спектра), каменные чаши и кирпичная кладка остаются резкими и неподвижными.
    - **Люди (`.characterLife`):** фиксирует ноги/стулья/столы по нижней границе (`anchorY`) и плавно анимирует дыхание, кивки, тосты кружкой, спарринг и удары молота кузнеца (`CharacterGestureKind`) без размытых дыр.
    - **Водопады и вода (`.fluidWaterfall`):** бесшовная нисходящая рябь и каустика только по водным пикселям.
    - **Трава и лианы (`.windFoliage`):** корень фиксирован, гибкий ламинарный изгиб пропорционален квадрату высоты над корнем.
    - **Флаги (`.clothBanner`):** древко неподвижно, полотнище колышется бегущей волной.
  - **Нативный `AVPlayerLooper` слой:** автоматический подхват `bg_<biome>_loop.mp4` (из `veo-3-image-to-video`) с плавным переходом поверх базового арта.
  - **ASCII Magic Pipeline:** `.agents/skills/glavnyy-dizayner/scripts/digitize_backgrounds_ascii.py` + `rpg_ascii_backgrounds.json`.
  - Переключатель пользователя (`Living` / `Hybrid` / `ASCII`): `PlayerProfileView.swift`.

### 2. Editorial-хореография дэшбордов (`UbernaturalMotion.swift`)
- Expo-out кривая (`0.16, 1.0, 0.3, 1.0`), каскадные входы карточек, `RPGDetentKnob`, `HapticManager`, строгое уважение `accessibilityReduceMotion`.

### 3. Боевые VFX-эффекты классов и боссов (`open-RPGFXS`)
- Локальный бандл `Helpers/ORFX/` (19 PNG + 23 WAV + `orfx_manifest.json`) и движок `ORFXCombatEngine.swift`.
- Покрытие: `BossRaidView.swift`, `WorldBossBattleView.swift`, `BattleArenaView.swift`, `DungeonRunView.swift`, `CameraTrackingView.swift`.

### 4. Базовая дизайн-система и тактический кит
- `Theme.swift`, `RPGTacticalKit.swift`, аудит по `design-critic-subagent/SKILL.md`.

## Правила работы субагента
1. При любой задаче по фонам, шейдерам, физике движения, генерации ассетов или видеолупов сначала сверяться с профильными скиллами: `gamedev-router` → (`shader-programming`, `create-game-assets`, `game-feel`, `procedural-gen`, `algorithmic-art`, `veo-3-image-to-video`, `performance-optimization`).
2. Запрещены «картонные» вращающиеся вырезки целых персонажей вместе со стульями/камнями — для оживления картин использовать либо гранично-заблокированные билинейные деформации (`W = 0` на границе + хроматическое выделение огня/воды/зелени), либо видеолупы `veo-3-image-to-video`.
3. Любой новый боевой режим использует `ORFXStrikeFeed` + `ORFXCombatOverlay`; все анимации обязаны останавливаться при `accessibilityReduceMotion` и `isSuspendedForCamera`.
4. Итоговую сборку и визуальные кадры проверять через `xcodebuild test` + контрольные скриншоты на iOS Simulator.
