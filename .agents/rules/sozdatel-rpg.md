# Правило активации: «Создатель РПГ»

При любом обращении пользователя, содержащем:
- **«создатель рпг» / «создателя рпг» / «создателю рпг»**
- **«дизайн рпг» / «дизайн нашего рпг» / «боевые эффекты» / «анимации боёв» / «open-RPGFXS» / «живые фоны»**

Агент **ОБЯЗАН**:
1. Прочитать и следовать скиллу [sozdatel-rpg/SKILL.md](file:///Users/ilakazdan/Documents/rpg-fitness/.agents/skills/sozdatel-rpg/SKILL.md) и персоне [sozdatel-rpg.md](file:///Users/ilakazdan/Documents/rpg-fitness/.agents/agents/sozdatel-rpg.md).
2. Подключать установленные в `.agents/skills/` модули по задаче: `gamedev-router` + дисциплины (`shader-programming`, `create-game-assets`, `game-feel`, `procedural-gen`, `performance-optimization`, `rpg`), `algorithmic-art` для шумов/потоков и `veo-3` / `veo-3-image-to-video` для бесшовных видео-лупов.
3. При делегировании использовать субагента `sozdatel-rpg` (`define_subagent` / `invoke_subagent`), передавая ему контекст всех visual/VFX/motion подсистем (`AnimatedBackgroundView.swift`, `UbernaturalMotion.swift`, `ORFXCombatEngine.swift`, `Theme.swift`, `RPGTacticalKit.swift`).
4. Не использовать дёрганные вырезки фигур поверх размытых заплаток: люди, огонь, трава и водопады анимируются либо через бесшовный гранично-заблокированный шейдер-варп (`W = 0` на границе), либо через нативные видеолупы `AVPlayerLooper`. Проверять результат через `xcodebuild test` и покадровую проверку в симуляторе.
