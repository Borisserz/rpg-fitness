# PixelFX & Browser Game Loop Pipeline

Реальные проверенные приёмы из `patch-gg/pixelfx` и готовый game-loop шаблон с fixed timestep, freeze-on-hit (hitstop) и тряской камеры.

---

## 1. CLI-шпаргалка `patch-gg/pixelfx`

Запускать из корня клонированного `/tmp/pixelfx` (зависимости не требуются — только Node 18+; для `--gif`/`--mp4` опционально `ffmpeg`):

```bash
# 1. Поиск готовых эффектов
node tools/list.mjs fire
node tools/list.mjs slash loop

# 2. Предпросмотр контакт-листа (сохранит records/<id>/contact.png)
node tools/render.mjs ice/frost-nova
node tools/render.mjs moves/fireball-throw --gif
node tools/render.mjs fire/torch --gif --opts '{"palette":["#102","#215","#43a","#8cf","#cff","#fff"]}'

# 3. Просмотр «отыгранного» удара с персонажем (12 fps полоса)
node tools/act.mjs melee/sword-slash

# 4. Создание нового эффекта, проверка качества и экспорт
node tools/new.mjs arcane/void-lance          # добавь --loop для цикличных эффектов
node tools/check.mjs arcane/void-lance        # проверка границ, швов, тайминга, запрета Math.random
node tools/render.mjs arcane/void-lance --sheet
node tools/act.mjs melee/sword-slash --sheet  # запечь вместе с персонажем
```

### Основные категории в `pixelfx` (244 эффекта)
- `moves` (12 полных атак от замаха до восстановления: `arrow-shot`, `dash-strike`, `earth-stomp`, `fireball-throw`, `ground-pound`, `holy-smite`…)
- `fire`, `explosions`, `water`, `ice`, `lightning`, `sci-fi`, `melee`, `impacts`, `projectiles`, `spawn-death`, `arcane`, `holy`, `shadow`, `status`, `nature`, `weather`, `ui`, `pickups`, `transitions`, `critters`.

---

## 2. Готовый игровой цикл с `pixelfx` (`fixed timestep` + `hitstop` + `camera shake`)

```ts
import { clearFrame, composite, createAct, createFrame, createFx } from "pixelfx";
import * as frostNova from "pixelfx/fx/ice/frost-nova";
import * as swordSlash from "pixelfx/fx/melee/sword-slash";

const W = 320;
const H = 180;
const FIXED_DT = 1 / 60;

export function startPixelGame(canvas: HTMLCanvasElement) {
  canvas.width = W;
  canvas.height = H;
  canvas.style.imageRendering = "pixelated";

  const ctx = canvas.getContext("2d")!;
  ctx.imageSmoothingEnabled = false;

  const frame = createFrame(W, H);
  const imageData = ctx.createImageData(W, H);
  const bg = [14, 15, 18, 255]; // #0E0F12 в RGBA

  const activeFx: Array<ReturnType<typeof createFx>> = [];
  const activeActs: Array<ReturnType<typeof createAct>> = [];

  let hitstopRemaining = 0;
  let shakeTime = 0;
  let shakeAmp = 0;

  // Пример спавна классового удара или заклинания с перекраской
  function spawnSpell(x: number, y: number, flip = false) {
    const fx = createFx(frostNova, {
      x,
      y,
      flip,
      palette: ["#102", "#215", "#43a", "#8cf", "#cff", "#fff"],
    });
    activeFx.push(fx);
  }

  function spawnMeleeAct(x: number, y: number, flip = false) {
    const act = createAct(swordSlash, { x, y, flip });
    activeActs.push(act);
    // Привязка внешнего hitstop по данным удара (если нужно)
    const firstHit = swordSlash.act?.hits?.[0];
    if (firstHit?.amp) {
      shakeAmp = Math.max(shakeAmp, firstHit.amp);
      shakeTime = Math.max(shakeTime, firstHit.shake ?? 0.16);
    }
  }

  let acc = 0;
  let last = performance.now();
  let rafId = 0;

  function stepFixed(dt: number) {
    if (shakeTime > 0) shakeTime = Math.max(0, shakeTime - dt);

    // Во время hitstop (заморозка контакта) мир замирает для сочности удара
    if (hitstopRemaining > 0) {
      hitstopRemaining = Math.max(0, hitstopRemaining - dt);
      return;
    }

    // updateEntities(dt);
    for (let i = activeFx.length - 1; i >= 0; i--) {
      activeFx[i].update(dt);
      if (activeFx[i].done()) activeFx.splice(i, 1);
    }
    for (let i = activeActs.length - 1; i >= 0; i--) {
      activeActs[i].update(dt);
      if (activeActs[i].done()) activeActs.splice(i, 1);
    }
  }

  function renderFrame() {
    clearFrame(frame);

    for (const fx of activeFx) fx.draw(frame, "back");
    for (const act of activeActs) act.draw(frame);
    // drawCustomCharacters(frame);
    for (const fx of activeFx) fx.draw(frame, "front");

    composite(frame, imageData.data, bg);

    // Сдвиг камеры от shake (act.shake или внешний shakeTime)
    let sx = 0;
    let sy = 0;
    for (const act of activeActs) {
      sx += act.shake[0];
      sy += act.shake[1];
    }
    if (shakeTime > 0) {
      sx += Math.round((Math.random() * 2 - 1) * shakeAmp);
      sy += Math.round((Math.random() * 2 - 1) * shakeAmp);
    }

    ctx.clearRect(0, 0, W, H);
    ctx.putImageData(imageData, Math.round(sx), Math.round(sy));
  }

  function loop(now: number) {
    const rawDt = Math.min(0.05, (now - last) / 1000);
    last = now;
    acc += rawDt;

    while (acc >= FIXED_DT) {
      stepFixed(FIXED_DT);
      acc -= FIXED_DT;
    }
    renderFrame();
    rafId = requestAnimationFrame(loop);
  }

  rafId = requestAnimationFrame(loop);

  return {
    spawnSpell,
    spawnMeleeAct,
    triggerHitstop: (sec = 0.06, amp = 3) => {
      hitstopRemaining = sec;
      shakeTime = 0.16;
      shakeAmp = amp;
    },
    destroy: () => cancelAnimationFrame(rafId),
  };
}
```

---

## 3. Интеграция Sprite Sheet из `pixelfx` в `ORFXCombatEngine` (`rpg-tracker` iOS)

Если нужно добавить новый пиксельный эффект из `pixelfx` прямо в iOS-бои `rpg-tracker`:
1. Экспортируй лист в `/tmp/pixelfx`: `node tools/render.mjs moves/holy-smite --sheet`.
2. Возьми `records/moves/holy-smite/holy-smite.png` и `holy-smite.json`.
3. Сконвертируй JSON кадров (`frames[].frame {x, y, w, h}` и `duration`) в запись формата `orfx_manifest.json` (`x, y, w, h, startMs, durationMs`) и добавь кейс в `ORFXEffectCode` в `ORFXCombatEngine.swift`.
4. `ORFXStrikeView` уже использует `.interpolation(.none)`, поэтому экспорт из `pixelfx` встанет идеально ровно по пиксельной сетке!
