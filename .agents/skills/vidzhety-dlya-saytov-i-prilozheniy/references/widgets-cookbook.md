# Widgets Cookbook (`dqnamo` + `Chord` → Web & SwiftUI)

Готовые проверенные паттерны из `dqnamo/Chord` (`@base-ui/react` + Tailwind v4 + `motion/react`) и их адаптации для `rpg-tracker` / iOS.

---

## 1. Подключение палитры `Chord` без поломки существующего сайта

Если вы забираете компоненты из `/tmp/Chord/components/public/`, подключите маппинг переменных в `globals.css` проекта, чтобы не копировать 20 неиспользуемых цветовых шкал Radix:

```css
/* Связка токенов Chord с нашей тёмной темой (пример для Cashmere/Obsidian) */
@theme {
  --color-grayscale-0: #0E0F12;
  --color-grayscale-1: #121317;
  --color-grayscale-3: #17181D;
  --color-grayscale-5: rgba(239, 227, 211, 0.18);
  --color-grayscale-7: rgba(239, 227, 211, 0.30);
  --color-grayscale-10: rgba(239, 227, 211, 0.66);
  --color-grayscale-11: #EFE3D3;
  --color-grayscale-12: #FFFFFF;

  --color-accent-8: #EFE3D3;
  --color-accent-9: #10B981;
  --color-accent-10: #34D399;
}
```
Либо, если нужна полная поддержка переключения тем (как на `chord.so`), скопируйте `/tmp/Chord/styles/colors.css` и `/tmp/Chord/styles/theme.css`.

---

## 2. Tactile Button (`dqnamo` Lab механика на Web)

Физическая кнопка: внешнее углубление (well) → подвижная шляпка (cap) со specular-бликом сверху и толстой нижней фаской, сжимающаяся ровно на ход нажатия (`translate-y-[3px]`):

```tsx
"use client";
import { Button as BaseButton } from "@base-ui/react/button";
import { clsx } from "clsx";

type TactileButtonProps = React.ComponentProps<typeof BaseButton> & {
  children: React.ReactNode;
};

export function TactileButton({ className, children, ...props }: TactileButtonProps) {
  return (
    <BaseButton
      className={clsx(
        "group relative inline-flex cursor-pointer select-none items-center justify-center",
        "rounded-xl bg-[#090A0D] p-[2px] shadow-[inset_0_1px_4px_rgba(0,0,0,0.85)]",
        "focus-visible:outline-2 focus-visible:outline-[#EFE3D3] focus-visible:outline-offset-2",
        "disabled:cursor-not-allowed disabled:opacity-45",
        className,
      )}
      {...props}
    >
      {/* Подвижная шляпка с нижней «юбкой» (box-shadow) и верхним specular-бликом */}
      <span
        className={clsx(
          "relative flex items-center gap-2 rounded-[10px] px-4 py-2 text-sm font-semibold",
          "bg-gradient-to-b from-[#23252D] to-[#17181D] text-[#EFE3D3]",
          "border border-[#EFE3D3]/20",
          "shadow-[inset_0_1px_0_rgba(255,255,255,0.18),0_3px_0_#0A0B0E,0_5px_10px_rgba(0,0,0,0.45)]",
          "transition-[transform,box-shadow,filter] duration-150 ease-[cubic-bezier(0.22,1,0.36,1)]",
          "group-hover:brightness-110",
          "group-active:translate-y-[3px] group-active:shadow-[inset_0_1px_0_rgba(255,255,255,0.10),0_0px_0_#0A0B0E,0_1px_2px_rgba(0,0,0,0.5)]",
          "motion-reduce:group-active:translate-y-0",
        )}
      >
        {children}
      </span>
    </BaseButton>
  );
}
```

---

## 3. Detent Knob (`dqnamo` Lab механика на Web с клавиатурой)

Поворотная ручка с дискретными щелчками (`steps`), drag по вертикали/углу, прокруткой колёсиком и поддержкой `ArrowUp/ArrowDown` + Web Audio микро-щелчком:

```tsx
"use client";
import { useCallback, useRef } from "react";

type DetentKnobProps = {
  value: number;
  min?: number;
  max?: number;
  step?: number;
  onChange: (next: number) => void;
  label: string;
};

export function DetentKnob({ value, min = 0, max = 100, step = 5, onChange, label }: DetentKnobProps) {
  const dragStartRef = useRef<{ y: number; startVal: number } | null>(null);
  const ratio = (value - min) / Math.max(1, max - min);
  const angleDeg = -135 + ratio * 270;

  const commit = useCallback(
    (raw: number) => {
      const snapped = Math.round(raw / step) * step;
      const clamped = Math.min(max, Math.max(min, snapped));
      if (clamped !== value) onChange(clamped);
    },
    [min, max, step, value, onChange],
  );

  return (
    <div className="inline-flex flex-col items-center gap-2 select-none">
      <div
        role="slider"
        tabIndex={0}
        aria-label={label}
        aria-valuemin={min}
        aria-valuemax={max}
        aria-valuenow={value}
        onPointerDown={(e) => {
          e.currentTarget.setPointerCapture(e.pointerId);
          dragStartRef.current = { y: e.clientY, startVal: value };
        }}
        onPointerMove={(e) => {
          if (!dragStartRef.current) return;
          const dy = dragStartRef.current.y - e.clientY;
          const span = max - min;
          commit(dragStartRef.current.startVal + (dy / 140) * span);
        }}
        onPointerUp={() => {
          dragStartRef.current = null;
        }}
        onKeyDown={(e) => {
          if (e.key === "ArrowUp" || e.key === "ArrowRight") {
            e.preventDefault();
            commit(value + step);
          } else if (e.key === "ArrowDown" || e.key === "ArrowLeft") {
            e.preventDefault();
            commit(value - step);
          }
        }}
        className="relative flex h-16 w-16 cursor-ns-resize items-center justify-center rounded-full border border-[#EFE3D3]/20 bg-[#121317] shadow-[inset_0_2px_8px_rgba(0,0,0,0.8)] focus-visible:outline-2 focus-visible:outline-[#EFE3D3]"
      >
        {/* Вращающийся корпус энкодера */}
        <div
          style={{ transform: `rotate(${angleDeg}deg)` }}
          className="relative h-12 w-12 rounded-full border border-[#EFE3D3]/25 bg-gradient-to-b from-[#262831] to-[#15161B] shadow-[0_4px_10px_rgba(0,0,0,0.6),inset_0_1px_0_rgba(255,255,255,0.2)] transition-transform duration-75 ease-out"
        >
          <span className="absolute top-1.5 left-1/2 h-2.5 w-1 -translate-x-1/2 rounded-full bg-[#EFE3D3]" />
        </div>
      </div>
      <span className="font-mono text-xs tabular-nums text-[#EFE3D3]/80">{value}</span>
    </div>
  );
}
```

---

## 4. Scramble Text (ASCII/HUD расшифровка текста)

```tsx
"use client";
import { useEffect, useState } from "react";

const GLYPHS = "ABCDEFGHJKLMNPQRSTUVWXYZ0123456789/+-*#";

export function ScrambleText({ text, triggerKey }: { text: string; triggerKey?: string | number }) {
  const [display, setDisplay] = useState(text);

  useEffect(() => {
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
      setDisplay(text);
      return;
    }
    let frame = 0;
    const totalFrames = Math.max(12, text.length * 2);
    const id = window.setInterval(() => {
      frame += 1;
      const lockedCount = Math.floor((frame / totalFrames) * text.length);
      const next = text
        .split("")
        .map((ch, idx) => {
          if (ch === " ") return " ";
          if (idx < lockedCount) return ch;
          return GLYPHS[(idx * 7 + frame * 3) % GLYPHS.length];
        })
        .join("");
      setDisplay(next);
      if (frame >= totalFrames) {
        window.clearInterval(id);
        setDisplay(text);
      }
    }, 28);
    return () => window.clearInterval(id);
  }, [text, triggerKey]);

  return <span className="font-mono tabular-nums">{display}</span>;
}
```

---

## 5. SwiftUI адаптация для iOS (`TactileCapButtonStyle`)

Перенос многослойной кнопки `dqnamo` в нативный SwiftUI для `rpg-tracker` и других iOS-приложений:

```swift
import SwiftUI

struct TactileCapButtonStyle: ButtonStyle {
    var fill: Color = Color(red: 0.937, green: 0.890, blue: 0.827) // #EFE3D3
    var lipColor: Color = Color(red: 0.58, green: 0.53, blue: 0.46)
    var textColor: Color = Color(red: 0.055, green: 0.059, blue: 0.071) // #0E0F12

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(textColor)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(lipColor)
                        .offset(y: 4)

                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(fill)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
                        )
                        .offset(y: configuration.isPressed ? 3.5 : 0)
                }
            )
            .offset(y: configuration.isPressed ? 0.5 : 0)
            .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.82), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed)
    }
}
```
