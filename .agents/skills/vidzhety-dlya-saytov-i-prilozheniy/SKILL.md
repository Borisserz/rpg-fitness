---
name: vidzhety-dlya-saytov-i-prilozheniy
description: Библиотека тактильных, физических и микровзаимодействующих виджетов для сайтов и мобильных приложений на базе dqnamo.com (JP / Lab) и open-source пакета dqnamo/Chord. Активировать ВСЕГДА при упоминании «виджеты для сайтов и приложений», «dqnamo», «Chord», «тактильные кнопки», «detent knob», «tactile ui», «виджеты», «микровзаимодействия» или при проектировании физических UI-элементов и панелей управления для Web (React/Next.js/Tailwind/Base UI) и iOS (SwiftUI).
---

# Виджеты для сайтов и приложений (`dqnamo.com` + `dqnamo/Chord` + `21st.dev`)

Практический playbook: откуда физически вытаскивать виджеты от **JP (`@dqnamo`)**, как пересаживать их в существующий сайт (Next.js / React / Vite) или iOS SwiftUI приложение (`rpg-tracker` и др.) и как встраивать поверх сцен из `top-dizayn-sayta`.

Готовые сниппеты для Web и SwiftUI вынесены в [references/widgets-cookbook.md](./references/widgets-cookbook.md).

---

## 1. Откуда конкретно забирать стафф (3 реальных источника)

| Источник | Что там лежит | Как забрать в проект по шагам |
|---|---|---|
| **GitHub `dqnamo/Chord`** (`https://github.com/dqnamo/Chord` / `chord.so`) | **53 базовых компонента** в `components/public/` (`Button`, `ButtonGroup`, `Switch`, `Tabs`, `Slider`, `NumberField`, `Meter`, `InputOTP`, `ScrollArea`, `Combobox`, `Dialog`, `Drawer`, `Tooltip` и др.) + **спец-виджеты**: `components/ScrollFadeList.tsx`, `components/GradientBlinds.tsx` (WebGL-шторы на `ogl`), `components/dqnamo/FloatingPanel.tsx` (магнитное перетаскивание в углы экрана). | **Это copy-paste система, а не npm-реестр shadcn.** Клонируй в `/tmp/Chord` (`git clone --depth 1 https://github.com/dqnamo/Chord /tmp/Chord`), скопируй нужные `.tsx` из `components/public/` + нужные переменные из `styles/colors.css` и `styles/theme.css`. Для локального просмотра витрины можно запустить `npm install && npm run dev` на `localhost:3000`. |
| **Каталог `21st.dev` (`@dqnamo`)** | Готовые интерактивные виджеты с демками: `Dynamic Button` (кнопка с морфингом состояния `ButtonContent`), `Animated Banner`, `Scroll Fade List`, `Scramble Text`. | Открыть карточку компонента от `@dqnamo` на `21st.dev` → вкладка **Code / Prompt** → скопировать `.tsx` + установить зависимости (`motion`, `@base-ui/react`, `lucide-react`) → перенести в `src/components/widgets/` и заменить цвета/шрифты на токены проекта. |
| **Лаборатория `dqnamo.com` (Lab)** | Приборные эксперименты без открытого npm-пакета: `Tactile Button`, `Detent Knob` (крутилка со щелчками), `Cassette Audio Player`, `Agent Dock`, `Model Selector`, `Logo Trace Loader`, `Iridescent Foil`, `Hold-to-Confirm`, `Receipt Printer`. | В Lab на `dqnamo.com` не всегда есть кнопка Copy Code. Если включён Chrome remote debugging (`chrome://inspect/#remote-debugging`), инспектируй разметку/стили через `browser` субагента; в остальных случаях собирай 1-в-1 по послойной архитектуре и рецептам из [widgets-cookbook.md](./references/widgets-cookbook.md). |

---

## 2. Пошаговая пересадка виджетов `Chord` / `dqnamo` в наш сайт

### Шаг 1. Поставь реальный стек зависимостей `Chord` (только нужные)
По `Chord/package.json`, реальные библиотеки там такие:
```bash
npm install @base-ui/react class-variance-authority motion clsx tailwind-merge
# Опционально (если берёшь иконки / темы / WebGL-эффекты Chord):
npm install @phosphor-icons/react @radix-ui/colors next-themes ogl
```
> [!WARNING]
> Обрати внимание на точное имя пакета Base UI в `Chord`: **`@base-ui/react`** (например, `import { Button } from "@base-ui/react/button"`, `import { Switch } from "@base-ui/react/switch"`, `import { Tabs } from "@base-ui/react/tabs"`). Не используй устаревшее `@base-ui-components/react`.

### Шаг 2. Перенеси хелпер `cn` и минимум токенов цвета (без затирания всей темы сайта!)
1. Создай/проверь `helpers/classname-helper.ts` (`clsx` + `tailwind-merge`).
2. Скопированный файл из `Chord/components/public/` по умолчанию использует Tailwind-классы `grayscale-0..12`, `accent-1..12` и кривую `ease-[cubic-bezier(0.23,1,0.32,1)]`.
3. **Не копируй все 20 шкал `@radix-ui/colors/*.css` целиком, если у нас уже есть дизайн-система!** Вместо этого выбери **1 серую шкалу** (например `slate` или `sand`) и **1 акцент** (например `gold` или `teal`), либо перемапь `--color-grayscale-*` и `--color-accent-*` в `globals.css` прямо на переменные нашего проекта (например `#0E0F12`, `#17181D`, `#EFE3D3`).

### Шаг 3. Адаптируй и встрой виджет
- **Кнопка `Button` + `ButtonContent`:** используй встроенный `AnimatePresence mode="wait"` из `Chord/Button.tsx` для плавного переключения `Idle -> Saving... -> Saved` без дёргания ширины; добавь физическую нижнюю кромку (`border-b-2 active:translate-y-[2px]` или `3px` «юбку» с тенью) для ощущения нажатия клавиши.
- **Списки `ScrollFadeList`:** бери готовый приём из `Chord/components/ScrollFadeList.tsx` — CSS mask на `--scroll-area-overflow-y-start / end` поверх `@base-ui/react/scroll-area` (края плавно растворяются только тогда, когда контент реально скроллится!).
- **Плавающие панели `FloatingPanel` (`Agent Dock`):** переноси логику `getClosestCorner()` + `PointerEvent` из `Chord/components/dqnamo/FloatingPanel.tsx`, отключая drag при клике на дочерние кнопки/input/switch.

---

## 3. Протокол перевода виджетов на iOS / SwiftUI (`rpg-tracker` и др.)

1. **Философия слоёв в SwiftUI:**
   - **Tactile Button:** `ButtonStyle`, где верхняя «шляпка» (face с 1pt верхним светлым штрихом `.white.opacity(0.22)`) сдвинута на `y: -3` относительно нижней «юбки», а при `configuration.isPressed` сдвигается в `y: 0` за `120ms` (`response: 0.24, dampingFraction: 0.85`) + `HapticManager.light()`.
   - **Detent Knob:** `DragGesture(minimumDistance: 0)` по углу + разбиение на `steps` (например, 12–24 деления), триггер `.sensoryFeedback(.selection, trigger: currentStep)` при переходе порога и `.monospacedDigit()` + `.contentTransition(.numericText())` для цифр.
   - **Dynamic Button:** контейнер с `.animation(.spring(response: 0.34, dampingFraction: 0.82), value: state)` и `.transition(.opacity.combined(with: .scale(scale: 0.94)))`.
   - **Hold-to-Confirm:** `LongPressGesture` + `TimelineView` кольцевой обводки прогресса и `.sensoryFeedback(.impact(flexibility: .solid), trigger: confirmed)`.
   - **Iridescent Foil / Receipt:** для фольги на iOS вместо курсора привязывай угол перелива к наклону телефона (CoreMotion или `DragGesture`), а для чека используй зубчатый `Path` по нижнему краю.

---

## 4. Как совмещать виджеты `dqnamo` со стеком `top-dizayn-sayta`

1. **Поверх `vgpu` / `MotionSites`:** виджеты `Agent Dock`, `Model Selector`, `Detent Knob`, `Tactile Button` живут на **Слое 3** (`z-20` или `z-30`).
2. **Обязательно `pointer-events-none` на слое 1 (`VgpuBackdrop`)** и явный `backdrop-blur-md` с тонкой `1px` обводкой на плавающем доке — тогда полупрозрачный шейдер мягко просвечивает сквозь панель управления, а физические кнопки остаются контрастными.
3. **Синхронизация звука и Web Audio:** если в `Detent Knob` или `Cassette Player` есть щелчок/звук, инициализируй `AudioContext` только после первого `pointerdown` пользователя (иначе браузер заблокирует звук) и обязательно добавь кнопку mute.
4. **Доступность:** каждый кастомный виджет должен реагировать на клавиатуру (`ArrowUp/Down/Left/Right`, `Space`, `Enter`), иметь `aria-label` / `aria-valuetext` и уважать `useReducedMotion()` / `@Environment(\.accessibilityReduceMotion)`.
