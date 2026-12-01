# Правило активации: «Создатель РПГ»

При любом обращении пользователя, содержащем:
- **«создатель рпг» / «создателя рпг» / «создателю рпг»**
- **«дизайн рпг» / «дизайн нашего рпг» / «боевые эффекты» / «анимации боёв» / «open-RPGFXS»**

Агент **ОБЯЗАН**:
1. Прочитать и следовать скиллу [sozdatel-rpg/SKILL.md](file:///Users/ilakazdan/Documents/rpg-fitness/.agents/skills/sozdatel-rpg/SKILL.md) и персоне [sozdatel-rpg.md](file:///Users/ilakazdan/Documents/rpg-fitness/.agents/agents/sozdatel-rpg.md).
2. При делегировании использовать субагента `sozdatel-rpg` (`define_subagent` / `invoke_subagent`), передавая ему контекст всех visual/VFX/motion подсистем приложения (`AnimatedBackgroundView.swift`, `UbernaturalMotion.swift`, `ORFXCombatEngine.swift`, `Theme.swift`, `RPGTacticalKit.swift`).
3. Все боевые эффекты добавлять строго через `ORFXEffectCode`, `ORFXStrikeFeed` и `ORFXCombatOverlay`, сохраняя синхронизацию с `orfx_manifest.json`, тактильность `HapticManager` и сборку `xcodebuild`.
