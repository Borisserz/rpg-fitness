# Grafting Recipes: `vgpu` + `MotionSites` + `übernatural`

Проверенные конфигурации из репозитория `vercel-labs/vgpu` и практические связки для пересадки в Next.js / Vite проекты.

---

## 1. Подключение `.wgsl` шейдеров (`@vgpu/wgsl`)

### Установка пакетов
```bash
pnpm add vgpu @vgpu/wgsl
pnpm add -D @webgpu/types
```

### TypeScript типы (создай `wgsl-env.d.ts` в корне проекта)
```ts
/// <reference types="@vgpu/wgsl/wgsl-types" />
```

### Next.js >= 15.5 (`next.config.ts`)
```ts
import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  turbopack: {
    rules: {
      "*.wgsl": {
        loaders: ["@vgpu/wgsl/loader-webpack"],
        as: "*.js",
      },
    },
  },
};

export default nextConfig;
```
*(Если используется webpack без Turbopack: `module: { rules: [{ test: /\.wgsl$/, loader: "@vgpu/wgsl/loader-webpack" }] }`.)*

### Vite 5+ (`vite.config.ts`)
```ts
import { wgslVitePlugin } from "@vgpu/wgsl/loader-vite";
import { defineConfig } from "vite";

export default defineConfig({
  plugins: [wgslVitePlugin()],
});
```

---

## 2. Готовый компонент `<VgpuBackdrop />` для подложки под шаблон MotionSites

Этот компонент кладётся на Слой 1 под любую сцену MotionSites, сам реагирует на `scroll` (от `MotionSites` / браузера) и курсор с мягким lerp-сглаживанием, ставится на паузу при скрытии вкладки и безопасно падает в CSS-фоллбэк, если WebGPU недоступен или включён `prefers-reduced-motion`.

```tsx
"use client";

import { useEffect, useRef, useState } from "react";
import { clock, effect, frameLoop, init, surface } from "vgpu";
import backdropShader from "@/shaders/backdrop.wgsl";

type Props = {
  scrollProgressRef?: React.RefObject<number>;
  className?: string;
};

export function VgpuBackdrop({ scrollProgressRef, className = "" }: Props) {
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const [fallbackMode, setFallbackMode] = useState(false);

  useEffect(() => {
    const canvas = canvasRef.current;
    const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    if (!canvas || reduced || typeof navigator === "undefined" || !("gpu" in navigator)) {
      setFallbackMode(true);
      return;
    }

    let disposed = false;
    let stopLoop: (() => void) | undefined;
    let gpuHandle: Awaited<ReturnType<typeof init>> | undefined;

    const mouse = { x: 0.5, y: 0.5, tx: 0.5, ty: 0.5 };
    const onPointerMove = (e: PointerEvent) => {
      mouse.tx = e.clientX / Math.max(1, window.innerWidth);
      mouse.ty = e.clientY / Math.max(1, window.innerHeight);
    };
    window.addEventListener("pointermove", onPointerMove, { passive: true });

    (async () => {
      try {
        gpuHandle = await init();
        if (disposed) {
          gpuHandle.dispose();
          return;
        }

        const targetSurface = surface(gpuHandle, canvas, { dpr: [1, 1.75] });
        const fx = effect(gpuHandle, backdropShader, {
          set: { time: 0, scroll: 0, mouseX: 0.5, mouseY: 0.5 },
        });
        const timer = clock(gpuHandle);

        const loopHandle = frameLoop(gpuHandle, (frame) => {
          if (document.visibilityState === "hidden") return;
          mouse.x += (mouse.tx - mouse.x) * 0.08;
          mouse.y += (mouse.ty - mouse.y) * 0.08;

          const scrollVal =
            scrollProgressRef?.current ??
            window.scrollY / Math.max(1, document.body.scrollHeight - window.innerHeight);

          fx.set({
            time: timer.time,
            scroll: scrollVal,
            mouseX: mouse.x,
            mouseY: mouse.y,
          });
          frame.pass(targetSurface, fx);
        });

        stopLoop = () => loopHandle.stop();
      } catch {
        setFallbackMode(true);
      }
    })();

    return () => {
      disposed = true;
      window.removeEventListener("pointermove", onPointerMove);
      stopLoop?.();
      gpuHandle?.dispose();
    };
  }, [scrollProgressRef]);

  if (fallbackMode) {
    return (
      <div
        aria-hidden
        className={`pointer-events-none fixed inset-0 -z-10 bg-[radial-gradient(ellipse_at_top,#1f222b_0%,#0E0F12_68%)] ${className}`}
      />
    );
  }

  return (
    <canvas
      ref={canvasRef}
      aria-hidden
      className={`pointer-events-none fixed inset-0 -z-10 h-full w-full ${className}`}
    />
  );
}
```

> [!NOTE]
> Сверь доступные опции `frameLoop(gpu, cb, opts)` (например, пауза/тайминг) по локальной документации установленной версии через `pnpm exec vgpu docs find frameLoop`.

---

## 3. Проброс скролла из MotionSites (Motion `useScroll` → `vgpu`)

Чтобы `vgpu` и секции `MotionSites` дышали как единый организм без лишних React ре-рендеров:

```tsx
"use client";
import { useScroll } from "motion/react";
import { useEffect, useRef } from "react";
import { VgpuBackdrop } from "@/components/canvas/VgpuBackdrop";

export function TopDesignShell({ children }: { children: React.ReactNode }) {
  const { scrollYProgress } = useScroll();
  const scrollRef = useRef(0);

  useEffect(() => {
    return scrollYProgress.on("change", (latest) => {
      scrollRef.current = latest;
    });
  }, [scrollYProgress]);

  return (
    <div className="relative min-h-screen bg-[#0E0F12] text-[#EFE3D3] antialiased selection:bg-[#EFE3D3] selection:text-[#0E0F12]">
      <VgpuBackdrop scrollProgressRef={scrollRef} />
      {/* Вуаль защиты контраста текста по принципу übernatural */}
      <div
        aria-hidden
        className="pointer-events-none fixed inset-0 -z-[5] bg-gradient-to-b from-black/35 via-transparent to-[#0E0F12]/90"
      />
      <main className="relative z-10">{children}</main>
    </div>
  );
}
```

---

## 4. Токены и кривые `übernatural` для перекраски шаблонов MotionSites

Когда копируешь шаблон с `motionsites.ai`, замени его случайные градиенты и линейные анимации на этот базовый пресет:

```tsx
// motion-presets.ts (übernatural standard)
export const UBER_EASE = [0.16, 1, 0.3, 1] as const;

export const uberReveal = (index = 0) => ({
  initial: { opacity: 0, y: 20, filter: "blur(6px)" },
  whileInView: { opacity: 1, y: 0, filter: "blur(0px)" },
  viewport: { once: true, amount: 0.2 },
  transition: {
    duration: 0.68,
    delay: Math.min(index * 0.06, 0.36),
    ease: UBER_EASE,
  },
});
```

```css
/* Памятка палитры anti-slop (если проект в тёмной эстетике übernatural) */
:root {
  --bg-canvas: #0E0F12;
  --surface-card: #17181D;
  --surface-chip: #121317;
  --border-warm: rgba(239, 227, 211, 0.16);
  --text-primary: #EFE3D3;
  --text-muted: rgba(239, 227, 211, 0.62);
}
```
