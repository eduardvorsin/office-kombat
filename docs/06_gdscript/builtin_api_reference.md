# 06. Шпаргалка по встроенным классам и методам API Godot

> Живой справочник **только по тем встроенным методам, свойствам и функциям**, которые уже реально встречаются в нашем коде. Пополняется на каждом этапе разработки.

*(Подсказка: прямо в редакторе Godot можно зажать **`Ctrl` + клик** по любому встроенному слову вроде `move_and_slide` или `Rect2`, чтобы мгновенно открыть встроенную офлайн-документацию движка!)*

---

## 1. Базовые типы-структуры (Value Types)

### `Vector2` — 2D-вектор `(x, y)`
Используется для координат (`position`), размеров (`size`) и скорости (`velocity`).
- `Vector2(24.0, 56.0)` — создание (`Vector2.ZERO` = `(0, 0)`).
- `v.x`, `v.y` — доступ к осям (`float`).
- Поддерживает математику напрямую: `center - box_size * 0.5`.
- **`v.lerp(to: Vector2, weight: float) -> Vector2`** — плавная линейная интерполяция от `v` к `to` (используем для плавного слежения `ArenaCamera`).

### `Rect2` — 2D-прямоугольник `(position, size)`
- `Rect2(top_left: Vector2, size: Vector2)` — создание по левому верхнему углу и размеру.
- `rect.size` — `Vector2` ширины и высоты.
- **`rect.intersects(other: Rect2) -> bool`** — возвращает `true`, если два прямоугольника **перекрываются** (касание ровно по границе возвращает `false`). Используем для `Pushbox` и `Hitbox ↔ Hurtbox`.
- **`rect.intersection(other: Rect2) -> Rect2`** — возвращает **прямоугольник пересечения** двух `Rect2`.
- **`rect.get_center() -> Vector2`** — центр прямоугольника (вместе с `intersection()` дает точную `contact_point` удара для будущих искр!).

### `Color` — цвет `(r, g, b, a)`
- `Color(0.31, 0.66, 0.87, 1.0)` — каналы задаются от **`0.0` до `1.0`** (не от `0` до `255`!). Есть готовые константы вроде `Color.WHITE`.
- **`color.lerp(to: Color, weight: float) -> Color`** — смешивает два цвета (используем, чтобы слегка осветлить бойца в блоке).
- **`color.darkened(amount: float) -> Color`** — затемняет цвет (используем для поверженного бойца в `DeadState`).

### `Vector2i` — целочисленный 2D-вектор `(x: int, y: int)`
- Аналог `Vector2`, но поля `int`, а не `float` (удобно возвращать пару целых чисел, как `Vector2i(button_age, button_flag)` в `CommandRecognizer`).

---

## 2. Методы нод

### `Node`
- **`get_children() -> Array[Node]`** — возвращает массив всех прямых дочерних нод (используем в `StateMachine.setup()` для сбора состояний).
- **`get_node(path) -> Node`** — короткая запись `$Path` (используем в `@onready`).
- **`add_child(node: Node) -> void`** — вставляет созданную в коде ноду в дерево сцены (запускает её `_ready()`).
- **`move_child(child: Node, to_index: int)`** — меняет порядок дочерней ноды (например, `move_child(p1_portrait, 0)` ставит портрет самым левым в `HBoxContainer`).
- **`get_child(idx: int) -> Node`** — возвращает прямого ребенка по индексу.
- **`queue_free() -> void`** — помечает ноду на безопасное удаление в конце текущего кадра (уничтожает также всех её детей).
- **`name: StringName`** — имя ноды в дереве Scene (удобно для логов и `push_warning`).

### `ShaderMaterial`
- **`set_shader_parameter(name: StringName, value)`** — передает значение в `uniform`-переменную шейдера `.gdshader` (например, `flash_amount`, `wear_amount`, `use_mirror_tint`).

### `ResourceLoader` и `load()`
- **`ResourceLoader.exists(path: String) -> bool`** — проверяет, существует ли файл ресурса до загрузки.
- **`load(path: String) -> Resource`** — загружает `.wav`, `.gdshader`, `.png` или `.tres` по пути `res://...` во время выполнения (с внутренним кэшированием).

### `PackedScene` (упакованный файл `.tscn`)
- **`instantiate() -> Node`** — создает в памяти новый экземпляр сцены (используем для спавна `projectile_base.tscn`).

### `Array` (дополнительные методы)
- **`append_array(other: Array)`** — добавляет все элементы `other` в конец массива (аналог `arr.push(...other)`).
- **`resize(size: int)`** — задает фиксированную длину массива (используем для кольцевого буфера на 90 ячеек).
- **`fill(value)`** — заполняет все ячейки массива одним значением (аналог `Array.prototype.fill`).
- **`remove_at(index: int)`** — удаляет элемент по индексу (аналог `arr.splice(index, 1)`).

### `CanvasItem` (общий родитель `Node2D` и `Control`)
- **`visible: bool`** — скрыть/показать ноду (`_visual.visible = false`, как `display: none`).
- **`modulate: Color`** — множитель цвета и прозрачности для ноды **и всех её детей** (`_visuals.modulate.a = 0.45` — аналог CSS `opacity: 0.45`, используем для мигания неуязвимости).
- **`_draw() -> void` и `queue_redraw()`** — встроенный 2D Canvas API (как `<canvas>` в браузере!): `draw_rect`, `draw_line`, `draw_arc`, `draw_colored_polygon`, `draw_set_transform`. Godot вызывает `_draw()` только после `queue_redraw()`. Используем в `VfxManager` (искры, листы A4, папки), `DamageOverlay` (пластырь, ссадины, разрывы) и `Fighter` (контактная тень на полу).

### `Node2D`
- **`position: Vector2`** — позиция относительно родителя.
- **`global_position: Vector2`** — абсолютная позиция в мире (используем для сравнения позиций P1 и P2 и границ арены).
- **`scale: Vector2`** — масштаб (по умолчанию `(1, 1)`). `scale.x = -1.0` отзеркаливает `Visuals` по горизонтали.
- **`rotation: float`** — угол поворота в **радианах** (`PI * 0.5` = 90°, используем для падения прямоугольника на спину при нокдауне).

### `CollisionObject2D` (родитель `Area2D`, `CharacterBody2D` и `StaticBody2D`)
- **`collision_layer: int`** — битовая маска слоев, **на которых находится** это тело.
- **`collision_mask: int`** — битовая маска слоев, **с которыми оно сталкивается**.

### `Area2D` (`Hitbox` и `Hurtbox`)
- **`monitoring: bool`** — ищет ли зона пересечения сама.
- **`monitorable: bool`** — могут ли другие зоны обнаружить эту зону.

### `Camera2D` (`ArenaCamera`)
- **`zoom: Vector2`** — увеличение камеры (`Vector2(1.2, 1.2)`).
- **`offset: Vector2`** — временный сдвиг для `Screen Shake`.
- **`limit_left / right / top / bottom: int`** — границы, за которые камера не выходит.
- **`make_current() -> void`** — активирует камеру.

### `CharacterBody2D` (наш `Fighter`)
- **`velocity: Vector2`** — встроенный вектор желаемой скорости в **пикселях/секунду**.
- **`move_and_slide() -> bool`** — двигает тело согласно `velocity` (само умножает на `1/60` внутри `_physics_process`!), автоматически останавливает о пол/стены (`collision_mask`) и обнуляет вертикальную скорость при приземлении.
- **`is_on_floor() -> bool`** — возвращает `true`, если на последнем вызове `move_and_slide()` тело коснулось поверхности снизу (пола).

### `Control` / `ColorRect` / `Label`
- `control.size: Vector2`, `control.position: Vector2` — размер и позиция UI-элемента.
- **`control.mouse_filter`** — `Control.MOUSE_FILTER_IGNORE` (аналог CSS `pointer-events: none`), чтобы игровые прямоугольники не перехватывали клики.
- `color_rect.color: Color` — цвет заливки.
- `label.text: String` — отображаемый текст.
- **`add_theme_font_size_override(name: StringName, font_size: int)`** — переопределяет размер шрифта конкретного `Label` прямо из кода (аналог inline `style={{ fontSize: 10 }}`).
- **`add_theme_color_override(...)`** / **`add_theme_constant_override(...)`** — то же самое для цвета и смещения тени текста (используем в `DebugOverlay._ready()`).
- **`add_theme_stylebox_override(name, stylebox)`** — задает CSS-подобную стилизацию (`StyleBoxFlat` для цвета фона/рамки и `StyleBoxEmpty` для прозрачного фона) прямо из кода (используем в `BattleHUD`).
- **`set_anchors_preset(preset)`** — быстро выставляет якоря UI (`PRESET_FULL_RECT`, `PRESET_TOP_WIDE`, `PRESET_CENTER`).

### `Node._unhandled_input(event: InputEvent)` и управление деревом
- Вызывается, когда нажатие клавиши/мыши не было перехвачено UI-элементом (кнопкой). Используем в `DebugOverlay` и меню (`InputEventKey`, проверка `not event.echo` исключает автоповтор при удержании).
- **`get_viewport().set_input_as_handled()`** — аналог `event.stopPropagation()` в DOM: помечает событие как обработанное, чтобы родительские ноды не среагировали на этот же `Esc` повторно в том же кадре.
- **`get_tree().paused = true / false`** — глобальная заморозка/разморозка игрового мира (меню с `process_mode = PROCESS_MODE_ALWAYS` продолжают работать).
- **`get_tree().quit()`** — закрытие игры (кнопка `QUIT GAME`).

### `Resource`
- **`duplicate() -> Resource`** — создает независимую копию ресурса в памяти (используем для `PushboxShape.shape`, чтобы P1 и P2 не делили один прямоугольник).

---

## 3. Синглтоны ввода (используются только в `LocalInputProvider`!)

### `Input`
- **`Input.is_action_pressed(action: StringName) -> bool`** — возвращает `true` на каждом тике, пока зажата клавиша, привязанная к `action` в **Input Map**.
- *(Примечание: `Input.is_action_just_pressed()` мы намеренно **не** используем — вместо него вычисляем `held & ~_prev_held` для детерминизма.)*

### `InputMap`
- **`InputMap.has_action(action: StringName) -> bool`** — проверяет, заведено ли такое действие в настройках проекта (защита от спама ошибками при опечатке).
- С Шага 11.1 Input Map еще и **меняется из кода** (`GamepadBindings`): кнопки геймпада добавляются в те же действия. Методы — в разделе 14.

---

## 4. Глобальные функции (`@GlobalScope`) — доступны везде без импорта

| Функция | Аналог в JS | Что делает |
|---|---|---|
| `absf(x: float) -> float` | `Math.abs(x)` | Модуль дробного числа (суффикс `f` = для `float`, `i` = для `int`) |
| `minf` / `maxf` / `mini` / `maxi(a, b)` | `Math.min` / `Math.max` | Минимум / максимум (`i` — для `int`, `f` — для `float`) |
| `range(start, stop, step)` | `for (let i = start; i > stop; i += step)` | Последовательность целых чисел; `range(n - 1, -1, -1)` — обратный цикл (правая граница `stop` не включается!) |
| `clampf(val, min, max) -> float` | `Math.min(max, Math.max(min, val))` | Зажимает число в диапазоне `[min, max]` |
| `lerpf(from, to, weight) -> float` | `from + (to - from) * weight` | Линейная интерполяция (плавный зум камеры) |
| `move_toward(from, to, delta) -> float` | — | Двигает число `from` к `to` ровно на шаг `delta`, **не проскакивая** цель (используем для трения при `pushback` и затухания `Screen Shake`) |
| `randf_range(from, to) -> float` | `from + Math.random() * (to - from)` | Случайный `float` — **разрешен только в косметике** (`Screen Shake`), в бою запрещен! |
| `is_equal_approx(a, b) -> bool` | `Math.abs(a - b) < 1e-5` | Безопасное сравнение двух `float` с учетом погрешности |
| `ceili(x: float) -> int` | `Math.ceil(x)` | Округление `float` **вверх** до `int` (переводим оставшиеся тики раунда в секунды) |
| `sin(x)` / `cos(x)` | `Math.sin` / `Math.cos` | Синус и косинус (в радианах) — пошатывание `Dizzy`, порхание листов A4, овал тени |
| `PI` / `TAU` | `Math.PI` / `2 * Math.PI` | `PI` ≈ 3.14159 (180°), `TAU` ≈ 6.28318 (полный круг 360°) |
| `Enum.keys()[value]` | `Enum[value]` | Возвращает имя ключа `enum` по его числовому значению (например, `"FIGHTING"` для `DebugOverlay`) |
| `float(x)` / `int(x)` / `String(x)` | `Number(x)` / `String(x)` | Явное приведение типа |
| `StringName(s)` | `Symbol.for(s)` | Превращает `String` в быстрый `StringName` |
| `print(...)` | `console.log(...)` | Печать в панель **Output** |
| `push_warning(msg)` | `console.warn(msg)` | Желтое предупреждение в **Output / Debugger** |
| `push_error(msg)` | `console.error(msg)` | Красная ошибка в **Output / Debugger** (не крашит игру) |

---

## 5. `RandomNumberGenerator` и паттерн Strategy (`InputProvider`)

В JavaScript `Math.random()` глобальный и не принимает `seed` — из-за этого в сетевой игре или при записи реплея два клиента получат разные случайные числа, и бой рассинхронизируется.

В Godot 4 есть отдельный класс **`RandomNumberGenerator`** (`extends RefCounted`) — изолированный детерминированный генератор:
- **`var rng: RandomNumberGenerator = RandomNumberGenerator.new()`** — создает собственный экземпляр (никакой другой скрипт не собьет его состояние!).
- **`rng.seed = 200209`** — задает начальное зерно (`uint64`). При одинаковом `seed` последовательность вызовов всегда на 100% идентична на любом ПК.
- **`rng.randf() -> float`** — случайное число от `0.0` до `1.0` (используем для вероятностей `_block_chance`, `_anti_air_chance`, `_fatality_chance`).
- **`rng.randi_range(from: int, to: int) -> int`** — случайное целое число **включительно** с обеих границ `[from..to]` (длительность шага бота в тиках).

### Как это связано с паттерном Strategy в нашем вводе
У нас есть базовый интерфейс `InputProvider` с единственным методом `poll(tick: int) -> InputFrame`, и три взаимозаменяемые стратегии для слота P2 в `MatchController`:
1. **`LocalInputProvider`** — читает клавиши клавиатуры (`Input.is_action_pressed`).
2. **`AIInputProvider`** — детерминированный бот, который формирует `InputFrame` (включая покадровые макросы `↓ → + LP` и фаталити!) и проходит через те же `InputBuffer` и `CommandRecognizer`, что и живой человек.
3. **`DummyInputProvider`** — умный манекен в `TRAINING MODE` (переключается по `F4`), который умеет стоять, приседать, прыгать, ставить авто-блок (`LOW` против подсечки, `HIGH` против удара с воздуха) или делегировать вызов `poll(tick)` внутрь `AIInputProvider` / `LocalInputProvider`!

---

## 6. Типизированные буферы памяти (`PackedInt32Array`) и замер времени (`Time`)

При реализации **Rollback Netcode** игра делает полный снимок мира (`save_state()`) **на каждом кадре** (60 раз в секунду). Чтобы сборщик мусора и аллокатор памяти не тормозили, для больших массивов чисел используем плоские упакованные массивы:

| Тип / Метод Godot | Аналог во фронтенде (JS / TS) | Зачем используем |
|---|---|---|
| `PackedInt32Array` | `Int32Array` (TypedArray) | Непрерывный кусок памяти из 32-битных `int` без оберток `Variant`. В `InputBuffer.save_state()` мы упаковываем все 90 ячеек буфера в **один** `PackedInt32Array` из 630 чисел вместо создания 90 объектов `Dictionary`! |
| `PackedInt64Array` | `BigInt64Array` | Плоский массив 64-битных целых — хранит эталонные 64-битные хэши всех 1200 тиков в `DeterminismVerifier`. |
| `rng.state` | Внутренний курсор PRNG | В отличие от `rng.seed`, свойство `rng.state` хранит **текущую позицию** генератора после `N` вызовов `randf()` — позволяет сохранить и откатить даже «мысли» бота! |
| `Time.get_ticks_usec() -> int` | `performance.now() * 1000` | Монотонный таймер в **микросекундах** с момента запуска движка (только для профайлинга/замера скорости автотеста, никогда не для боевой логики!). |

---

## 7. Сетевое API, бинарные буферы и UI-ввод (`ENet`, `StreamPeerBuffer`, `LineEdit`, `call_deferred`)

| Класс / Метод Godot | Аналог во фронтенде (JS / TS) | Зачем используем в `Office Kombat` |
|---|---|---|
| `ENetMultiplayerPeer` (`create_server`, `create_client`, `put_packet`, `get_packet`) | Сырой UDP/WebRTC DataChannel | Низкоуровневый транспорт в `ENetTransport`. Позволяет выбирать режим доставки (`TRANSFER_MODE_RELIABLE` для `HELLO`/`START`/`STATE_HASH` и `TRANSFER_MODE_UNRELIABLE` для ежекадровых пакетов `INPUT` на 60 Гц). |
| `StreamPeerBuffer` (`put_u8`, `put_u16`, `put_32`, `get_u16`, `data_array`) | `ArrayBuffer` + `DataView` | Запись и чтение компактных бинарных пакетов вручную (`PackedByteArray`) вместо тяжелого JSON или `Variant`-сериализации. |
| `LineEdit` (+ `gui_get_focus_owner()`, `gui_release_focus()`) | `<input type="text">` / `document.activeElement` | Поля ввода IP-адреса и порта в `OnlineLobbyPanel`. Перед обработкой горячих клавиш меню (`A`/`D`/`Space`) проверяем, не печатает ли пользователь сейчас в `LineEdit`. |
| `call_deferred("method", args...)` | `queueMicrotask()` / `setTimeout(fn, 0)` | Отложенный вызов метода **после** завершения текущего цикла. В `ENetTransport` гарантирует, что сигнал отключения не закроет сокет прямо посреди разбора пачки входящих пакетов в `poll()`, а в `GameFlowOverlay` ждет готовности ростера у `TestArena`. |
| `DisplayServer.window_get_mode()` / `window_set_mode()` | `document.fullscreenElement` / `requestFullscreen()` | Управление режимом окна игры (`WINDOW_MODE_WINDOWED` ↔ `WINDOW_MODE_FULLSCREEN`). В `GameFlowOverlay._input()` переключает полноэкранный режим по `F11` или `Alt+Enter` с любого экрана. |

---

## 8. Рисование в `_draw()`, геометрия и шрифты (Шаг 9.1 — аркадный UI)

Все методы ниже вызываются **только внутри `_draw()`** кастомного `Control` / `Node2D` (иначе Godot выдаст ошибку). Координаты — локальные, в пикселях ноды.

| Метод / класс | Аналог в браузере (Canvas 2D / CSS) | Где используем |
|---|---|---|
| `draw_polygon(points, colors, uvs, texture)` | `ctx.fill()` по пути + `createPattern` | Градиентные заливки шкал (цвет на каждую вершину) и портрет, натянутый на пятиугольник через UV в `ArcadePortrait` |
| `draw_colored_polygon(points, color)` | `ctx.fillStyle = c; ctx.fill()` | Черный контур рамки, глянец, деления шкал |
| `draw_circle(center, radius, color)` | `ctx.arc(...)` + `fill()` | Круглые аркадные кнопки `InputGlyph` |
| `draw_line(a, b, color, width)` | `ctx.lineTo` + `stroke()` | Сетка фона `CyberGridBackdrop`. `width = -1` — тонкая линия ровно в 1 физический пиксель при любом масштабе окна |
| `draw_string(font, pos, text, align, width, size, color)` | `ctx.fillText()` | Буквы `F`, `G`, `SPACE` на кнопках. `pos.y` — это **базовая линия**, а не верх текста! |
| `draw_string_outline(...)` | `ctx.strokeText()` | Темная обводка букв на кнопках |
| `draw_style_box(style, rect)` | `div` со стилями внутри canvas | Клавиша под стрелкой, «пилюля» `SPACE` |
| `get_theme_default_font() -> Font` | `getComputedStyle().font` | Шрифт для `draw_string()` |
| `Font.get_ascent(size)` / `get_height(size)` | `measureText().fontBoundingBoxAscent` | Где по вертикали стоят буквы — для градиента в шейдере текста |

### `Geometry2D` — булевы операции над полигонами (как в Figma: Union / Intersect / Offset)
| Метод | Что делает | Где используем |
|---|---|---|
| `Geometry2D.offset_polygon(poly, delta, Geometry2D.JOIN_MITER)` | «Раздувает» (`delta > 0`) или сжимает фигуру с острыми углами. Возвращает **массив** полигонов | Стальная рамка и неоновое свечение вокруг шкал/портретов (`ArcadeStyle.draw_metal_frame`) |
| `Geometry2D.intersect_polygons(a, b)` | Пересечение двух фигур (тоже массив) | Обрезка трапеции шкалы по текущему значению HP (`ArcadeStyle.clip_x`) и полосы глянца (`clip_y`) |

### Полезные мелочи из UI-кода
| Конструкция | Аналог в JS / TS | Пример |
|---|---|---|
| `Color("#071432")` | `'#071432'` в CSS | Палитра `ArcadeStyle` |
| `Color(base, 0.5)` | `rgba(..., 0.5)` | Тот же цвет с другой прозрачностью |
| `c.lerp(other, t)` / `c.lightened(0.6)` / `c.darkened(0.4)` | `mix()` / `lighten()` / `darken()` в SCSS | Градиенты и мигание шкалы при низкой HP |
| `c.get_luminance()` | формула яркости из WCAG | Черная или белая буква на цветной кнопке (`readable_text_on`) |
| `Rect2.expand(point)` / `grow(by)` / `get_center()` | `DOMRect` + ручная математика | Границы полигона, отступ «пилюли» |
| `Vector2.posmod(m)` / `fposmod(x, m)` | `((x % m) + m) % m` | Бесконечная прокрутка сетки фона без отрицательных остатков |
| `static var _text_shader: Shader` | `static` поле класса в TS | Шейдер загружается один раз на всю игру |
| `var value: float = 0.0:` + блок `set(v):` | `set value(v) { ... }` (аксессор) | Сеттер `ArcadeGauge.value` сам вызывает `queue_redraw()` при изменении |
| `label.resized.connect(func() -> void: ...)` | `ResizeObserver` | Пересчет градиента текста при изменении размера `Label` |
| `PackedStringArray.slice(1)` + `" ".join(...)` | `arr.slice(1).join(" ")` | `"High Punch"` → `"H.PUNCH"` в Move List |

---

## 9. Ссылки vs копии: `Array`, `Dictionary` и `duplicate()`

`Array` и `Dictionary` в GDScript — **ссылочные типы**, как массивы и объекты в JS. Присваивание не копирует данные:

```gdscript
# БАГ (был в Fighter._load_fighter_data до Шага 9.1):
_fatalities = fighter_data.fatalities   # та же самая ссылка на массив внутри .tres!
_fatalities.clear()                      # при следующем setup() очищает И ресурс тоже

# ИСПРАВЛЕНИЕ:
_fatalities = fighter_data.fatalities.duplicate()   # поверхностная копия (как [...arr] в JS)
```

Почему это особенно коварно в Godot: `load()` кэширует ресурсы. Испорченный массив внутри `coder_data.tres` остается пустым для **всех** последующих матчей, пока игра не будет перезапущена.

| Метод | Аналог в JS | Когда нужен |
|---|---|---|
| `array.duplicate()` | `[...arr]` | Своя копия списка, элементы (ресурсы) общие |
| `array.duplicate(true)` | `structuredClone(arr)` | Глубокая копия вложенных `Array` / `Dictionary` |
| `resource.duplicate()` | `{ ...obj }` | Свой экземпляр ресурса (см. `PushboxShape` выше); вложенные под-ресурсы остаются общими, пока не передан `true` |

---

## 10. Экраны-заставки и данные для них (Шаг 9.2)

| Конструкция | Аналог в JS / CSS | Где используем |
|---|---|---|
| `@export var rival_taunts: Dictionary[StringName, String] = {}` | `Record<string, string>` в JSON-конфиге | Подколки в `FighterData`. В Инспекторе это редактируемая таблица «ключ → значение», в `.tres` хранится как `Dictionary[StringName, String]({ &"bass": "..." })` |
| `dict.get(key, default)` | `map.get(key) ?? default` | `FighterData.get_taunt_against()`: нет реплики для пары — берем `win_quote` |
| `1.0 - pow(1.0 - t, 3.0)` | `cubic-bezier(0.33, 1, 0.68, 1)` (ease-out) | Въезд портретов и «VS» в `VsScreenPanel`, въезд экрана победителя |
| `ease(t, curve)` | `easing` в Web Animations API | Встроенная альтернатива: `curve > 1` — ease-in, `0 < curve < 1` — ease-out |
| `fmod(x, m)` | `x % m` для `float` | «Потрескивание» молний: `fmod(_time * 7.0, 1.0) < 0.35` |
| `control.pivot_offset` + `control.scale` | `transform-origin` + `transform: scale()` | «VS» вырастает из центра, а не из левого верхнего угла |
| сигнал `control.gui_input(event)` | `element.addEventListener('click')` | Клик по фону пропускает VS-заставку |
| `get_viewport().set_input_as_handled()` для **всех** клавиш | focus trap в модальном окне | VS-заставка и экран победителя не пропускают нажатия в бой и меню под ними |
| `PackedStringArray(["1P", "CPU"])` | `["1P", "CPU"] as const` | Подписи сторон (`_side_tags`) для заставки и экрана победителя |

> **Время vs тики.** Анимации заставок идут в `_process(delta)` в **секундах**: это косметика, к детерминизму боя она не относится. Боевые таймеры (раунд, `FINISH HIM`) по-прежнему считаются только в целых тиках в `_physics_process` (правило 2 из `00_AI_CONTEXT.md`).

---

## 11. Звук: громкость, шины, потоки и синтез (Шаг 9.3)

| Метод / класс | Аналог в браузере (Web Audio API) | Где используем |
|---|---|---|
| `linear_to_db(0.5)` → `-6.02` / `db_to_linear(-6.0)` → `0.5` | `20 * Math.log10(gain)` | Кроссфейд анимирует линейную громкость и пишет в `volume_db` уже децибелы |
| `AudioServer.add_bus()` / `set_bus_name()` / `set_bus_send()` / `get_bus_index()` | `new GainNode()` + `connect()` | `AudioBuses.ensure_bus()` создает шины `Music` и `SFX` со связью в `Master` |
| `AudioServer.set_bus_volume_db(idx, db)` / `set_bus_mute(idx, on)` / `is_bus_mute(idx)` | `gainNode.gain.value` | Громкость музыки −9 dB, mute по `F9` |
| `AudioServer.add_bus_effect(idx, effect)` / `get_bus_effect(idx, i)` | `BiquadFilterNode` в цепочке | Фильтр низких частот на шине `Music` |
| `AudioStreamWAV.loop_mode` / `loop_begin` / `loop_end` (в сэмплах) | `source.loop`, `loopStart`, `loopEnd` | Зацикливание сгенерированных `.wav` |
| `AudioStreamOggVorbis.loop` / `AudioStreamMP3.loop` | `audio.loop = true` | Зацикливание своих треков игрока |
| `stream.get_length()` | `audioBuffer.duration` | Длина трека в секундах → `loop_end = длина × mix_rate` |
| `create_tween().tween_method(f.bind(i), from, to, sec)` | `requestAnimationFrame` + интерполяция | Плавное изменение громкости плеера `i` |
| `AudioStreamWAV.new()` + `data` + `save_to_wav(path)` | `new Blob([wavBytes])` | Генератор пишет треки в `assets/audio/music/` |
| `PackedFloat32Array` | `Float32Array` | Буфер дорожки синтезатора (сэмплы −1..1) |
| `PackedByteArray.encode_s16(offset, value)` | `DataView.setInt16(offset, v, true)` | Упаковка сэмплов в 16-бит PCM |
| `tanh(x)`, `exp(x)`, `sin(x)`, `fmod(x, 1.0)` | `Math.tanh`, `Math.exp`, ... | Мягкий лимитер, затухания барабанов, осцилляторы, фаза |
| `const Synth = preload("res://...gd")` + `var s: Synth` / `Synth.Voice` | `import Synth from './synth'` | Скрипт без `class_name` как тип, включая вложенные классы. Не засоряет глобальный список классов |
| `extends SceneTree` + `_initialize()` + `quit()`, запуск `godot --headless -s script.gd` | Node-скрипт `node tools/gen.js` | Консольный инструмент без окна: `tools/chiptune/generate_music.gd` |
| `get_tree().set_auto_accept_quit(false)` + `_notification(what)` c `NOTIFICATION_WM_CLOSE_REQUEST` | `window.onbeforeunload` | Перехватываем крестик окна, чтобы сначала заглушить музыку |
| `await get_tree().create_timer(0.15).timeout` | `await new Promise(r => setTimeout(r, 150))` | Пауза перед `quit()` (только для выхода из приложения и UI — в бою таймеры запрещены!) |

---

## 12. Обработка изображений: класс `Image` (Шаг 10.2 — оцифровка арен)

`Image` — картинка в оперативной памяти (массив пикселей, который можно читать и менять). `Texture2D` — та же картинка, загруженная в видеокарту для отрисовки. Инструмент `bake_stages.gd` работает только с `Image`, а игра потом получает готовый PNG.

| Метод | Аналог в браузере (Canvas 2D) | Где используем |
|---|---|---|
| `Image.load_from_file(path)` | `new Image()` + `drawImage` | Читаем `.jpg` из папки с `.gdignore`, мимо импорта Godot |
| `ProjectSettings.globalize_path("res://...")` | — | Превращает `res://` в обычный путь на диске (`/path/to/project/...`) |
| `img.convert(Image.FORMAT_RGB8)` | — | Единый формат: 3 байта на пиксель |
| `img.get_region(Rect2i)` | `ctx.getImageData(x, y, w, h)` | Вырезаем кадр 16:9 из фото |
| `img.resize(w, h, Image.INTERPOLATE_LANCZOS)` | `imageSmoothingQuality = "high"` | Качественное уменьшение до 480×270 |
| `img.resize(w, h, Image.INTERPOLATE_NEAREST)` | `imageSmoothingEnabled = false` | Увеличение ×2 «пиксель в пиксель» |
| `img.get_data()` → `PackedByteArray` | `imageData.data` (`Uint8ClampedArray`) | Быстрый доступ к байтам вместо медленных `get_pixel()` |
| `Image.create_from_data(w, h, false, FORMAT_RGB8, bytes)` | `new ImageData(bytes, w, h)` | Собираем картинку обратно из обработанных байтов |
| `img.fill_rect(Rect2i, color)` / `set_pixel(x, y, color)` | `fillRect` / запись в `data` | Отладочные силуэты бойцов и линия пола |
| `img.save_png(path)` | `canvas.toBlob('image/png')` | Сохраняем готовый фон арены |
| `DirAccess.make_dir_recursive_absolute(path)` | `fs.mkdirSync(p, {recursive: true})` | Папки для результатов генераторов |
| `StreamPeer.get_available_bytes()` | `dataView.byteLength - offset` | Совместимость пакета `START`: нет байта арены — берем арену 0 |
| `TextureRect.stretch_mode = STRETCH_KEEP_ASPECT_COVERED` | `object-fit: cover` | Превью арен на экране STAGE SELECT |

---

## 13. Локализация и настройки (`ConfigFile`, `TranslationServer`, `FontVariation`)

| API / Свойство | Аналог в браузере (JS / CSS) | Где используем |
|---|---|---|
| `ConfigFile.new()` (`load`, `set_value`, `get_value`, `save`) | `localStorage` | `Loc` (`scripts/core/loc.gd`) сохраняет язык в `user://settings.cfg` |
| `TranslationServer.set_locale("ru")` | `i18n.changeLanguage('ru')` | Синхронизация локали движка при старте и переключении EN / RU |
| `ThemeDB.fallback_font` + `FontVariation` | `@font-face` + `font-weight` + `scaleX` | `ArcadeStyle.get_font()` — плотный кириллический шрифт для всех меню и HUD |
| `Engine.get_main_loop()` | `window.dispatchEvent(...)` | Безопасный доступ к Autoload-шине `CombatEvents` внутри `static func` |
| `Label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS` | `text-overflow: ellipsis` | Симметричное обрезание длинных названий приёмов в `CharacterSelectPanel` |

---

## 14. Геймпады, Input Map из кода, окно и громкость (Шаг 11.1)

| API | Аналог в браузере (JS) | Где используем |
|---|---|---|
| `Input.get_connected_joypads() -> Array[int]` | `navigator.getGamepads()` | `GamepadBindings.connected_pads()` — список номеров устройств, «PAD 1» = первый |
| `Input.get_joy_name(device)` / `Input.get_joy_info(device)` | `gamepad.id` | Имя пада в SETTINGS; Xbox или PlayStation (по имени и `vendor_id` Sony `0x054C`) |
| Сигнал `Input.joy_connection_changed(device, connected)` | событие `gamepadconnected` / `gamepaddisconnected` | Пересборка привязок и плашка «ГЕЙМПАД ПОДКЛЮЧЕН» |
| `InputEventJoypadButton` (`device`, `button_index`, `pressed`) | `gamepad.buttons[i].pressed` | Событие кнопки. `JOY_BUTTON_A` — **нижняя** кнопка ромба (`A` у Xbox, `✕` у DualSense) |
| `InputEventJoypadMotion` (`device`, `axis`, `axis_value` −1..1) | `gamepad.axes[i]` | Стик (`JOY_AXIS_LEFT_X/Y`) и курок блока (`JOY_AXIS_TRIGGER_RIGHT`, 0..1) |
| `InputMap.action_add_event(action, event)` / `action_erase_event(action, event)` | `addEventListener` / `removeEventListener` (нужна та же ссылка!) | `GamepadBindings.rebind()` добавляет кнопки пада к `p1_*` / `p2_*` и удаляет ровно свои |
| `InputMap.add_action(name, deadzone)` | — | Необязательное действие-макрос `p1_super` / `p2_super` (OVERDRIVE на `LB`) |
| `InputMap.action_set_deadzone(action, 0.5)` / `action_get_deadzone()` | `threshold` у `IntersectionObserver` | Мертвая зона стика: случайный наклон вверх не дает прыжок |
| `event.is_action(action, exact_match)` | `event.key === binding` | Чьей раскладке принадлежит клавиша (иконки клавиатура / геймпад) |
| `Viewport.push_input(event)` | `element.dispatchEvent(new KeyboardEvent(...))` | Мост меню шлет «клавишу» нодам, **не** трогая состояние `Input` |
| `Input.parse_input_event(event)` + `Input.flush_buffered_events()` | «настоящее» нажатие для всего движка | Только в автотестах: эмуляция кнопок геймпада без самого геймпада |
| `Object.set_meta(name, value)` / `has_meta(name)` | `element.dataset.x` | Метка «это событие сделал мост», чтобы не реагировать на свое |
| `callable.call_deferred(args)` | `queueMicrotask(() => f(args))` | `get_viewport().push_input.call_deferred(key)` — доставка после текущего события |
| `Window.mode` / `size` / `move_to_center()` / `current_screen` | `document.documentElement.requestFullscreen()`, `window.resizeTo()` | `GameSettings.apply_window()` и `F11` |
| `DisplayServer.screen_get_usable_rect(screen)` | `screen.availWidth` / `availHeight` | Окно 1080p не вылезает за монитор ноутбука |
| `DisplayServer.get_name()` | — | `"headless"` в автотестах: окна нет, режим не трогаем |
| `AudioServer.set_bus_volume_db(idx, base_db + linear_to_db(level * level))` | `gain.value = level ** 2` | «Квадратный» регулятор громкости (`AudioBuses.set_level()`) |
| `wrapi(value, min, max)` | `((v - min) % n + n) % n + min` | Перебор по кругу: строки меню, пресеты окна, `OFF → PAD 1 → PAD 2` |
| `_enter_tree()` / `_exit_tree()` | `useEffect(() => { subscribe(); return unsubscribe })` | Мост подписывается на сигнал синглтона `Input` и, уходя из дерева, отписывается и убирает привязки пада (Godot и сам снимает подписку удаленной ноды, но явная уборка понятнее) |

> **`Dictionary[MenuCommand, Key]`** — типизированный словарь с enum-ключами (Godot 4.4+), как `Record<MenuCommand, Key>` в TS. Константные таблицы «команда меню → клавиша P1 / P2» в `GamepadMenuBridge`.

---

## 15. Динамические спрайтшиты `4×5`, целочисленный детерминизм и `draw_texture_rect_region` (Шаг 10.1)

| API / Приём | Аналог в браузере (Canvas / JS) | Где используем |
|---|---|---|
| `CanvasItem.draw_texture_rect_region(tex, dst_rect, src_rect, modulate)` | `ctx.drawImage(sheet, sx, sy, sw, sh, dx, dy, dw, dh)` | `FatalityVfxRenderer._draw_pixel_cat()` вырезает 4 пиксельные позы полосатых котов (`64×64`) из единого атласа `tiger_cats.png` с сохранением фильтра `Nearest` |
| `Texture2D.get_height()` | `img.naturalHeight` | `Fighter._apply_sprite_sheet()` вычисляет число строк сетки (`5` для `1280×1280`, `4` для `1280×1024`) |
| `ResourceLoader.exists(path)` | Проверка доступности ассета до `import()` | `FighterData._resolve_variant_texture()` — безопасный автопоиск `*_dmg1.png` / `*_dmg2.png` по пути базовой текстуры |
| `(current_hp * 100) > 65 * max_hp` | Целочисленная проверка процента без float | `FighterData.compute_damage_stage()` — 100% детерминированный выбор стадии ранений (`0 / 1 / 2`) без погрешности `float` для Rollback Netcode |

---

## 16. WebSocket-транспорт и браузерный Web-рантайм (Web ↔ PC Cross-Play)

| API / Класс | Аналог в браузере (JS) | Где используем |
|---|---|---|
| `WebSocketPeer` (`connect_to_url`, `poll`, `send_text`, `put_packet`, `get_packet`, `was_string_packet`) | `new WebSocket(url)` (`send(str \| ArrayBuffer)`, `onmessage`) | `ENetTransport`: текстовые фреймы несут команды комнат (`HOST`, `JOIN:K7M2`, `PAIRED`), бинарные (`put_packet`) — те же сырые пакеты `RollbackNetManager` без переписывания боевки |
| `OS.has_feature("web")` | Проверка `typeof window !== "undefined"` | Включает безопасный режим для вкладки браузера: скрывает `QUIT GAME` (`MainMenuPanel`), блокирует `window.size` (`GameSettings`) и оставляет только Relay-режим в `OnlineLobbyPanel` |
| `JavaScriptBridge.eval("...")` | Вызов нативного JS в окне браузера | В `ENetTransport` читает `window.location.protocol` (чтобы вовремя предупредить про запрет `ws://` со страниц `https://`) и автоподставляет origin при self-host деплое |
| `DisplayServer.clipboard_set(text)` | `navigator.clipboard.writeText(...)` | Кнопка `КОПИЯ` в `OnlineLobbyPanel` копирует 4-значный код комнаты в буфер обмена |


