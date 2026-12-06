---
name: game
description: Разработка, прототипирование, пиксельные VFX и публикация браузерных и инди-игр на платформе Patch (patch.gg) с помощью CLI pch (@patchgg/cli), procedural VFX библиотеки patch-gg/pixelfx и MCP-сервера https://patch.gg/api/mcp. Активировать ВСЕГДА при упоминании «game», «patch», «patch.gg», «pixelfx», «pch» или при создании браузерных игр, ремиксов, модов и процедурных спрайт-VFX.
---

# Game (`patch.gg` + `pch` CLI + `pixelfx` + Patch MCP)

Практический playbook: откуда забирать игры-доноры и ассеты на **Patch (`patch.gg`)**, как делать ремиксы чужих игр, как настраивать процедурные пиксель-арт эффекты **`patch-gg/pixelfx`** (в коде или экспортом sprite sheet) и как собирать сочный game loop.

Готовые сниппеты движка (fixed timestep + hitstop + shake + runtime `pixelfx`) и CLI-справочник вынесены в [references/pixelfx-and-canvas-pipeline.md](./references/pixelfx-and-canvas-pipeline.md).

---

## 1. Откуда брать игры, моды и ассеты в экосистеме Patch

| Ресурс | Что там есть | Как реально забрать в работу |
|---|---|---|
| **Платформа `patch.gg`** | Открытые браузерные игры и моды ПК-игр (каждый проект — Git-репозиторий, созданный людьми или агентами). | 1) Найти игру-донор на `patch.gg` → `pch clone <repo>` (или `git clone`) к себе на диск.<br>2) Либо создать новый проект с нуля через `pch init` (`patch.json` настроится сам). |
| **`pch` CLI (`@patchgg/cli`)** | Консольное управление проектом, авторизацией, агентом и деплоем. | `npm i -g @patchgg/cli` (или `curl -fsSL https://patch.gg/install.sh \| sh`) → `pch login` → `pch agent install` (привяжет MCP и скиллы для Cursor/Claude). |
| **Patch MCP (`https://patch.gg/api/mcp`)** | Streamable HTTP MCP для агента: поиск ассетов, генерация 2D/3D моделей (в т.ч. облачный Blender pipeline) и публикация. | Подключить MCP endpoint (`OAuth` или `Authorization: Bearer pch_...`) → вызывать прямо из чата при генерации персонажей, пропсов и сцен. |
| **`patch-gg/pixelfx`** (`MIT`, 0 зависимостей) | **244 процедурных JS-эффекта** в 21 категории + **12 полных атак (`moves`)** и **61 «отыгранное» действие (`acts`)** с анимацией тела, заморозкой при ударе и тряской. | `git clone --depth 1 https://github.com/patch-gg/pixelfx /tmp/pixelfx` или `npm i github:patch-gg/pixelfx`. Каталог в `docs/CATALOG.md`, исходники в `src/fx/<cat>/<name>.js`. |

---

## 2. Три основных сценария работы

### Сценарий А: Сделать ремикс игры с `patch.gg` (открыть → клонировать → переделать → залить)
1. **Забери игру:** выбери открытый проект/игру-прототип на `patch.gg` и выполни `pch clone <repo>` (либо `git pull` для обновления).
2. **Изучи конфиги и баланс:** открой `patch.json`, константы физики, волны врагов и рендер-цикл.
3. **Замени и прокачай стафф:**
   - Вычисти чужой баланс/тексты в отдельный `config.ts`.
   - Замени слабые или плоские эффекты на `pixelfx` (в т.ч. перекрашенные под новую палитру, без единой правки самого эффекта!).
   - Добавь **game feel** («сок»): hitstop, camera shake, мигание спрайта, звуковой синтез / сэмплы.
   - При необходимости догенерируй новые 2D/3D ассеты через `https://patch.gg/api/mcp`.
4. **Публикация:** на локально проверенном билде вызови `pch publish` (только с подтверждения пользователя, так как публикация делает игру публичной; учти, что верификация/playtest на сайте может требовать десктопный клиент Patch Desktop — не обходи эту проверку, а честно предупреди пользователя).

### Сценарий Б: Подключить `pixelfx` напрямую в браузерную JS/TS-игру (Phaser / Canvas / Three.js)
1. **Найди готовый эффект до того, как писать свой:**
   ```bash
   node /tmp/pixelfx/tools/list.mjs frost
   node /tmp/pixelfx/tools/render.mjs ice/frost-nova   # создаст contact.png
   ```
   **Обязательно посмотри на сгенерированный `records/ice/frost-nova/contact.png` глазами (через `read_file`)!**
2. **Встрой 2-слойный рендер в игру (`createFx` / `createAct`):**
   - Кадр `pixelfx` имеет **два буфера**: `color` (пиксели + дизеринг) и `light` (аддитивное свечение).
   - Вызов за тик: `fx.update(dt)` → `clearFrame(frame)` → `fx.draw(frame, "back")` → **твои персонажи** → `fx.draw(frame, "front")` → `composite(frame, img.data, bg)` → `ctx.putImageData(img, 0, 0)`.
   - Для полной атаки с замахом, заморозкой кадра (freeze-frame) и тряской камеры используй `createAct(...)` и бери `[sx, sy] = act.shake`, либо читай тайминги `slash.act` (`windup`, `recovery`, `hits`) для своего персонажа!
   - Подробнее готовый код см. в [pixelfx-and-canvas-pipeline.md](./references/pixelfx-and-canvas-pipeline.md).
3. **Перекраска без правки исходников:** передавай любую готовую рампу `PAL.*` (`fire`, `ice`, `volt`, `holy`, `shadow`, `poison`, `gold`, `cyber`, `matrix` из `src/core/color.js`) или свой массив hex-цветов `[dark, ..., bright]` прямо в `opts.palette`!

### Сценарий В: Экспортировать эффекты в Sprite Sheet под сторонний движок (Godot, Unity, iOS `rpg-tracker`, Bevy)
1. **Один эффект / вся категория / с телом персонажа:**
   ```bash
   # Только эффект (прозрачный PNG + Aseprite/Phaser JSON)
   node tools/render.mjs ice/frost-nova --sheet

   # Перекрашенный на лету
   node tools/render.mjs fire/torch --sheet --opts '{"palette":["#102","#215","#43a","#8cf","#cff","#fff"]}'

   # Целая категория или вся библиотека
   node tools/render.mjs melee --sheet
   node tools/sheets.mjs

   # Эффект + анимация персонажа запечённые вместе
   node tools/act.mjs melee/sword-slash --sheet
   ```
2. **Правила импорта (критично!):**
   - Фильтрация строго **nearest-neighbor** (`imageSmoothingEnabled = false` / `image-rendering: pixelated` / `.interpolation(.none)` в SwiftUI `rpg-tracker`) и без сжатия.
   - Опорная точка и FPS лежат в `meta.pixelfx` (`pivot`, `fps`, `loop`, `columns`, а для `act` — ещё и `windup`, `recovery`, `hits[].t` & `freeze`).

---

## 3. Цикл создания нового уникального VFX (метод Patch + Hugo Duprez)

Никогда не оставляй однопроходный пиксель-арт эффект «как получилось»:
1. `node tools/new.mjs <category>/<name>` (для цикличного добавь `--loop`) → лучше сделать 2–3 разных варианта (`-a`, `-b`).
2. `node tools/render.mjs <category>/<name>` (и `--gif` / `--mp4` для проверки в динамике).
3. **Открой PNG/GIF и оцени критически:**
   - Каша на 1x масштабе? → Меньше цветов, чёткий силуэт, один центр внимания.
   - Ватный / медленный удар? → `ease.outQuart` / `outExpo` + 1–2 белых hero-кадра на пике удара + короче хвост.
   - Шахматная сетка в дыму/огне? → Использовать полупрозрачные частицы `SMOKE` / `VAPOUR` / `DUST` или `p.disc`.
   - Шов в цикле? → Использовать `cycle`, `loopNoise(phase)`, `sin(phase * TAU * n)`.
4. `node tools/check.mjs <category>/<name>` — прогони авто-линтер перед экспортом (ловит вылет за края, незавершённый one-shot, швы цикла, `Math.random` и медленные кадры).

---

## 4. Комбинирование с другими нашими скиллами
- **HUD и меню браузерной игры:** бери `Tactile Button`, `Hold-to-Confirm`, `Scramble Text` (для комбо/очков) и `Detent Knob` (громкость/сложность) из [vidzhety-dlya-saytov-i-prilozheniy](../vidzhety-dlya-saytov-i-prilozheniy/SKILL.md).
- **Шейдерные пост-эффекты экрана (CRT / bloom / водный фон):** подключай лёгкий `vgpu` проход поверх Canvas из [top-dizayn-sayta](../top-dizayn-sayta/SKILL.md).
- **Перенос сгенерированных VFX в iOS `rpg-tracker`:** экспортируй `--sheet`, подключи кадры и тайминг в `ORFXAssetStore` по стандарту [sozdatel-rpg](../sozdatel-rpg/SKILL.md).

---

## 5. Стандарты геймплея для любой игры
1. **Геймплей на 1-м экране:** мгновенный старт (`Play` / `Space`), управление показано визуально прямо на арене без стен текста.
2. **Фиксированный timestep:** физика тикает по `FIXED_DT = 1/60` с аккумулятором (одинаковая скорость на 60Hz и 120Hz/ProMotion).
3. **Чёткий pixel-art масштаб:** `ctx.imageSmoothingEnabled = false`, CSS `image-rendering: pixelated`.
4. **Конфиг-баланс вынесен наружу:** `gameConfig.ts` содержит HP, урон, скорость, палитры и тайминги для удобного ремикса.
