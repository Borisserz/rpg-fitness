# FitRPG Cinematic Audio Prompts & Catalog

Гибридный каталог всех 67 звуков приложения FitRPG (Audio v2):
1. **ElevenLabs Free Tier Batch (60 органических/кинематографических звука)** — крики боссов, фоли сундука, весь бой и отсчёт, фанфары, классы, UI-тактильность, захват цели камерой, 5 компаньонов, 5 эмбиентов.
2. **Derived & Local DSP (0 кредитов)** — 6 производных `enrage`-рёвов боссов (`AI-DRV` из `intro`) и 1 ультра-мягкий тактильный микро-клик `ui_tap`. (`ui_tab_switch` удалён по фидбеку: навигация между вкладками полностью бесшумная.)

> **Правило замены:** любой сгенерированный файл в `assets/audio_raw/<id>.mp3` (или `.wav`) автоматически имеет приоритет над локальным DSP при запуске `python3 scripts/master_audio.py --verify`.

---

## 1. ElevenLabs Free Tier Batch (60 клипов)

Оценка кредитов ElevenLabs Sound Generation v2:
- Клипы ≤ 5s: `max(200, round(duration * 40))` кредитов на короткие эффекты (реальный расход ~40 кр/сек).
- Эмбиенты 12s: `~480` кр/клип (`40 credits/sec`).
- **Итого (2 волнами):** Wave 1 (31 клип) + Wave 2 (29 клипов) целиком помещаются в месячный лимит 10,000 кредитов Free Tier.

### 1.1 Голоса боссов (`--group bosses`, 18 клипов)

| ID | Duration (s) | Influence | Промпт |
|---|---:|---:|---|
| `boss_dragon_intro` | 2.4 | 0.45 | `Deep cinematic dragon roar with fiery breath rumble, ancient wyrm awakening in a stone cavern, dark fantasy RPG, no music` |
| `boss_dragon_telegraph` | 1.1 | 0.45 | `Sharp aggressive dragon snarl and throat growl before fire strike, punchy dark fantasy sound effect, no music` |
| `boss_dragon_death` | 2.5 | 0.45 | `Massive dying dragon screech fading into heavy ground collapse and dissipating embers, cinematic RPG, no music` |
| `boss_colossus_intro` | 2.4 | 0.45 | `Gargantuan stone and iron golem awakening, tectonic grinding boulders and deep sub-bass rumble, cinematic RPG, no music` |
| `boss_colossus_telegraph` | 1.1 | 0.45 | `Heavy metallic stone colossus grunt and hydraulic slam wind-up, dark fantasy sound effect, no music` |
| `boss_colossus_death` | 2.5 | 0.45 | `Giant stone golem shattering and crumbling into heavy falling rocks with deep bass drop, no music` |
| `boss_brute_intro` | 2.2 | 0.45 | `Ferocious giant orc warlord battle roar, guttural beastly bellow in an arena, dark fantasy RPG, no music` |
| `boss_brute_telegraph` | 1.0 | 0.45 | `Short savage orc brute grunt and snort before heavy club swing, crisp sound effect, no music` |
| `boss_brute_death` | 2.2 | 0.45 | `Defeated monstrous orc warlord groan collapsing heavily to the floor, cinematic RPG, no music` |
| `boss_vampire_undead_intro` | 2.3 | 0.45 | `Sinister vampire lord hissing shriek layered with ghostly cathedral reverb, dark gothic fantasy, no music` |
| `boss_vampire_undead_telegraph` | 1.0 | 0.45 | `Quick venomous vampire hiss and sharp dark wind slash cue, crisp sound effect, no music` |
| `boss_vampire_undead_death` | 2.4 | 0.45 | `Wraithlike vampire lord screech dissolving into swirling ash and eerie whisper, dark fantasy, no music` |
| `boss_abyssal_void_intro` | 2.5 | 0.45 | `Cosmic eldritch void monster bellow, distorted reverse sub-bass and dimensional tear, dark sci-fi fantasy, no music` |
| `boss_abyssal_void_telegraph` | 1.1 | 0.45 | `Warped abyssal void pulse and eerie alien screech before cosmic strike, punchy sound effect, no music` |
| `boss_abyssal_void_death` | 2.5 | 0.45 | `Cosmic void titan imploding with deep gravity suction and echoing spectral roar, no music` |
| `boss_leviathan_intro` | 2.4 | 0.45 | `Deep oceanic sea monster leviathan roar with distant thunder crack and surging water, dark fantasy, no music` |
| `boss_leviathan_telegraph` | 1.1 | 0.45 | `Resonant underwater beast growl charged with electric storm crackle, crisp sound effect, no music` |
| `boss_leviathan_death` | 2.4 | 0.45 | `Colossal storm leviathan bellow fading into rushing waves and dissipating thunder, no music` |

### 1.2 Сундук с лутом (`--group chest`, 8 клипов)

| ID | Duration (s) | Influence | Промпт |
|---|---:|---:|---|
| `chest_drop_slam` | 1.2 | 0.50 | `Heavy iron-bound wooden treasure chest slamming onto a stone tavern floor with a resonant thud, cinematic foley, no music` |
| `chest_tap_crack` | 1.0 | 0.50 | `Heavy metal padlock snapping and wood splintering with a brief magical sparkle leak, crisp game foley, no music` |
| `chest_charge_riser` | 0.8 | 0.50 | `Short intense magical energy build-up riser with trembling wood and metallic rattle, 0.8 seconds, no music` |
| `chest_burst_open` | 1.5 | 0.50 | `Explosive treasure chest lid bursting open with golden shimmer burst and heavy iron latch fly-off, cinematic, no music` |
| `chest_card_spin` | 0.8 | 0.50 | `Crisp magical tarot relic card flipping and spinning through air with soft mystical sparkle swoosh, RPG loot foley, no music` |
| `chest_reveal_standard` | 1.5 | 0.48 | `Bright rewarding medieval fantasy treasure chime with warm harp arpeggio and sparkling magic dust, clean ending` |
| `chest_reveal_epic` | 2.6 | 0.45 | `Triumphant cinematic fantasy brass and celestial harp chord burst for legendary loot reveal, crisp ending` |
| `cat_presenter_chirp` | 0.9 | 0.50 | `Playful magical cat cute trilling chirp and tiny mystical bell jingle, charming RPG companion voice, no music` |

### 1.3 Бой, отсчёт и события героя (`--group combat`, `--group hero`, 18 клипов)

| ID | Duration (s) | Influence | Промпт |
|---|---:|---:|---|
| `combat_heal_chime` | 1.2 | 0.48 | `Warm radiant fantasy healing spell chime with shimmering angelic harmonic glow and soft magical whoosh, dark fantasy RPG, no music` |
| `combat_crit_layer` | 0.8 | 0.50 | `Punchy cinematic critical hit impact sub-bass boom with sharp metallic spark crack, fantasy RPG combat, no music` |
| `combat_weakness_crack` | 0.9 | 0.50 | `Heavy dark armor shattering and crystalline shield break crack with resonant impact, fantasy RPG, no music` |
| `combat_combo_up` | 0.8 | 0.48 | `Crisp ascending magical blade charge shimmer and triumphant power-up spark, fantasy RPG combo milestone, no music` |
| `combat_player_hit` | 0.7 | 0.50 | `Heavy blunt impact slamming against an iron shield and leather armor with low thud, cinematic RPG combat foley, no music` |
| `combat_low_hp_pulse` | 0.9 | 0.50 | `Deep ominous cinematic double heartbeat thump in a dark cavern, low sub-bass pulse, tense RPG warning, no music` |
| `countdown_tick` | 0.6 | 0.50 | `Single crisp resonant medieval taiko war drum strike with subtle stone arena reverb, punchy countdown beat, no music` |
| `countdown_fight` | 1.5 | 0.48 | `Explosive cinematic war drum strike layered with a fierce short battle brass horn blast signaling combat start, dark fantasy RPG` |
| `dungeon_wave_gong` | 2.2 | 0.48 | `Deep ancient bronze temple gong struck once with dramatic reverberating shimmer in a dark dungeon hall, no music` |
| `combat_defeat_toll` | 2.4 | 0.45 | `Somber heavy dark cathedral iron bell toll fading slowly into cold dungeon wind, dark fantasy defeat cue, no music` |
| `app_launch_stinger` | 2.2 | 0.45 | `Atmospheric dark fantasy RPG title reveal swell with warm resonant mystical chord and faint tavern hearth shimmer, clean ending` |
| `victory_fanfare` | 2.8 | 0.45 | `Short heroic cinematic brass horn and war drum victory fanfare stinger, triumphant fantasy RPG, clean ending` |
| `level_up_fanfare` | 2.2 | 0.45 | `Uplifting radiant fantasy level up chime with warm orchestral swell and crystalline sparkle, short stinger` |
| `duel_challenge_horn` | 2.0 | 0.50 | `Deep medieval war horn single call announcing a duel challenge in an arena, reverberant, no music` |
| `class_select_swordsman` | 1.1 | 0.50 | `Crisp steel broadsword unsheathed from a leather scabbard with sharp metallic ring, medieval RPG foley, no music` |
| `class_select_archer` | 1.0 | 0.50 | `Wooden longbow string drawn taut and released with a crisp aerodynamic arrow whoosh, fantasy RPG foley, no music` |
| `class_select_mage` | 1.2 | 0.48 | `Arcane spellbook surge igniting a swirling fire and lightning orb with crystalline crackle, dark fantasy RPG, no music` |
| `class_select_healer` | 1.3 | 0.48 | `Serene golden paladin staff chime radiating warm holy bell harmonics and gentle light shimmer, fantasy RPG, no music` |

### 1.4 UI, Камера и 5 Компаньонов (`--group ui`, `--group companions`, 11 клипов)

| ID | Duration (s) | Influence | Промпт |
|---|---:|---:|---|
| `ui_shop_coins` | 0.9 | 0.50 | `Heavy gold coins clinking together in a leather pouch on a wooden tavern counter, crisp medieval RPG shop foley, no music` |
| `ui_equip_clank` | 0.8 | 0.50 | `Satisfying steel armor buckle and sword clasp locking cleanly into place, crisp dark fantasy RPG equip foley, no music` |
| `ui_quest_claim` | 1.1 | 0.48 | `Wax seal stamping a parchment scroll followed by a warm triumphant fantasy bell chime, crisp RPG quest reward, no music` |
| `ui_constellation_star` | 1.0 | 0.48 | `Delicate celestial crystal star igniting in the night sky with ethereal glass harp shimmer, fantasy skill tree, no music` |
| `ui_error_soft` | 0.6 | 0.50 | `Soft muted wooden knock and subtle low dull thud signaling unavailable action, gentle non-harsh RPG UI feedback, no music` |
| `camera_target_lock` | 0.7 | 0.50 | `Clean subtle arcane tactical reticle lock-on ping, crisp two-note crystalline confirmation tone, modern fantasy UI, no music` |
| `companion_arcane_guide` | 0.9 | 0.48 | `Mystical arcane owl-like chime whisper with gentle glowing crystal resonance, fantasy RPG tavern guide greeting, no music` |
| `companion_forest_sage` | 0.9 | 0.48 | `Gentle rustling ancient forest leaves with a single soft wooden flute note, tranquil fantasy RPG sage greeting, no music` |
| `companion_ignis` | 0.9 | 0.48 | `Playful crackling ember fire sprite whoosh and warm hearth spark chirp, fantasy RPG fire companion greeting, no music` |
| `companion_guild_herald` | 1.0 | 0.50 | `Short crisp small brass herald fanfare two-note flourish in a stone guild hall, fantasy RPG companion greeting, no music` |
| `companion_frost_slime` | 0.8 | 0.50 | `Cute bouncy icy crystal slime bloop with tiny frost chime sparkle, fantasy RPG companion greeting, no music` |

### 1.5 Живые фоны 5 биомов (`--group ambience`, 5 клипов)

| ID | Duration (s) | Influence | Промпт |
|---|---:|---:|---|
| `amb_tavern` | 12.0 | 0.40 | `Warm cozy medieval tavern fireplace crackling gently with very subtle distant wood creaks, seamless ambient soundscape, no music` |
| `amb_training_ruins` | 12.0 | 0.40 | `Soft wind blowing across ancient moss stone ruins with subtle mystical air resonance, seamless ambient soundscape, no music` |
| `amb_arena` | 12.0 | 0.40 | `Night colosseum wind with very distant low torch flicker and subtle tense crowd murmur, seamless ambient soundscape, no music` |
| `amb_clan_hall` | 12.0 | 0.40 | `Grand stone guild hall room tone with gentle wall torch flame and soft cathedral air reverb, seamless ambient soundscape, no music` |
| `amb_mountain` | 12.0 | 0.40 | `High mountain peak dark storm wind with very distant low thunder rumble, seamless ambient soundscape, no music` |

---

## 2. Derived & Local DSP Batch (0 кредитов, генерируется `master_audio.py`)

| ID | Группа | Описание |
|---|---|---|
| `boss_*_enrage` (×6) | `bossVoice` | Производный слой ярости из `intro` с +7% питчем и саб-насыщением (перекрывается, если положить отдельный `.mp3` в `assets/audio_raw/`) |
| `ui_tap` | `ui` | Ультра-мягкий деревянно-каменный микро-клик (~55 мс, приглушённый `-6 dB`) для редких контролов/степперов |
