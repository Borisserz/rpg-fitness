# Правило активации: «Game» (`patch.gg`)

При любом обращении пользователя, содержащем:
- **«game» (в контексте разработки игры)**, **«создай игру»**, **«браузерная игра»**, **«мод»**
- **«patch» / «patch.gg» / «pch» / «pixelfx» / «patch.gg/api/mcp»**

Агент **ОБЯЗАН**:
1. Прочитать [game/SKILL.md](file:///Users/ilakazdan/Documents/rpg-fitness/.agents/skills/game/SKILL.md).
2. Использовать экосистему `patch.gg` (`pch` CLI, MCP `https://patch.gg/api/mcp`) для сборки/паблишинга игр и `patch-gg/pixelfx` для детерминированной генерации, перекраски и экспорта пиксельных VFX-эффектов в sprite sheet + JSON.
