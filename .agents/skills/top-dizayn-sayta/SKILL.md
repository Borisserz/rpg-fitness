---
name: top-dizayn-sayta
description: Элитный флагманский стек для создания топовых сайтов и интерактивных лендингов, объединяющий 3 платформы: vgpu (vgpu.sh / vercel-labs/vgpu — WebGPU + WGSL шейдеры), MotionSites (motionsites.ai — 3D/WebGL скролл-сцены и анимированные шаблоны) и übernatural (ubernatural.io / uberdesigner.ai — editorial-типографика, премиальная хореография и Figma/MCP дизайн-системы). Активировать ВСЕГДА при упоминании «топ дизайн сайта», «vgpu», «motion sites», «motionsites», «ubernatural», «uberdesigner», или при задаче сделать сайт уровня Awwwards без AI-слопа.
---

# Топ дизайн сайта (`vgpu` + `MotionSites` + `übernatural`)

Практический playbook: откуда забирать материалы с трёх сайтов, как пошагово переносить (пересаживать) шаблон **MotionSites** в существующий проект и как сверху/снизу накручивать шейдеры **vgpu**, полировку **übernatural** и виджеты **dqnamo** — без AI-слопа, дублей RAF-циклов и поломок сборки.

Технические конфиги (`.wgsl` в Next.js/Vite, React-обёртка `vgpu`, связка скролла) вынесены в [references/grafting-recipes.md](./references/grafting-recipes.md).

---

## 1. Откуда и как реально брать материалы с каждого сайта

| Платформа | Где лежат материалы | Как забрать агенту прямо в проект | Если нет прямого доступа |
|---|---|---|---|
| **MotionSites** (`motionsites.ai`) | Галерея лендингов, 3D Hero, scroll-telling, видео-фоны, MCP | 1) Открыть шаблон на `motionsites.ai` → нажать **Copy Full Prompt** (и при наличии — URL видео/медиа).<br>2) Либо использовать MotionSites MCP/skills, если подключены. | Если `chrome://inspect/#remote-debugging` не включён — попросить пользователя прислать скопированный **Copy Full Prompt** с карточки или включить remote debugging Chrome для `browser` субагента. |
| **vgpu** (`vgpu.sh`, `vercel-labs/vgpu`) | WGSL-шейдеры, `@vgpu/wgsl-std`, примеры, локальный CLI/MCP | 1) Доки и примеры прямо из CLI без клона: `pnpm exec vgpu docs ls`, `npx vgpu examples search "<query>"`, `npx vgpu examples pull <id> --out ./src/shaders`.<br>2) Публичный MCP: `https://vgpu.sh/api/mcp` или локальный `npx vgpu mcp --project-from-cwd`. | Клонировать `https://github.com/vercel-labs/vgpu` в `/tmp/vgpu` и читать `examples/*` + `packages/wgsl-std`. |
| **übernatural / uberdesigner** (`ubernatural.io`, `uberdesigner.ai`) | Дизайн-системы, Vite+React+Figma шаблоны, `uberdesigner-studio` | 1) Подключить MCP `https://uberdesigner.ai/api/mcp` (`claude mcp add --transport http uberdesigner https://uberdesigner.ai/api/mcp` + `/mcp` Authenticate).<br>2) Дополнить кадром из Figma (Figma MCP URL).<br>3) Точечная правка локального сайта через `bogdan239/uberdesigner-studio`. | Попросить экспорт промпта / Figma URL / включённый Chrome DevTools либо применять токены, сетку и `expo-out` кривую из Раздела 4 и [motion-and-ascii-specs.md](../glavnyy-dizayner/references/motion-and-ascii-specs.md). |

> [!IMPORTANT]
> **Главный инсайт по `motionsites.ai`:** это **не ZIP-архивы**, а курируемые **engineering prompts + структура сцен + медиа-ссылки**. Самая частая ошибка — скопировать промпт и затереть весь проект с нуля. Правильный путь: разобрать промпт/сгенерированный каркас на **слои** и **пересадить нужные секции и 3D-компоненты** в наш код, заменив типовые цвета на `übernatural`, а статичные фоны — на `vgpu`.

---

## 2. Как «пересадить» шаблон MotionSites в существующий проект (пошагово)

### Шаг 1. Подготовь наш проект до вставки (чтобы пересадка прошла чисто)
1. Проверь стек в `package.json`: Next.js App Router / Vite + React, версия Tailwind (`v3` vs `v4`), наличие `three`, `@react-three/fiber`, `@react-three/drei`, `motion`, `gsap`, `lenis`.
2. Выдели изолированные папки перед вставкой кода шаблона:
   - `src/components/sections/` — пересаженные секции (`HeroSection.tsx`, `ShowcaseScroll.tsx`, `BentoGrid.tsx`)
   - `src/components/canvas/` — 3D (`HeroScene.tsx`) и WebGPU (`VgpuBackdrop.tsx`)
   - `src/shaders/` — `.wgsl` файлы от `vgpu`

### Шаг 2. Забери шаблон с `motionsites.ai` и разрежь на части
1. Открой нужный шаблон на `motionsites.ai` (выбери категорию: 3D Hero, SaaS, Showcase).
2. Нажми **Copy Full Prompt** (плюс сохрани URL фоновых видео/текстур, если они есть в карточке).
3. Если интегрируешь в **существующий** проект:
   - Загенерируй/вставь компоненты шаблона **во временную ветку или отдельный sandbox-роут `/preview-template`**.
   - **Выкинь оттуда** чужой root `layout.tsx`, чужие сбросы CSS и хардкод-брендинг.
   - **Оставь самое ценное:** геометрию композиции, пропорции отступов, 3D-сцену и scroll-хореографию (`useScroll` / `ScrollTrigger`).
4. **Обязательная гигиена пересаженного 3D-кода из MotionSites:**
   - В Next.js App Router **обязательно** загружай WebGL/Three.js-компоненты через `next/dynamic(..., { ssr: false })` — иначе словишь mismatch гидрации или `window is not defined`.
   - Зафиксируй Pixel Ratio (`dpr={[1, 2]}` или `Math.min(window.devicePixelRatio, 2)`).
   - Пропиши `geometry.dispose()` / `material.dispose()` / `renderer.dispose()` в `useEffect` cleanup при размонтировании роута.

---

## 3. Как привить туда эффекты `vgpu` и полировку `übernatural`

```
┌──────────────────────────────────────────────────────────────────────┐
│ СЛОЙ 3: übernatural / uberdesigner (+ виджеты dqnamo при надобности)│
│ • Токены шрифтов/цветов (4.5:1 AA), сетка 12 колонок, CTA, бейджи   │
│ • Входы ТОЛЬКО по cubic-bezier(0.16, 1, 0.3, 1), никакой «ватности»  │
├──────────────────────────────────────────────────────────────────────┤
│ СЛОЙ 2: Пересаженный каркас MotionSites                             │
│ • Sticky Scroll Showcase, Bento Grid, R3F-объекты на переднем плане │
│ • Единый источник u_scroll (0.0 → 1.0) из Lenis / Motion useScroll  │
├──────────────────────────────────────────────────────────────────────┤
│ СЛОЙ 1: vgpu (vgpu.sh) — фиксированный GPU shader canvas под сайтом │
│ • Удаляем скучный градиент/картинку шаблона, ставим VgpuBackdrop     │
│ • Шейдер реагирует на u_time (clock), u_scroll и u_mouse (с lerp)    │
└──────────────────────────────────────────────────────────────────────┘
```

### Пошаговое совмещение трёх сайтов

1. **Замени подложку MotionSites на живой `vgpu` WGSL-фон:**
   - Установи `pnpm add vgpu` + `@vgpu/wgsl` + `pnpm add -D @webgpu/types`.
   - Настрой импорт `.wgsl` в `next.config.ts` (`@vgpu/wgsl/loader-webpack` + Turbopack rules) или `vite.config.ts` (`@vgpu/wgsl/loader-vite`) — точный код см. в [grafting-recipes.md](./references/grafting-recipes.md).
   - Вытяни готовый пример шейдера как основу: `npx vgpu examples search "noise"` → `npx vgpu examples pull <id> --out ./src/shaders/backdrop`.
   - Помести `<VgpuBackdrop />` как `fixed inset-0 -z-10 pointer-events-none` (или внутри конкретной Hero-секции с `overflow-hidden`) и передавай в `wave.set({ time, scroll, mouseX, mouseY })`.
   - **Критично:** поверх шейдера положи мягкую радиальную/линейную затемняющую вуаль (`bg-gradient-to-b from-black/35 via-transparent to-[#0E0F12]/90`), чтобы текст из Слоя 3 никогда не проваливался по контрасту.

2. **Если в шаблоне MotionSites УЖЕ есть Three.js 3D-объект — не плоди 2 тяжёлых GPU-контекста на одном экране без нужды:**
   - **Вариант А (лучший для FPS):** 3D-объект MotionSites работает внутри одной `<Canvas gl={{ alpha: true }} />` с прозрачным фоном, а под ним крутится лёгкий fullscreen 2D-шейдер `vgpu` (`dpr: [1, 1.5]`) — на одном `requestAnimationFrame` синхронизаторе или с паузой `vgpu`, когда секция вне viewport (`IntersectionObserver`).
   - **Вариант Б (максимальный перформанс):** вообще всё пост-процессинг свечение, шум зерна (grain) и фоновую атмосферу отдать `vgpu`, а в MotionSites оставить только чистую SVG/DOM/CSS scroll-кинематику и `motion/react`.

3. **Переодень типографику, отступы и тайминги в `übernatural` (`uberdesigner.ai`):**
   - Подключи `uberdesigner` MCP или достань токены выбранного шаблона (например, палитру **Cashmere / Obsidian**: `#0E0F12` фон, `#17181D` карточки, `#EFE3D3` основной текст/CTA, 1 акцентирующий цвет).
   - **Вычисти AI-слоп шаблона MotionSites:** убери дефолтные фиолетово-циановые свечения, однотипные светящиеся иконки в каждой Bento-карточке и случайные градиенты.
   - **Перенастрой все кривые движения:**
     - Замени `ease-in-out` и ватные `duration: 1.2s` в пересаженных компонентах на фирменную кривую übernatural **`cubic-bezier(0.16, 1, 0.3, 1)`** (`duration: 0.55–0.8s`).
     - Кнопкам и контролам можно привить физику из соседнего скилла [виджеты для сайтов и приложений](../vidzhety-dlya-saytov-i-prilozheniy/SKILL.md) (`Tactile Button`, `Scramble Text`, `Scroll Fade List`).
   - **Точечная доводка (`uberdesigner-studio`):** если хочешь поправить конкретный блок после сборки, используй `bogdan239/uberdesigner-studio` — кликаешь по элементу в браузере, агент получает точный DOM/компонентный таргет и правит только его без переписывания всей страницы.

---

## 4. Чек-лист перед сдачей сайта

1. **Единый гладкий скролл:** нет одновременно работающих `scroll-behavior: smooth` + `Lenis` + нативного parallax-хэндлера, ломающих друг друга.
2. **Отказоустойчивость WebGPU:** если `!navigator.gpu` (старый Safari/браузер без WebGPU) или включён `prefers-reduced-motion: reduce`, `<VgpuBackdrop />` не кидает uncaught exception — рисует тихий высококонтрастный статичный градиент/CSS-паттерн.
3. **Утечки и вкладка:** при `document.visibilityState === "hidden"` анимация `frameLoop` / Three.js ставится на паузу; при уходе со страницы вызывается `gpu.dispose()`.
4. **Контраст и анти-слоп:** все заголовки над шейдером и 3D-сценой имеют минимум `4.5:1`, нет случайных 3-цветных неоновых градиентов, проверено на мобильном шириной `375px` и десктопе `1440px`.
