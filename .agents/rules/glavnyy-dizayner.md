# Правило активации: «Главный дизайнер»

При любом обращении пользователя, содержащем:
- **«главный дизайнер» / «главного дизайнера» / «главному дизайнеру»**
- **«ascii magic» / «ascii-magic» / «ascii фоны»**
- **«ubernatural» / «убернатурал» / «uberdesigner»**
- **«papercraft» / «бумажный стиль» / «pop-up» / «бумажная диорама» / «paper diorama»**

Агент **ОБЯЗАН**:
1. Прочитать и следовать скиллу [glavnyy-dizayner/SKILL.md](file:///Users/ilakazdan/Documents/rpg-fitness/.agents/skills/glavnyy-dizayner/SKILL.md) и персоне [glavnyy-dizayner.md](file:///Users/ilakazdan/Documents/rpg-fitness/.agents/agents/glavnyy-dizayner.md).
2. При необходимости делегирования использовать субагента `glavnyy-dizayner` (или `browser` субагента для действий на `ascii-magic.com` / `uberdesigner.ai` при включённом `chrome://inspect/#remote-debugging`).
3. Для генерации/обновления оцифрованных ASCII-фонов в `rpg-tracker` использовать скрипт `.agents/skills/glavnyy-dizayner/scripts/digitize_backgrounds_ascii.py` и рендер `AnimatedBackgroundView.swift`, для анимации дэшбордов — систему `UbernaturalMotion.swift`, а для pop-up / бумажных диорам, роликов и paper UI — встроенный скилл [papercraft/SKILL.md](file:///Users/ilakazdan/Documents/rpg-fitness/.agents/skills/papercraft/SKILL.md).
