# App Store Metadata & ASO Guide — FitRPG (v2.0, Build 6)

Полный, готовый к копированию в **App Store Connect** пакет ASO и метаданных для FitRPG (`Bundle ID: com.borisdev.rpg-tracker`, `App Store ID: 6785639478`, Universal `iPhone + iPad / TARGETED_DEVICE_FAMILY = "1,2"`).

## Быстрые ссылки на готовые ассеты
- **Папка для загрузки в App Store Connect (все 36 скриншотов, RGB без альфы):** `marketing/ASC-UPLOAD/`
  - iPhone 6.9" (`1320×2868`) EN (9 шт.): `marketing/ASC-UPLOAD/iphone-6.9/en/`
  - iPhone 6.9" (`1320×2868`) RU (9 шт.): `marketing/ASC-UPLOAD/iphone-6.9/ru/`
  - iPad 13" (`2064×2752`) EN (9 шт.): `marketing/ASC-UPLOAD/ipad-13/en/`
  - iPad 13" (`2064×2752`) RU (9 шт.): `marketing/ASC-UPLOAD/ipad-13/ru/`
- **Баннеры (шапка + поиск, clean art + брендированные RU/EN):** `marketing/banners/`
  - Шапка (Apple Promotional Artwork 4:1): `marketing/banners/header_banner_clean_4320x1080.png`
  - Шапка (16:9 clean / RU / EN): `header_banner_clean_1920x1080.png`, `header_banner_ru_1920x1080.png`, `header_banner_en_1920x1080.png`
  - Поиск / промо-карточка (16:9 clean / RU / EN): `search_banner_clean_1920x1080.png`, `search_banner_ru_1920x1080.png`, `search_banner_en_1920x1080.png`

---

## Категории, монетизация и ссылки в App Store Connect

- **Primary Category:** `Health & Fitness` (`Здоровье и фитнес`)
- **Secondary Category:** `Games → Role Playing` (`Игры → Ролевые`)
- **Age Rating:** `9+` (Infrequent/Mild Cartoon or Fantasy Violence; Unrestricted Web Access = `No`; Gambling = `No`)
- **Monetization:** 100% Free — **0 IAP, 0 подписок, 0 StoreKit paywalls**. *(В текстах App Store не использовать слова `"free"` / `"бесплатно"` / `"#1"` / медицинские обещания — Apple за это режет.)*
- **Support URL:** `https://borisserz.github.io/fitrpg-legal/support.html`
- **Privacy Policy URL:** `https://borisserz.github.io/fitrpg-legal/privacy.html`
- **Terms of Use URL:** `https://borisserz.github.io/fitrpg-legal/terms.html`
- **App Review Notes:** скопировать целиком из [`docs/APP_STORE_REVIEW_NOTES.md`](docs/APP_STORE_REVIEW_NOTES.md)

---

## ASO-матрица по локалям (0 дублей слов, точные лимиты Apple)

> **Стратегия кросс-индексации Apple App Store:**
> - В США индексируются **одновременно** `English (U.S.)` + `Spanish (Mexico)` — это даёт **+160 дополнительных символов** ключей для US-выдачи!
> - В СНГ и Европе `Russian` + `Ukrainian` + `English (U.K.)` максимально расширяют семантику по фитнесу, тренировкам дома, калистенике и RPG.

### 1. Russian (`ru`) — Основная СНГ / РФ локаль
- **Название (`29/30`):** `FitRPG: Фитнес РПГ Тренировки`
- **Подзаголовок (`29/30`):** `Камера ИИ, Боссы, Кланы и ПвП`
- **Ключевые слова (`99/100`, без пробелов):** `спорт,упражнения,приседания,отжимания,подтягивания,брусья,счетчик,арена,герой,квест,подземелье,игра`
- **Промо-текст (`162/170`):** `Превращайте приседания, отжимания, турник и брусья в силу героя: ИИ-камера на устройстве, 23 рейд-босса, 18 мировых титанов, дуэли 1v1 и 3v3, кланы и 40 островов.`

### 2. English (U.S.) (`en-US`) — Основная мировая локаль
- **App Name (`30/30`):** `FitRPG: AI Workout & Arena RPG`
- **Subtitle (`29/30`):** `Bodyweight Reps, Bosses & PvP`
- **Keywords (`100/100`, no spaces):** `fitness,exercise,squat,pushup,pullup,dips,tracker,camera,counter,clan,dungeon,quest,hero,health,game`
- **Promotional Text (`162/170`):** `Turn squats, push-ups, pull-ups & dips into RPG power: on-device AI camera reps, 23 raid bosses, 18 weekly world titans, 1v1 & 3v3 arenas, clan wars & 40 islands.`

### 3. Дополнительные локали (Cross-Index & Spillover Matrix)

| Локаль ASC | Name (`≤ 30`) | Subtitle (`≤ 30`) | Keywords (`≤ 100`, без пробелов и дублей) | Promotional Text (`≤ 170`) |
| :--- | :--- | :--- | :--- | :--- |
| **English (U.K.)** *(UK + EU + global spillover)* | `FitRPG: Exercise & Hero Game` (`28`) | `Home Calisthenics & Clan Wars` (`29`) | `training,pose,vision,squats,pushups,pullups,guild,raid,battle,coop,duel,muscle,strength,habits,steps` (`100`) | `Train at home or outdoors with on-device Vision AI pose tracking: battle 23 raid bosses, 18 weekly world titans, co-op 3v3 arenas, and guild tavern clan wars.` (`158`) |
| **Spanish (Mexico)** *(Кросс-индексируется в US App Store!)* | `FitRPG: Ejercicio y Juego RPG` (`29`) | `Cámara IA, Jefes, Clanes, PvP` (`29`) | `fitness,entrenamiento,sentadillas,flexiones,dominadas,fondos,contador,arena,heroe,mision,salud,reto` (`99`) | `Convierte sentadillas, flexiones, dominadas y fondos en poder RPG con cámara IA local, 23 jefes, 18 titanes semanales, arena 1v1 y 3v3, clanes y 40 islas.` (`154`) |
| **Ukrainian** *(UA + CIS spillover)* | `FitRPG: Фітнес РПГ Тренування` (`29`) | `Камера ШІ, Боси, Клани та ПвП` (`29`) | `спорт,вправи,присідання,віджимання,підтягування,бруси,лічильник,арена,герой,квест,підземелля,гра` (`96`) | `Перетворюйте присідання, віджимання, турнік і бруси на силу героя: ШІ-камера на пристрої, 23 рейд-боси, 18 світових титанів, дуелі 1v1 і 3v3, клани та 40 островів.` (`163`) |

---

## Полное описание — Russian (`ru`)

Превратите домашние и уличные тренировки в настоящее фэнтези-приключение с FitRPG — фитнес-РПГ, где каждый ваш реальный повтор наносит урон боссам, приносит опыт и открывает легендарное снаряжение.

Поставьте iPhone или iPad на расстоянии пары метров и начинайте тренировку. Встроенное компьютерное зрение Apple Vision прямо на вашем устройстве отслеживает технику и автоматически считает повторения в реальном времени — без часов, датчиков и ручного ввода.

⚔️ КЛЮЧЕВЫЕ ВОЗМОЖНОСТИ:

📸 ИИ-КАМЕРА ПОДСЧЁТА ПОВТОРОВ НА УСТРОЙСТВЕ
• Камера в реальном времени считает приседания, отжимания, подтягивания и отжимания на брусьях (как сбоку, так и лицом к камере), начисляя комбо-множители за ровный темп и чистую амплитуду.
• Приватность прежде всего: видеокадры обрабатываются строго локально на устройстве, никогда не записываются и не отправляются на сервер.

🛡️ 4 УНИКАЛЬНЫХ КЛАССА ГЕРОЕВ
• Лучник (Приседания): быстрые критические залпы, ловкость и усиление защиты команды.
• Маг (Отжимания): мощный магический урон и ослабление врагов.
• Мечник (Подтягивания): сокрушительные удары в ближнем бою и высокий запас здоровья передовой.
• Целитель (Брусья): боевой урон и исцеление раненых союзников в командных сражениях.

🐉 23 РЕЙД-БОССА, 18 МИРОВЫХ ТИТАНОВ И ПОДЗЕМЕЛЬЯ
• Сражайтесь с 23 уникальными рейд-боссами со своими способностями и классовыми уязвимостями (+25% урона).
• Объединяйтесь со всеми игроками против 18 колоссальных Мировых Боссов в еженедельной ротации с Бестиарием и рейтингом урона.
• Проходите 3-волновые подземелья (18 данж-боссов) и покоряйте сюжетную карту из 40 фитнес-островов.

🏆 АРЕНА 1v1 И КОМАНДНЫЕ БОИ 3v3
• Выходите в скоростные дуэли 1 на 1 или объединяйтесь в команды 3 на 3, зарабатывайте трофеи лиг и поднимайтесь в глобальном и классовом рейтингах.

🏰 ТАВЕРНА ГИЛЬДИИ И ВОЙНЫ КЛАНОВ
• Создайте свой клан или вступите в гильдию, собирайтесь с союзниками в живой Таверне Гильдии, выполняйте общие нормы повторов и побеждайте в Клановых Войнах.

✨ КОРОЛЕВСКАЯ ОРУЖЕЙНАЯ И СОЗВЕЗДИЯ НАВЫКОВ
• Добывайте золото на тренировках, куйте оружие, броню, кольца и амулеты, и открывайте 25 узлов пассивных усилений в древе Созвездий каждого класса.

❤️ ОПЦИОНАЛЬНАЯ СИНХРОНИЗАЦИЯ С APPLE HEALTH
• По вашему желанию подключите чтение данных «Здоровья» (шаги, активные калории и тренировки), чтобы получать дополнительный опыт и золото за повседневную активность. Приложение не записывает данные в Apple Health и не хранит сырые медицинские показатели на серверах.

📲 ВИДЖЕТЫ, LIVE ACTIVITY И ОБЛАЧНЫЙ СЕЙВ
• Отслеживайте уровень героя, энергию и серию тренировок прямо на экране «Домой», делитесь карточками рекордов и привяжите вход через Apple или Google для синхронизации между iPhone и iPad.
• Прогресс строится исключительно на ваших реальных тренировках — без подписок и платных барьеров.

Приложение создано для фитнес-мотивации и развлечения. Разминайтесь перед тренировкой и выбирайте нагрузку по своим силам.

---

## Полное описание — English (U.S.) (`en-US`, No Emojis)

Turn everyday bodyweight training into an epic fantasy adventure with FitRPG — a fitness RPG where your real-world reps power every strike, spell, and victory.

Set your iPhone or iPad down, step into the frame, and train. FitRPG uses on-device Apple Vision pose estimation to count your reps in real time and convert clean form into damage, combos, XP, and gold — no wearables or manual logging required.

KEY FEATURES:
• On-Device Camera Rep Tracking: Real-time Vision body pose tracking counts squats, push-ups, pull-ups, and dips from side or front angles while rewarding steady tempo with combo multipliers. All camera frames are processed strictly on your device and are never recorded or uploaded.
• Four Distinct Hero Classes: Master each class and its signature exercise — Archer (Squats) for rapid critical volleys, Mage (Push-ups) for high-impact arcane damage, Swordsman (Pull-ups) for heavy melee strikes and high health, and Healer (Dips) for combat damage and healing injured teammates.
• 23 Raid Bosses, 18 Weekly World Titans & Dungeons: Challenge 23 unique Raid Bosses with elemental passives and class weaknesses (+25% bonus damage), unite with the global community across an 18-Titan weekly World Boss rotation with full Bestiary, clear 3-wave Dungeons (18 dungeon bosses), and conquer a 40-island campaign map.
• 1v1 & 3v3 Multiplayer Arena: Battle rivals in fast 60-second duels or join 3-player co-op Arena squads to climb trophy leagues and class leaderboards. Smart matchmaking keeps battles moving even during off-peak hours.
• Guild Tavern & Clan Wars: Found or join a Clan, gather teammates in the animated Guild Tavern Hall, hit shared daily rep goals, activate guild buffs, and compete in timed Clan Wars.
• Royal Armory & Constellation Skill Trees: Spend earned gold on weapons, armor, rings, and amulets, and unlock 25 passive Constellation nodes per class.
• Optional Apple Health Sync: Connect Apple Health (read-only) to turn daily steps, active energy, and workouts into bonus hero XP and gold. FitRPG never writes to Apple Health and never stores raw HealthKit samples on external servers.
• Home Screen Widgets, Live Activities & Cloud Save: Track hero level, energy, and daily streak from Home Screen widgets, share workout receipts, and link Apple or Google sign-in anytime to sync across iPhone and iPad.
• Pure Workout Progression: Every hero class, arena mode, clan war, boss, and island is unlocked through real training — no subscriptions and no paywalls.

FitRPG is designed for fitness motivation and entertainment. Always warm up properly and train within your personal limits.

---

## Что нового (`What's New in Version 2.0`)

### Russian (`ru`)
Крупное обновление FitRPG 2.0:
• 23 уникальных рейд-босса с боевыми эффектами, уязвимостями (+25% урона) и обновлённой живой сценой боя.
• 18 еженедельных Мировых Титанов с Бестиарием и подробным досье каждого босса.
• 18 новых боссов подземелий, обновлённая Таверна Гильдии и кастомные векторные иконки классов.
• Улучшенный ИИ-трекер повторений (включая фронтальный ракурс), чистый минималистичный боевой HUD и мгновенная смена класса / старт подземелья.

### English (`en-US`)
Major FitRPG 2.0 Update:
• 23 unique Raid Bosses with elemental passives, class weaknesses (+25% bonus damage), and an all-new animated battle stage.
• 18 Weekly World Titans with a complete Bestiary and boss dossier view.
• 18 Dungeon bosses, redesigned Guild Tavern Hall, and handcrafted class glyphs.
• Upgraded on-device Vision AI rep tracking (including front-facing support), cleaner minimalist combat HUD, and instant class switching & dungeon launch.
