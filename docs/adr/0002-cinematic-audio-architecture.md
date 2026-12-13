# ADR-0002: Cinematic Audio Architecture (FitRPG / rpg-fitness)

## Status
Accepted

## Date
2026-12-13

## Context
Приложению FitRPG требуется единая кинематографическая аудио-система для озвучивания боёвки (удары, криты, хил, уязвимости, отсчёт, исход матча), голосов/криков 41 босса (23 `RaidBoss` + 18 `WorldBossEntry`), сундука с лутом, прогрессии, UI и фонового эмбиента 5 биомов. До этого звук ограничивался локальными ударами `ORFXAssetStore` на одиночных `AVAudioPlayer` без шин микширования, вариации высоты тона и централизованного управления.

## Decision

### 1. Граф `AVAudioEngine` с 4 шинами + Ducking-шина
Единый `@MainActor final class FitRPGAudioEngine` строит граф:
```
combatMixer    ──┐
bossVoiceMixer ──┼─▶ mainMixerNode
uiMixer        ──┤
ambienceMixer ─▶ ambienceDuckMixer ──┘
```
- **Раздельные пулы слотов:** 6 `(AVAudioPlayerNode, AVAudioUnitTimePitch)` для `combat`, 2 для `bossVoice`, 4 для `ui`, плюс 2 `AVAudioPlayerNode` на `ambienceMixer` для плавных 1.2s equal-power кроссфейдов между экранами.
- **Ленивый старт движка:** `AVAudioEngine` не запускается в `init()`, а инициализируется и стартует только при первом воспроизведении (исключает сбои в SwiftUI Previews и XCTest без аудио-железа).

### 2. Закон громкости, анти-«пулемёт» и Ducking
- **Квадратичная шкала громкости:** `gain = slider²` (при `slider <= 0.001` — полный `0`), чтобы регулировка была равномерной по всей длине слайдера.
- **Вариация повторяющихся SFX:** микро-джиттер питча (`±50–70 cents` через `AVAudioUnitTimePitch` или `player.rate` `0.96...1.04` в `ORFXAssetStore`) и кулдаун на повтор одного cue (`40–60 ms`).
- **Голоса боссов:** все 41 босс маппятся на 6 архетипов (`dragon`, `colossus`, `brute`, `vampireUndead`, `abyssalVoid`, `leviathan`) с детерминированным сдвигом питча по `boss.id` (`-120...120 cents`).
- **Ducking:** события с `ducksAmbience == true` (крики боссов, сундук, фанфары) через reference-counted счётчик просаживают `ambienceDuckMixer` до `0.25` linear (`-12 dB`) с плавным возвратом за ~450 ms, не затрагивая пользовательский `ambienceVolume`.

### 3. Фитнес-политика `AVAudioSession` и жизненный цикл
- `AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])` — музыка пользователя (Spotify / Apple Music) во время тренировки никогда не прерывается, соблюдается аппаратный Silent Mode.
- При `isOtherAudioPlaying == true` или приходе `silenceSecondaryAudioHintNotification` шина `ambience` автоматически приглушается до `0`, сохраняя боевые SFX и крики боссов.
- Обрабатываются `scenePhase` (остановка эмбиента/транзиентов в фоне), `interruptionNotification`, `mediaServicesWereResetNotification` и `didReceiveMemoryWarningNotification`.

### 4. Гибридный пайплайн ассетов и мастеринг
- **Источник:** ElevenLabs Free Tier (10,000 кредитов/мес, некоммерческое использование) для органических криков боссов, фоли сундука, фанфар и эмбиентов (`scripts/generate_elevenlabs_sfx.py`) + локальный Python/`numpy`/`ffmpeg` DSP-синтез для UI, отсчёта, критов, хила и стартовых заглушек (`scripts/master_audio.py`).
- **Целевой мастеринг:** ITU-R BS.1770 / EBU R128 — `-18 LUFS` / `-1 dBTP` (AAC `.m4a` 96 kbps 44.1 kHz) для one-shots; `-24 LUFS` / `-1.5 dBTP` (AAC `.m4a` 64 kbps с 1.5s бесшовной склейкой) для `amb_*` петель.
- **Сборка:** файлы складываются в `rpg-tracker/rpg-tracker/Resources/Audio/` и автоматически попадают в бандл через `PBXFileSystemSynchronizedRootGroup`.

## Consequences
- Существующий ключ `UserDefaults` `"orfxAudioEnabled"` сохранён для `combatEnabled`, чтобы не сбивать настройки пользователей.
- Сырые генерации (`assets/audio_raw/`, `assets/audio_raw_synth/`) и `.env` не коммитятся в git; в репозиторий попадают только финальные сжатье `.m4a` в `Resources/Audio/`.
- Замена любого стартового DSP-звука на ElevenLabs выполняется без правки Swift-кода через `assets/audio_raw/<id>.mp3` + повторный запуск `python3 scripts/master_audio.py --verify`.
