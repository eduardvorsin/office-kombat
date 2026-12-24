# 02. Project Structure — Структура директорий и нейминг

Организация проекта следует принципу **разделения по типам и доменам**: сцены, чистая логика, данные (`.tres`) и ассеты не перемешаны в одной куче. Это особенно удобно при совместной работе (ты собираешь сцены в `res://scenes/`, я пишу скрипты в `res://scripts/` и ресурсы в `res://resources/`).

---

## 1. Дерево директорий `res://`

```text
res://
├── docs/                           # База знаний и документация проекта (Markdown)
│   ├── 00_AI_CONTEXT.md
│   ├── 01_game_design/
│   ├── 02_architecture/
│   ├── 03_gamedev_cookbook/
│   ├── 04_devlog_and_tasks/
│   ├── 05_godot_engine/            # Сцены, встроенные ноды, ресурсы, настройки Godot
│   ├── 06_gdscript/                # Язык GDScript 4 (TS->GDScript) и методы API
│   └── 07_ai_tools/                # Плейбуки ИИ-инструментов для ассетов (Google Flow)
│
├── assets/                         # Только сырые ассеты (никакого кода!)
│   ├── sprites/
│   │   ├── fighters/               # Спрайтшиты по персонажам (prototype/, ...)
│   │   ├── stages/                 # Фоны арен 960×540 (office_stage.png + stage_*.png из фото)
│   │   │   └── source_photos/      # Исходные фото арен + .gdignore (Godot их не импортирует и не экспортирует)
│   │   ├── vfx/                    # Искры ударов, пыль, кровь/конфетти, снаряды
│   │   └── ui/                     # Рамки HP, иконки раундов, шрифты-атласы
│   ├── audio/
│   │   ├── sfx/                    # Удары, блок, прыжок, шаги
│   │   ├── announcer/              # "Round 1", "Fight!", "Finish Him!", "Fatality!"
│   │   └── music/                  # menu_theme, battle_theme, victory_fanfare, finish_him_drone (.wav)
│   │                               # + свои .ogg/.mp3 с тем же именем перекрывают сгенерированные (Шаг 9.3)
│   └── fonts/                      # Пиксельные шрифты (.ttf / .otf)
│
├── resources/                      # Data-Driven ресурсы Godot (.tres)
│   ├── fighters/
│   │   └── prototype_fighter/
│   │       ├── fighter_data.tres   # Экземпляр FighterData
│   │       └── moves/              # Экземпляры MoveData и FatalityData
│   │           ├── high_punch.tres
│   │           ├── low_punch.tres
│   │           ├── uppercut.tres
│   │           ├── sweep.tres
│   │           └── fireball.tres
│   └── stages/                     # StageData арен (Шаг 10.2): office, open_space, bc_porch, bc_corridor, bc_lobby, supermarket
│
├── tools/                          # Инструменты разработчика (не часть игры, исключить при экспорте)
│   ├── stage_baker/
│   │   └── bake_stages.gd          # «Оцифровка» фото в фоны арен 960×540 (палитра k-means + дизеринг)
│   └── chiptune/
│       ├── chiptune_synth.gd       # Мини-синтезатор: pulse/triangle/noise, ADSR, эхо, запись .wav
│       └── generate_music.gd       # «Партитуры» 4 треков; запуск: godot --headless -s res://tools/chiptune/generate_music.gd
│
├── scenes/                         # Визуальные сцены (.tscn) — собираются в редакторе
│   ├── main.tscn                   # Точка входа (загружает арену / меню)
│   ├── arena/
│   │   ├── test_arena.tscn         # Базовая арена для Grayboxing и тестов
│   │   └── arena_camera.tscn       # Динамическая 2D-камера с зумом и тряской
│   ├── fighter/
│   │   ├── fighter_base.tscn       # Базовая сцена бойца (FSM, Hurtbox, Hitbox, Pushbox)
│   │   └── projectile_base.tscn    # Базовая сцена снаряда
│   └── ui/
│       ├── battle_hud.tscn         # HP-бары, таймер, счетчик раундов, баннеры
│       └── debug_overlay.tscn      # Отладочный HUD (текущее состояние, фрейм, InputBuffer)
│
└── scripts/                        # Вся игровая логика (.gd) со строгой типизацией
    ├── autoload/
    │   └── combat_events.gd        # Глобальная шина сигналов (Autoload: CombatEvents)
    ├── audio/                      # Музыка и аудиошины (Шаг 9.3)
    │   ├── audio_buses.gd          # Шины Master <- Music / SFX, создаются кодом; громкость из SETTINGS (set_level)
    │   └── music_manager.gd        # Кроссфейд A/B, адаптивные треки, приглушение на паузе
    ├── core/
    │   ├── match_controller.gd     # Оркестратор боя (тик, Hitstop, раунды, "Finish Him!")
    │   ├── combat_constants.gd     # Константы (FPS=60, слои коллизий, дистанции)
    │   ├── game_settings.gd        # Настройки игрока: громкость, окно, геймпады -> user://settings.cfg (Шаг 11.1)
    │   └── arena_camera.gd         # Логика слежения за двумя бойцами + Screen Shake
    ├── input/
    │   ├── input_frame.gd          # Структура ввода за 1 тик (сетевой контракт)
    │   ├── input_provider.gd       # Базовый интерфейс источника ввода
    │   ├── local_input_provider.gd # Чтение клавиатуры и геймпада P1 / P2 -> InputFrame
    │   ├── gamepad_bindings.gd     # Кнопки/стик геймпада в Input Map (p1_* / p2_*) по номеру устройства (Шаг 11.1)
    │   ├── gamepad_menu_bridge.gd  # Геймпад в меню: кнопки -> клавиши нужного игрока (Adapter, Шаг 11.1)
    │   ├── input_buffer.gd         # Кольцевой буфер истории InputFrame (15 кадров)
    │   └── command_recognizer.gd   # Парсер спецприемов и фаталити из буфера
    ├── data/
    │   ├── fighter_data.gd         # Resource: характеристики и мувлист бойца
    │   ├── move_data.gd            # Resource: фрейм-дата, урон, хитбокс приема
    │   ├── fatality_data.gd        # Resource: условия и последовательность фаталити
    │   ├── stage_data.gd           # Resource: арена — фон, подпись, свет (light_tint), музыка (Шаг 10.2)
    │   └── hit_info.gd             # DTO результата столкновения (атакующий -> цель)
    ├── combat/
    │   ├── hitbox.gd               # Area2D атакующего (активируется в Active-кадрах)
    │   ├── hurtbox.gd              # Area2D уязвимой зоны цели
    │   └── projectile.gd           # Детерминированный снаряд (по тикам)
    ├── fighter/
    │   ├── fighter.gd              # Главный контроллер бойца (координация компонентов)
    │   └── states/
    │       ├── state_machine.gd    # Управляет текущим FighterState и переходами
    │       ├── fighter_state.gd    # Базовый абстрактный класс состояния
    │       ├── idle_state.gd
    │       ├── walk_state.gd
    │       ├── crouch_state.gd
    │       ├── jump_state.gd
    │       ├── attack_state.gd
    │       ├── block_state.gd
    │       ├── hitstun_state.gd
    │       ├── dizzy_state.gd
    │       └── dead_state.gd
    └── ui/
        ├── battle_hud.gd           # Подписчик CombatEvents -> обновление UI
        ├── debug_overlay.gd        # Визуализация состояния FSM и буфера
        ├── game_flow_overlay.gd    # UI-роутер: Menu -> Select -> VS -> Match -> Winner (ScreenState)
        ├── pause_menu_panel.gd     # Пауза + визуальный Move List (иконки ввода, бейджи уровней)
        ├── settings_panel.gd       # SETTINGS: громкость, окно, язык, геймпады + карточка управления (Шаг 11.1)
        ├── stage_select_panel.gd   # STAGE SELECT: превью арены, карточки, ? RANDOM (Шаг 10.2)
        ├── vs_screen_panel.gd      # Заставка «P1 ⚡ VS ⚡ P2» перед первым раундом (Шаг 9.2)
        ├── winner_screen_panel.gd  # Экран победителя: подколки rival_taunts, счет, реванш (Шаг 9.2)
        └── arcade/                 # UI-кит в стиле KOF 2002 UM (Шаг 9.1)
            ├── arcade_style.gd     # Дизайн-система: палитра, стили кнопок/панелей, рисование фигур
            ├── arcade_gauge.gd     # Скошенная шкала HP / OVERDRIVE (кастомный _draw)
            ├── arcade_portrait.gd  # Угловой портрет со срезанным углом и стальной рамкой
            ├── arcade_plate.gd     # Подложка таймера, ромбы раундов
            ├── input_glyph.gd      # Иконки ввода: стрелки, цветные кнопки (клавиши / Xbox / PlayStation), «+», AIR
            ├── arcade_step_bar.gd  # Сегментная шкала громкости в SETTINGS (Шаг 11.1)
            └── cyber_grid_backdrop.gd # Анимированный фон меню (#071432 + неоновая сетка)
```

> Шейдеры лежат в `res://resources/shaders/`: `fighter_visual.gdshader` (палитра бойца, Hit Flash) и `arcade_text.gdshader` (золотой градиент крупных надписей UI).

---

## 2. Правила зависимостей (Dependency Direction)

Чтобы проект не превратился в «клубок спагетти», соблюдается строгое направление зависимостей:

```text
[UI / Camera / Audio]  --(подписаны на)-->  [CombatEvents (Autoload)]
                                                      ^
                                                      | (эмитят события)
[LocalInputProvider] --(InputFrame)--> [MatchController] --> [Fighter] --> [StateMachine / States]
                                                                 |
                                                                 v
                                                        [FighterData / MoveData (.tres)]
```

### Что запрещено
- `scripts/fighter/` и `scripts/combat/` **не импортируют** и **не обращаются** к `scripts/ui/` или `ArenaCamera`.
- `scripts/fighter/states/*` **не читают** `Input.*` напрямую (только `input: InputFrame`).
- `scripts/data/*` (ресурсы) — это чистые структуры данных; они не ссылаются на ноды сцены (кроме `PackedScene` для спавна снарядов/VFX).
- Избегать `get_node("../../../../SomeNode")` — все обязательные ссылки передаются через `@export` или инжектятся сверху (`setup(...)`).

---

## 3. Автозагрузки (Autoloads / Singletons)

Минимизируем количество глобальных синглтонов. На старте проекта используется ровно **один** Autoload:
1. **`CombatEvents`** (`res://scripts/autoload/combat_events.gd`) — типизированная шина сигналов боя.

> *Аналогия с фронтендом:* вместо глобального `window.state`, который все мутируют, у нас есть только строго типизированный `EventEmitter` (`CombatEvents`), а само состояние боя живет локально внутри `MatchController` и `Fighter`.
