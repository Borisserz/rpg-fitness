# FitRPG Cinematic Audio Prompts & Catalog

Гибридный каталог всех звуков приложения FitRPG:
1. **ElevenLabs Free Tier Batch (31 органических/кинематографических звука, бюджет ≤ 8,500 кредитов из 10,000/мес)** — крики боссов, фоли сундука, фанфары, 5 эмбиентов.
2. **Local DSP Synth Batch (0 кредитов)** — UI-клики, боевые слои (крит, хил, уязвимость, отсчёт, low-HP), созвездия, магазин, компаньоны и производные `enrage`-рёвы боссов.

> **Правило замены:** любой сгенерированный файл в `assets/audio_raw/<id>.mp3` (или `.wav`) автоматически имеет приоритет над локальным DSP при запуске `python3 scripts/master_audio.py --verify`.

---

## 1. ElevenLabs Free Tier Batch (31 клип)

Оценка кредитов ElevenLabs Sound Generation v2:
- Клипы ≤ 5s: `max(200, round(duration * 40))` кредитов (консервативная верхняя оценка: 200 кр/клип).
- Эмбиенты 12s: `~480` кр/клип (`40 credits/sec`).
- **Итого:** 26 коротких клипов × 200 + 5 эмбиентов × 480 ≈ **7,600 кредитов** (укладывается в лимит 10,000/мес).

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

### 1.2 Сундук с лутом (`--group chest`, 5 клипов)

| ID | Duration (s) | Influence | Промпт |
|---|---:|---:|---|
| `chest_drop_slam` | 1.2 | 0.50 | `Heavy iron-bound wooden treasure chest slamming onto a stone tavern floor with a resonant thud, cinematic foley, no music` |
| `chest_tap_crack` | 1.0 | 0.50 | `Heavy metal padlock snapping and wood splintering with a brief magical sparkle leak, crisp game foley, no music` |
| `chest_charge_riser` | 0.8 | 0.50 | `Short intense magical energy build-up riser with trembling wood and metallic rattle, 0.8 seconds, no music` |
| `chest_burst_open` | 1.5 | 0.50 | `Explosive treasure chest lid bursting open with golden shimmer burst and heavy iron latch fly-off, cinematic, no music` |
| `chest_reveal_epic` | 2.6 | 0.45 | `Triumphant cinematic fantasy brass and celestial harp chord burst for legendary loot reveal, crisp ending` |

### 1.3 Ключевые события героя (`--group hero`, 3 клипа)

| ID | Duration (s) | Influence | Промпт |
|---|---:|---:|---|
| `victory_fanfare` | 2.8 | 0.45 | `Short heroic cinematic brass horn and war drum victory fanfare stinger, triumphant fantasy RPG, clean ending` |
| `level_up_fanfare` | 2.2 | 0.45 | `Uplifting radiant fantasy level up chime with warm orchestral swell and crystalline sparkle, short stinger` |
| `duel_challenge_horn` | 2.0 | 0.50 | `Deep medieval war horn single call announcing a duel challenge in an arena, reverberant, no music` |

### 1.4 Живые фоны 5 биомов (`--group ambience`, 5 клипов)

| ID | Duration (s) | Influence | Промпт |
|---|---:|---:|---|
| `amb_tavern` | 12.0 | 0.40 | `Warm cozy medieval tavern fireplace crackling gently with very subtle distant wood creaks, seamless ambient soundscape, no music` |
| `amb_training_ruins` | 12.0 | 0.40 | `Soft wind blowing across ancient moss stone ruins with subtle mystical air resonance, seamless ambient soundscape, no music` |
| `amb_arena` | 12.0 | 0.40 | `Night colosseum wind with very distant low torch flicker and subtle tense crowd murmur, seamless ambient soundscape, no music` |
| `amb_clan_hall` | 12.0 | 0.40 | `Grand stone guild hall room tone with gentle wall torch flame and soft cathedral air reverb, seamless ambient soundscape, no music` |
| `amb_mountain` | 12.0 | 0.40 | `High mountain peak dark storm wind with very distant low thunder rumble, seamless ambient soundscape, no music` |

---

## 2. Local DSP Synth Batch (0 кредитов, генерируется `master_audio.py`)

| ID | Группа | Описание |
|---|---|---|
| `boss_*_enrage` (×6) | `bossVoice` | Производный слой ярости из `intro` с +180 cents и саб-насыщением (перекрывается, если положить отдельный `.mp3` в `assets/audio_raw/`) |
| `combat_heal_chime` | `combat` | Тёплый мажорный кристальный аккорд + мягкий свуш исцеления |
| `combat_crit_layer` | `combat` | Плотное саб-тело + высокий металлический акцент крита |
| `combat_weakness_crack` | `combat` | Хлёсткий треск пробитой брони по уязвимости босса |
| `combat_combo_up` | `combat` | Восходящий квинтовый импульс при достижении комбо-тира |
| `combat_player_hit` | `combat` | Глухой удар щита/тела при входящем уроне |
| `combat_low_hp_pulse` | `combat` | Приглушённый двойной пульс сердца (`<25% HP`) |
| `countdown_tick` | `combat` | Короткий военный барабан `3 / 2 / 1` |
| `countdown_fight` | `combat` | Мощный удар тайко + медный акцентированный импульс `FIGHT!` |
| `combat_defeat_toll` | `combat` | Глубокий низкий колокол поражения |
| `dungeon_wave_gong` | `combat` | Ритуальный бронзовый гонг новой волны данжа |
| `chest_card_spin` | `ui` | Свистящий свуш вращения карты редкости |
| `chest_reveal_standard` | `ui` | Яркий аккорд обычного/редкого лута |
| `cat_presenter_chirp` | `ui` | Мягкое игривое «мур/чирп» кота-презентера |
| `app_launch_stinger` | `ui` | Глубокий кинематографический лого-аккорд при входе |
| `class_select_archer` | `ui` | Натяжение и спуск тетивы + свист стрелы |
| `class_select_mage` | `ui` | Мистический арканный всплеск |
| `class_select_swordsman` | `ui` | Звон стального клинка из ножен |
| `class_select_healer` | `ui` | Светлый гармонический хорал |
| `ui_tap` | `ui` | Тактильный деревянно-каменный микро-клик |
| `ui_tab_switch` | `ui` | Мягкий свуш-перелистывание вкладки |
| `ui_error_soft` | `ui` | Мягкий глухой низкий отклик ошибки/нехватки ресурсов |
| `ui_constellation_star` | `ui` | Звонкий кристальный тон созвездия (питч растёт с порядковым номером) |
| `ui_shop_coins` | `ui` | Звон золотых монет в лавке |
| `ui_equip_clank` | `ui` | Уверенный металлический лязг экипировки |
| `ui_quest_claim` | `ui` | Двойной переливчатый звон награды за квест |
| `companion_arcane_guide` | `ui` | Искрящийся арканный перелив Мага |
| `companion_forest_sage` | `ui` | Мягкий деревянный шелест Друида |
| `companion_ignis` | `ui` | Короткий весёлый треск Огонька |
| `companion_guild_herald` | `ui` | Щелчок свитка с печатью Глашатая |
| `companion_frost_slime` | `ui` | Ледяной хрустальный бульк Слайма |
