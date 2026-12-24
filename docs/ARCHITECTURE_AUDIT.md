# Архитектурный аудит и статистика кодовой базы — Office Kombat (`v1.0`)

> **Назначение документа:** Обзор архитектуры, структуры репозитория, точной статистики строк кода (LOC) и истории этапов разработки **Office Kombat** — 2D-аркадного пиксель-арт файтинга с собственным **Rollback Netcode** и кроссплеем **Web (браузер) ↔ PC (`.exe`)**.

---

## 1. Паспорт проекта

| Характеристика | Значение |
|---|---|
| **Название и версия** | `Office Kombat` (`v1.0`) |
| **Жанр и вдохновение** | 2D-аркадный файтинг 1 на 1 (геймплей классических *Mortal Kombat* 90-х + визуал *The King of Fighters 2002 UM*) |
| **Движок и рендер** | Godot `4.8` (`GL Compatibility` / WebGL 2 + Desktop), текстурная фильтрация `Nearest` без сглаживания |
| **Язык** | Строго типизированный `GDScript 4` (`class_name`, статическая типизация аргументов, возвращаемых значений и массивов `Array[T]`) + `GLSL`-шейдеры + `Node.js` / `Cloudflare Workers` |
| **Симуляция** | Строго детерминированная логика на фиксированных **60 тиках/сек** (`1 тик ≈ 16.67 мс`), целочисленная фрейм-математика без `Timer`, `await` и `float`-таймеров в бою |
| **Разрешение** | Базовый viewport `480×270` (`16:9` pixel-art), стартовое окно `1280×720` (включая `720p / 900p / 1080p / Fullscreen` и `F11`) |
| **Локализация** | Русский и английский (`RU / EN`) с живым переключением без перезапуска |
| **Режимы игры** | `1P Arcade / VS CPU` (3 уровня сложности), `2P Local` (клавиатура + геймпады Xbox / DualSense), `Training Mode`, `Online Versus` |
| **Сетевой слой** | Собственный **Rollback Netcode** (32-кадровый буфер снапшотов, 64-битный FNV-1a хэш детерминизма) поверх **WebSocket Room-Code Relay** (браузер ↔ ПК) и прямого **ENet UDP** (LAN) |

---

## 2. Статистика строк кода (LOC)

Подсчёт выполнен напрямую по всем файлам проекта (`*.uid`, `*.import` и бинарные ассеты в LOC не учитывались):

| Категория проекта | Файлов | Всего строк | Непустых строк | Чистый код / данные (без комментариев) |
|---|---:|---:|---:|---:|
| **Runtime GDScript игры** (`scripts/**/*.gd`) | `64` | **16 698** | 13 894 | 12 896 |
| **Шейдеры** (`resources/shaders/*.gdshader`) | `2` | **113** | 95 | 74 |
| **WebSocket Relay-серверы** (`relay_server/**/*.{mjs,js}`) | `2` | **509** | 455 | 454 |
| **Инструменты генерации ассетов** (`tools/**/*.gd`) | `3` | **926** | 781 | 658 |
| **ИТОГО исполняемый код** (`.gd` + `.gdshader` + `.mjs` + `.js`) | **`71`** | **`18 246`** | **15 225** | **14 082** |
| **Data-Driven ресурсы** (`resources/**/*.tres`) | `42` | **1 387** | 1 303 | 1 303 |
| **Сцены Godot** (`scenes/**/*.tscn`) | `4` | **223** | 170 | 170 |
| **Конфиги проекта, экспорта и деплоя** (`project.godot`, `export_presets.cfg`, `render.yaml`, `package.json`, `wrangler.toml`, `Dockerfile`, `.gitignore`) | `7` | **675** | — | — |
| **ИТОГО код + данные + сцены + конфиги** *(без документации)* | **`124`** | **`20 531`** | — | — |
| **Документация и база знаний** (`docs/**/*.md`, до создания этого аудита) | `25` | **3 967** | 3 087 | — |

> [!NOTE]
> **Ключевая цифра для понимания масштаба:** вся игровая логика, физика, ИИ, Rollback-мультиплеер, аркадный интерфейс, процедурные эффекты фаталити и звук написаны вручную на GDScript (`16 698` строк в `64` файлах), при этом файлов сцен `.tscn` в проекте **всего 4 штуки суммарно на 223 строки** — игра практически полностью собирается и рисуется из кода (`Code-First`).

---

## 3. Разбивка Runtime-кода (`scripts/`) по подсистемам

| Подсистема | Каталог | Файлов | Всего строк | Непустых | Чистый код | Доля от `scripts/` | За что отвечает |
|---|---|---:|---:|---:|---:|---:|---|
| **UI экраны и оверлеи** | `scripts/ui/` | 11 | **5 793** | 4 903 | 4 727 | 34.7% | BattleHUD, меню, селекты бойцов/арен, онлайн-лобби, настройки, пауза, VS и Winner экраны |
| **Боевое ядро и менеджеры** | `scripts/core/` | 6 | **2 482** | 2 045 | 1 926 | 14.9% | Оркестратор боя `MatchController`, камера, настройки, локализация, сессия, константы |
| **Ввод, буфер и ИИ** | `scripts/input/` | 9 | **1 646** | 1 369 | 1 181 | 9.9% | `InputFrame`, кольцевой `InputBuffer`, парсер комбо, бот ИИ, манекен, геймпады |
| **Боёвка, коллизии и VFX/SFX** | `scripts/combat/` | 6 | **1 623** | 1 367 | 1 308 | 9.7% | Хитбоксы, хёртбоксы, снаряды, офисный VFX, рендерер 5 фаталити, пул звуков |
| **Сетевой слой и Rollback** | `scripts/network/` | 3 | **1 192** | 988 | 915 | 7.1% | `RollbackNetManager`, двойной транспорт (`WS Relay` + `ENet UDP`), автотест детерминизма |
| **Кастомный Arcade UI-кит** | `scripts/ui/arcade/` | 7 | **1 184** | 992 | 850 | 7.1% | Дизайн-система `ArcadeStyle`, скошенные шкалы, глифы кнопок/стрелок, киберсетка на `_draw()` |
| **Сущность бойца и аниматор** | `scripts/fighter/` | 2 | **1 115** | 919 | 886 | 6.7% | Кинематика, снапшоты состояния бойца, 3 стадии ранений, привязка к `4×5` спрайтшиту |
| **Конечный автомат (FSM)** | `scripts/fighter/states/` | 12 | **903** | 672 | 585 | 5.4% | `StateMachine`, базовый `FighterState` и 10 изолированных состояний |
| **Модели данных (Resources)** | `scripts/data/` | 5 | **398** | 340 | 284 | 2.4% | Типизированные схемы `FighterData`, `MoveData`, `FatalityData`, `StageData`, `HitInfo` |
| **Адаптивная музыка** | `scripts/audio/` | 2 | **308** | 250 | 197 | 1.8% | `AudioBuses` (шины + LowPass) и `MusicManager` с кроссфейдом |
| **Шина событий (Autoload)** | `scripts/autoload/` | 1 | **54** | 49 | 37 | 0.3% | Глобальный Event Bus `CombatEvents` + флаг `is_resimulating` |
| **ВСЕГО в `scripts/`** | — | **64** | **16 698** | **13 894** | **12 896** | **100%** | — |

### Топ-10 самых крупных файлов кода

| № | Файл | Строк | Назначение |
|---:|---|---:|---|
| 1 | [match_controller.gd](../scripts/core/match_controller.gd) | 1 536 | Главная детерминированная петля симуляции (`simulate_tick`), раунды, хитбоксы, снапшоты/хэши |
| 2 | [battle_hud.gd](../scripts/ui/battle_hud.gd) | 1 196 | Аркадный боевой HUD (трапециевидные шкалы HP/Overdrive, комбо, аннонсер, подсказки фаталити) |
| 3 | [fighter.gd](../scripts/fighter/fighter.gd) | 917 | Персонаж: статы, целочисленная физика, энергия Overdrive, стадии урона, сериализация |
| 4 | [online_lobby_panel.gd](../scripts/ui/online_lobby_panel.gd) | 871 | Экран Online Versus (режим Room Code по умолчанию + Direct LAN UDP, выбор карты/цвета) |
| 5 | [fatality_vfx_renderer.gd](../scripts/combat/fatality_vfx_renderer.gd) | 792 | Индивидуальные кинематографичные спецэффекты добиваний для каждого из 5 бойцов |
| 6 | [character_select_panel.gd](../scripts/ui/character_select_panel.gd) | 733 | Экран выбора бойцов `1P / 2P`, превью стойки, карточки приёмов, смена палитры |
| 7 | [enet_transport.gd](../scripts/network/enet_transport.gd) | 622 | Бинарный протокол `v2`, `WebSocketPeer` Relay-клиент + `ENetMultiplayerPeer` + симулятор пинга |
| 8 | [game_flow_overlay.gd](../scripts/ui/game_flow_overlay.gd) | 559 | Корневой оркестратор экранов меню, запуска матчей, переходов `VS -> Battle -> Winner` |
| 9 | [settings_panel.gd](../scripts/ui/settings_panel.gd) | 542 | Меню настроек звука, окна, языка и геймпадов с карточкой раскладок |
| 10 | [pause_menu_panel.gd](../scripts/ui/pause_menu_panel.gd) | 520 | Пауза + графический Move List с автоподстановкой кнопок клавиатуры / Xbox / PlayStation |

---

## 4. Архитектура и ключевые паттерны

В проекте применена **строго однонаправленная слоистая архитектура**, заложенная с первого дня так, чтобы добавление сетевого Rollback-мультиплеера, геймпадов или нового контента не требовало переписывания боевого ядра.

```mermaid
flowchart TD
    IN["Источники ввода (Keyboard / Gamepad / AI / Dummy / Network)"] --> IF["InputFrame (иммутабельный тик-снапшот + SOCD)"]
    IF --> NET["RollbackNetManager (онлайн, снапшоты 32 тика)"]
    IF --> MC["MatchController.simulate_tick (60 Hz, чистые int тики)"]
    NET --> MC
    MC --> BUF["InputBuffer (кольцо 90 тиков) + CommandRecognizer"]
    BUF --> FSM["Fighter + StateMachine (10 состояний FSM)"]
    DATA["Resources .tres (FighterData, MoveData, FatalityData, StageData)"] --> FSM
    FSM --> SOLVER["Детерминированный Pushbox / Hitbox / Hurtbox Solver"]
    SOLVER --> BUS["CombatEvents Autoload (Event Bus с защитой is_resimulating)"]
    BUS --> UI["BattleHUD + Меню (ArcadeStyle / _draw)"]
    BUS --> VFX["VfxManager + FatalityVfxRenderer + ArenaCamera"]
    BUS --> SFX["AudioManager + MusicManager (кроссфейд + LowPass)"]
```

### Семь инженерных опор архитектуры

1. **Code-First без хрупких сцен.** Сцены `.tscn` держат только минимальный каркас (`4` файла, `223` строки). Весь интерфейс, таблицы приёмов, трапециевидные шкалы, иконки кнопок и кинематографичные фаталити строятся и рисуются кодом (`Control._draw()` + `ArcadeStyle`), что убирает конфликты в `.tscn` и делает UI переиспользуемым.
2. **Абсолютный детерминизм (60 Hz Integer Simulation).** Боевая логика не зависит от плавающего `delta`, `Timer` или `await`. Все длительности (`Startup / Active / Recovery`, `Hitstun`, `Blockstun`, `Hitstop`, таймер раунда `99 сек`, окно `FINISH HIM!`) считаются в целых тиках (`int`). Позиции и коллизии в `MatchController` и `Fighter` считаются чистой детерминированной арифметикой без кэшей физического сервера `PhysicsServer2D`.
3. **Input Abstraction + Command & Ring Buffer.** `Fighter` и его состояния никогда не вызывают `Input.is_action_pressed()`. Они получают иммутабельный `InputFrame` (оси с SOCD-нейтрализацией + битовые маски нажатий). `InputBuffer` хранит 90 последних тиков в относительных направлениях (`FORWARD / BACK`), а `CommandRecognizer` парсит комбинации (`↓ → + LP`, `← → + LK`, макросы `OVERDRIVE` и секретные `Fatality` с проверкой дистанции `Close / Sweep / Far`) в приоритете `Fatality → Overdrive → Special → Directional Normal → Normal`.
4. **Конечный автомат (FSM).** Поведение бойца разделено на `StateMachine` и 10 небольших классов состояний (`Idle`, `Walk`, `Crouch`, `Jump`, `Attack`, `Block`, `Hitstun`, `Dizzy`, `Dead`, `Win`) — без «спагетти» из взаимоисключающих флагов.
5. **Data-Driven баланс (`.tres` ресурсы).** Статы 5 бойцов (HP, скорость, размер, цитаты, `rival_taunts`), фрейм-дата ударов, уровни пробития (`HIGH`, `MID`, `LOW`, `OVERHEAD`) и настройки арен вынесены в 42 декларативных `.tres` ресурса.
6. **Observer / Event Bus (`CombatEvents`).** Ядро боя ничего не знает про HUD, камеру, искры и звук — оно лишь испускает сигналы в шину `CombatEvents`. При многокадровом откате Rollback выставляется флаг `CombatEvents.is_resimulating = true`, чтобы косметические подписчики не проигрывали звуки и вспышки по второму кругу.
7. **Rollback Netcode & Cross-Play Web ↔ PC.** `MatchController`, оба `Fighter`, `StateMachine`, все активные `State`, `Hitbox`, `Hurtbox`, `InputBuffer` и `Projectile` умеют мгновенно снимать/восстанавливать бинарно-точные снапшоты (`save_state()` / `load_state()`) и считать 64-битный FNV-1a хэш `compute_state_hash()`. Встроенный `DeterminismVerifier` (`[3]` в бою) прогоняет `1200 тиков × 3` и `150` принудительных откатов на 7 кадров, сверяя побитовую идентичность хэшей. Поверх этого работает `RollbackNetManager` + двухрежимный `ENetTransport` (единый бинарный протокол v2 поверх **WebSocket Room-Code Relay** для игры Браузер ↔ `.exe` и прямого **ENet UDP** для LAN).

---

## 5. Что где находится (полная карта репозитория)

### `scripts/` — исходный код игры (`64` файла, `16 698` строк)

<details>
<summary>Развернуть полный список всех 64 GDScript-файлов с точным количеством строк</summary>

- **`scripts/autoload/` (1 файл, 54 строки)**
  - `combat_events.gd` (`54`) — глобальная шина сигналов (Autoload `CombatEvents`) и флаг пересимуляции отката.
- **`scripts/core/` (6 файлов, 2 482 строки)**
  - `match_controller.gd` (`1 536`) — симулятор тика, раунды, таймер, hitstop, коллизии, фазы `FINISH HIM!`, снапшоты и хэш матча.
  - `loc.gd` (`396`) — словарь и API локализации `RU / EN`.
  - `game_settings.gd` (`245`) — персистентное хранение настроек в `user://settings.cfg` (звук, окно, геймпады, адрес relay).
  - `arena_camera.gd` (`172`) — динамическая следящая `Camera2D`, зум на `WON POSE` / `FATALITY` и Screen Shake.
  - `combat_constants.gd` (`83`) — глобальные константы геометрии арены, тикрейта (`60 Hz`), лимитов и кодов ввода.
  - `game_session.gd` (`50`) — DTO конфигурации запускаемого матча (режим, бойцы, палитры, сцена, сеть).
- **`scripts/data/` (5 файлов, 398 строк)**
  - `move_data.gd` (`165`) — фрейм-дата удара, хитбоксы, уровни (`HIGH/MID/LOW/OVERHEAD`), ввод и урон.
  - `fighter_data.gd` (`117`) — профиль бойца: статы, наборы спрайтов/портретов по стадиям урона, спецприёмы и `rival_taunts`.
  - `hit_info.gd` (`53`) — структура данных одного попадания (`damage`, `chip`, `stun`, `pushback`, `counter`).
  - `stage_data.gd` (`32`) — описание арены (фон, превью, музыкальный трек, `light_tint`).
  - `fatality_data.gd` (`31`) — секретная комбинация, дистанция (`Close / Sweep / Far`) и ID визуала добивания.
- **`scripts/fighter/` (2 файла, 1 115 строк)**
  - `fighter.gd` (`917`) — сущность бойца: HP, шкала Overdrive, стадии урона, физика, снаряды, `save_state/load_state`, отрисовка пропсов победы и тени.
  - `fighter_animator.gd` (`198`) — синхронизатор кадров `Sprite2D` (`4×5`, 20 поз) со `state_frame` + смена текстур ранений.
- **`scripts/fighter/states/` (12 файлов, 903 строки)**
  - `attack_state.gd` (`144`) — Startup / Active / Recovery, Hit-Confirm / Overdrive-канселы, спавн снарядов.
  - `state_machine.gd` (`132`) — реестр состояний и детерминированные переходы + снапшоты FSM.
  - `hitstun_state.gd` (`122`) — получение урона, джаггл от апперкота и нокдаун от подсечки.
  - `block_state.gd` (`102`) — стоячий и сидячий блок + `blockstun`.
  - `dead_state.gd` (`86`) — проигрыш раунда / падение после фаталити.
  - `fighter_state.gd` (`63`) — базовый класс состояния (`enter`, `exit`, `physics_step`, `save/load`).
  - `jump_state.gd` (`47`) — прыжок (вертикальный и по дуге) с воздушными атаками.
  - `crouch_state.gd` (`45`) — присед (уклонение от `HIGH`-ударов).
  - `idle_state.gd` (`45`) — боевая стойка и автоповорот к сопернику.
  - `walk_state.gd` (`45`) — движение вперёд/назад.
  - `dizzy_state.gd` (`39`) — шатание в фазе `FINISH HIM!`.
  - `win_state.gd` (`33`) — победная поза `WON POSE`.
- **`scripts/input/` (9 файлов, 1 646 строк)**
  - `ai_input_provider.gd` (`449`) — детерминированный бот (`INTERN / MIDDLE / SENIOR`), умеющий блокировать, комбить и тратить Overdrive.
  - `command_recognizer.gd` (`270`) — парсер моушенов из буфера, овердрайвов и фаталити с буферизацией нажатий.
  - `input_buffer.gd` (`257`) — кольцевой буфер на `90` тиков поверх `PackedInt32Array`.
  - `gamepad_menu_bridge.gd` (`193`) — Adapter для навигации по всем UI-меню с геймпада через `Viewport.push_input()`.
  - `gamepad_bindings.gd` (`184`) — динамическая привязка `XInput / DualSense` в `InputMap` без правок боевого ядра.
  - `input_frame.gd` (`96`) — иммутабельный снапшот ввода за 1 тик (направление + битовые маски).
  - `local_input_provider.gd` (`96`) — опрос `p1_*` / `p2_*` с SOCD Neutral и захватом для сети.
  - `dummy_input_provider.gd` (`88`) — манекен для `Training Mode` (`STAND`, `CROUCH`, `AUTO-BLOCK`, `JUMP`, `CPU`).
  - `input_provider.gd` (`13`) — базовый интерфейс источника ввода.
- **`scripts/combat/` (6 файлов, 1 623 строки)**
  - `fatality_vfx_renderer.gd` (`792`) — процедурный рендерер 5 уникальных фаталити (`BSOD`, `Subwoofer`, `Silent Dismissal`, `Cat Scratch Fever`, `Lights Out`).
  - `vfx_manager.gd` (`351`) — искры, щиты блока, `Clash`, офисные листы A4, папки и капли кофе.
  - `audio_manager.gd` (`147`) — пул `AudioStreamPlayer` и воспроизведение 20 ретро-SFX по сигналам.
  - `hitbox.gd` (`145`) — активный ударный бокс с поддержкой сериализации для Rollback.
  - `projectile.gd` (`125`) — детерминированный снаряд с взаимным уничтожением при столкновении.
  - `hurtbox.gd` (`63`) — уязвимый бокс, динамически меняющий форму при приседе и нокдауне.
- **`scripts/network/` (3 файла, 1 192 строки)**
  - `enet_transport.gd` (`622`) — двойной транспорт: `WebSocketPeer` (Room-Code Relay) + `ENetMultiplayerPeer` (UDP) + бинарный сериализатор пакетов v2.
  - `rollback_net_manager.gd` (`430`) — предсказание ввода, буфер на 32 тика, откат, синхронизация по `Frame Advantage` и сверка `STATE_HASH`.
  - `determinism_verifier.gd` (`140`) — автотест детерминизма (3 прогона × 1200 тиков + 150 откатов на 7 кадров).
- **`scripts/audio/` (2 файла, 308 строк)**
  - `music_manager.gd` (`262`) — плеер адаптивной музыки (меню / бой / `FINISH HIM` / победа) с плавным кроссфейдом.
  - `audio_buses.gd` (`46`) — программная конфигурация аудиошин `Music` и `SFX` + `LowPass`-фильтр паузы.
- **`scripts/ui/` (11 файлов, 5 793 строки)**
  - `battle_hud.gd` (`1 196`), `online_lobby_panel.gd` (`871`), `character_select_panel.gd` (`733`), `game_flow_overlay.gd` (`559`), `settings_panel.gd` (`542`), `pause_menu_panel.gd` (`520`), `vs_screen_panel.gd` (`394`), `winner_screen_panel.gd` (`338`), `stage_select_panel.gd` (`301`), `main_menu_panel.gd` (`217`), `debug_overlay.gd` (`122`).
- **`scripts/ui/arcade/` (7 файлов, 1 184 строки)**
  - `arcade_style.gd` (`427`), `input_glyph.gd` (`383`), `arcade_gauge.gd` (`108`), `cyber_grid_backdrop.gd` (`85`), `arcade_step_bar.gd` (`72`), `arcade_portrait.gd` (`59`), `arcade_plate.gd` (`50`).

</details>

### Остальные каталоги проекта

- **`resources/` (`44` файла, `1 500` строк):**
  - `fighters/` (`36` `.tres`, `1 309` строк): конфиги `FighterData`, нормалы, спецприёмы, овердрайвы и фаталити для **5 бойцов** (`coder`, `bass`, `phantom`, `tiger`, `nova`) + базовый `prototype_fighter`.
  - `stages/` (`6` `.tres`, `78` строк): конфиги 6 арен (`office`, `open_space`, `bc_porch`, `bc_corridor`, `bc_lobby`, `supermarket`).
  - `shaders/` (`2` файла, `113` строк): `fighter_visual.gdshader` (`80`, палитры + вспышки + потертости) и `arcade_text.gdshader` (`33`, золотой градиент заголовков).
- **`scenes/` (`4` файла, `223` строки):**
  - `arena/test_arena.tscn` (`88`), `fighter/fighter_base.tscn` (`93`), `ui/battle_hud.tscn` (`27`), `fighter/projectile.tscn` (`15`).
- **`relay_server/` (`509` строк JS + конфиги, без внешних npm-зависимостей):**
  - `node/server.mjs` (`364`), `node/package.json` (`13`), `node/Dockerfile` (`9`) — RFC 6455 бинарный WebSocket-ретранслятор комнат (`/ws`, `/health`) + статика с потоковым `gzip` и поддержкой `HEAD` для деплоя на **Render.com** или локально.
  - `cloudflare/worker.js` (`145`), `cloudflare/wrangler.toml` (`11`) — serverless-версия на **Cloudflare Workers + Durable Objects (`RoomHub`)**.
- **`tools/` (`3` файла, `926` строк):**
  - `chiptune/chiptune_synth.gd` (`380`) + `chiptune/generate_music.gd` (`264`) — офлайн-синтезатор ретро-музыки в `.wav`.
  - `stage_baker/bake_stages.gd` (`282`) — утилита для обработки и подгонки фонов арен.
- **`assets/` (графика и звук):**
  - Спрайты: 5 бойцов × 3 стадии урона = `15` спрайтшитов `4×5` (`300` боевых кадров) + `15` портретов; `6` пиксель-арт арен (`960×540`); атласы эффектов (`tiger_cats.png`, `win_pose_props.png`, снаряды); иконка `app_icon.png` / `.ico`. *(Исходники фото и бэкапы изолированы через `.gdignore`.)*
  - Аудио: `4` чиптюн-трека музыки (`menu_theme`, `battle_theme`, `victory_fanfare`, `finish_him_drone`) + `20` ретро-SFX в `.wav`.
- **`docs/` (`25` файлов до аудита, `3 967` строк):**
  - Полная спецификация (`00_AI_CONTEXT.md`), геймдизайн (`01_game_design/`), архитектура (`02_architecture/`), рецепты геймдева (`03_gamedev_cookbook/`), логи этапов и QA (`04_devlog_and_tasks/`), справочник по нодам Godot (`05_godot_engine/`), шпаргалка GDScript для JS/TS-разработчика (`06_gdscript/`) и гайд по ИИ-генерации ассетов (`07_ai_tools/`).
- **Корень проекта:** `project.godot` (`447`), `export_presets.cfg` (`172`), `render.yaml` (`11`), `.gitignore` (`12`), `build/` (игнорирует тяжёлый `.exe`, но отслеживает `build/web/` для Render).

---

## 6. Этапы разработки проекта (хронология от Grayboxing до релиза v1.0)

| Этап | Название | Что было реализовано | Статус |
|---:|---|---|---|
| **0** | **Подготовка и архитектура** | База знаний `docs/`, правила детерминизма и строгой типизации, настройка Godot (`Nearest`, `480×270`, `60 Hz`, 2D Physics Layers, `Input Map`) | Готово |
| **1** | **Grayboxing (Фундамент)** | `InputFrame` с SOCD, `Pushbox`, автоповорот и базовый FSM (`Idle`, `Walk`, `Crouch`, `Jump`) на цветных прямоугольниках | Готово |
| **2** | **Боевая система** | `MoveData`, `Hitbox` / `Hurtbox`, уровни атак (`HIGH / MID / LOW / OVERHEAD`), блок, `Hitstun`, нокдаун, `Corner Pushback`, `Hitstop` и камера со тряской | Готово |
| **3** | **Буфер ввода и спецприёмы** | Кольцевой `InputBuffer` (90 тиков), `CommandRecognizer`, детерминированные снаряды `Projectile` с аннигиляцией в воздухе и рывки с чип-уроном | Готово |
| **4** | **Аркадный Core Loop** | Раунды до 2 побед, таймер 99 сек, состояния `Dizzy` / `Dead`, фаза `FINISH HIM!`, проверка дистанции и прототип `Fatality` + первый `BattleHUD` | Готово |
| **5** | **Пиксель-арт 1.0, VFX и SFX** | Первые оцифрованные спрайтшиты, `FighterAnimator`, шейдер перекраски палитр и вспышек, офисный VFX (искры, листы A4, папки, кофе) и `AudioManager` | Готово |
| **6** | **Полный ростер, меню и ИИ** | Все 5 уникальных бойцов-коллег (`EDUARD`, `RUSLAN`, `STASIE`, `ASANALI`, `YAROSLAV`), `MainMenu`, `CharacterSelect`, `Pause / Move List`, бот (`3` сложности) и `Training Mode` | Готово |
| **7** | **Rollback Netcode и P2P Онлайн** | Чистая целочисленная кинематика, `save_state`/`load_state`, 64-битный хэш, стресс-тест `DeterminismVerifier`, `RollbackNetManager`, бинарный протокол и `OnlineLobbyPanel` | Готово |
| **8** | **Глубина боёвки 2.0** | Ребаланс темпа боёв, комбо-счётчик со скейлингом урона, `COUNTER!` / `FIRST ATTACK!`, шкала энергии **OVERDRIVE**, `WON POSE` и 5 уникальных фаталити (`FatalityVfxRenderer`) | Готово |
| **9** | **Стиль KOF 2002 UM и музыка** | Векторный UI-кит `scripts/ui/arcade/` на `_draw()`, графические иконки приёмов `InputGlyph`, `VS SCREEN`, экран победителя с подколками (`25` пар `rival_taunts`), синтезатор `tools/chiptune/` и `MusicManager` | Готово |
| **10** | **Графика 2.0 и арены по фото** | Расширение спрайтшитов до `4×5` (`20` кадров) + 2 стадии ранений (спрайты и портреты по HP), `6` пиксель-арт арен по реальным фото и `STAGE SELECT` с рулеткой `? RANDOM` | Готово |
| **11** | **Настройки, геймпады, релиз v1.0 и Web** | Экран `SETTINGS`, локализация `RU / EN`, геймпады Xbox & DualSense (`GamepadBindings` + `GamepadMenuBridge`), полировка `WON POSE` пропсов, `.exe`-билд, порт на `GL Compatibility` (WebGL 2), **WebSocket Room-Code Relay** (кроссплей Браузер ↔ ПК) и конфиг под Render / Cloudflare | Готово |
