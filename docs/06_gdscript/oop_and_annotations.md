# 06. ООП, классы и аннотации в GDScript 4

> В GDScript **один файл `.gd` = ровно один класс**. Никаких `import` / `export default` писать не нужно — если дать классу имя через `class_name`, Godot сам сделает его видимым во всем проекте (и в автодополнении).

---

## 1. `class_name` и `extends`

```gdscript
class_name WalkState       # Имя этого класса (PascalCase) — теперь его можно использовать как тип
extends FighterState       # От какого класса наследуемся (обязательно!)
```
- **Файл без `class_name`:** тоже класс, но анонимный — чтобы его создать, пришлось бы делать `preload("res://...")`. В нашем проекте мы даем `class_name` каждому скрипту.
- **Нет `private` / `protected`:** в GDScript нет жестких модификаторов доступа. По соглашению (как в Python) всё, что начинается с подчеркивания `_`, считается **приватным** (`_current_tick`, `_apply_physics()`).
- **Нет ключевого слова `override`:** чтобы переопределить метод родителя (как `enter()` или `physics_step()` в `WalkState`), просто объявляешь метод с таким же именем и сигнатурой.

---

## 2. Базовая триада: `RefCounted` vs `Resource` vs `Node`

При создании нового `.gd` файла всегда выбирай один из трех базовых классов:

| Базовый класс | Когда использовать | Как создается | Как удаляется из памяти | Примеры в проекте |
|---|---|---|---|---|
| **`RefCounted`** | Чистая логика / DTO / вспомогательные объекты **без** места в сцене | `InputFrame.new()` | **Автоматически** (счетчик ссылок, как GC в JS) | `CombatConstants`, `InputFrame`, `InputProvider`, `LocalInputProvider` |
| **`Resource`** | **Данные**, которые можно сохранить на диск (`.tres`) и править в Инспекторе | `MoveData.new()` или создать `.tres` в редакторе | **Автоматически** (наследуется от `RefCounted`) | `RectangleShape2D`, будущие `FighterData`, `MoveData` |
| **`Node`** *(и его дети: `Node2D`, `CharacterBody2D`…)* | То, что **живет в дереве сцены**, имеет детей, визуал или получает `_ready` / `_physics_process` | В редакторе или `scene.instantiate()` | **Вручную** через `queue_free()` (или автоматически при удалении родителя) | `Fighter`, `StateMachine`, `IdleState`, `MatchController`, `DebugOverlay` |

> **Запомни разницу:** если ты в скрипте пишешь `extends RefCounted`, такой скрипт **нельзя** перетащить на ноду в панели Scene — он используется напрямую из кода.

---

## 3. Конструктор `_init` vs `_ready`

- **`_init(...)`** — аналог `constructor(...)` в TypeScript. Вызывается в момент `.new()` (см. `InputFrame._init` и `LocalInputProvider._init`).
  - Для `Node` в `_init()` **еще нет** доступа к дочерним узлам и значениям из Инспектора (`@export`).
- **`_ready()`** — аналог `onMounted()` в Vue / `useEffect(..., [])` в React. Вызывается, когда нода и все её дети вставлены в сцену, а `@export` и `@onready` уже заполнены.

---

## 4. Аннотации `@export` и `@onready` + оператор `$`

### `@export` — «пропсы» в Инспекторе
Выносит переменную в правую панель **Inspector** в редакторе Godot, чтобы её можно было менять мышкой **без правки кода** (и задавать разной для `FighterP1` и `FighterP2`!).
```gdscript
@export var walk_forward_speed: float = 150.0   # Поле ввода числа
@export var p1_color: Color = Color(0.31, 0.66, 0.87, 1.0)  # Палитра цвета
@export var fighter_p1: Fighter                 # Слот "Assign..." для ссылки на ноду типа Fighter

# Группировка полей в красивый сворачиваемый заголовок в Инспекторе:
@export_group("Frame Data (60 FPS ticks)")
# Ограничение диапазона (появляется ползунок от 1 до 120):
@export_range(1, 120) var startup_frames: int = 5
```

### `@onready` и `$` — «`useRef`» для дочерних нод
- **`$PushboxShape`** — это короткая запись для `get_node("PushboxShape")` (поиск дочерней ноды по имени/пути, как `this.element.querySelector(...)`).
- **`@onready`** — откладывает инициализацию переменной до момента запуска `_ready()`, когда дочерние ноды уже точно существуют.
```gdscript
@onready var _pushbox_shape: CollisionShape2D = $PushboxShape
@onready var _body_rect: ColorRect = $Visuals/BodyRect  # Путь к «внуку» через `/`
```
- **Хорошее правило:** `$` используем **только вниз** к своим личным «внутренним» детям внутри одной сцены (`fighter_base.tscn`). Для связи между «соседями» или вверх к родителю используем `@export` или сигналы (`signal`).

---

## 5. Проверка и приведение типов: `is` и `as`

Когда Godot возвращает общий тип (`Node`, `Resource`, `Variant`), мы безопасно сужаем его (type narrowing):

```gdscript
# `is` — проверка типа (аналог `instanceof` в JS)
if payload is InputFrame:
	# `as` — безопасное приведение типа (если тип не совпадет, вернет null, а не упадет)
	var frame: InputFrame = payload as InputFrame
	launch_dir = frame.get_horizontal()
```

То же самое в `Fighter.set_crouching_pose()`:
```gdscript
# У CollisionShape2D свойство .shape имеет базовый тип Shape2D,
# а свойство .size есть только у его наследника RectangleShape2D:
var rect_shape: RectangleShape2D = _pushbox_shape.shape as RectangleShape2D
if rect_shape != null:
	rect_shape.size = Vector2(body_width, height)
```

---

## 6. Сигналы (`signal`) — паттерн Observer

В GDScript паттерн Observer встроен прямо в синтаксис. У нас он используется в `CombatEvents` (Autoload):
```gdscript
# 1. Объявление (в scripts/autoload/combat_events.gd)
signal hit_landed(hit_info: HitInfo)

# 2. Отправка (в MatchController — аналог emit / dispatchEvent)
CombatEvents.hit_landed.emit(hit_info)

# 3. Подписка (в ArenaCamera._ready и DebugOverlay._ready — аналог addEventListener)
CombatEvents.hit_landed.connect(_on_hit_landed)
```
> **Как работает `.connect()` с методом:** при удалении подписчика (например, `ArenaCamera` при смене сцены) Godot **сам** отпишет его от сигнала — утечек памяти, как при забытом `removeEventListener` в JS, не происходит!

---

## 7. Вложенные классы, `static func` и `Callable` (коллбеки)

### Вложенный класс (`class Entry:`)
Если маленькая структура данных нужна **только** внутри одного файла (как одна ячейка `InputBuffer.Entry` или результат `CommandRecognizer.RecognizedCommand`), не обязательно плодить отдельный `.gd` файл — можно объявить её прямо внутри (по умолчанию наследуется от `RefCounted`):
```gdscript
class Entry:
	var valid: bool = false
	var tick: int = -1

# Снаружи тип указывается через точку:
var entry: InputBuffer.Entry = buffer.get_entry(0)
```

Вложенный класс может наследовать и **ноду** — тогда это «приватный компонент» файла (Шаг 9.2, фон VS-заставки):
```gdscript
# scripts/ui/vs_screen_panel.gd
class VsDecor:
	extends Control          # extends пишется ПЕРВОЙ строкой тела вложенного класса

	var bolt_strength: float = 0.0

	func _draw() -> void:
		draw_line(Vector2.ZERO, size, Color.WHITE)

# Внутри VsScreenPanel создается как обычная нода:
_decor = VsDecor.new()
_stage.add_child(_decor)
```
> Аналогия: вспомогательный компонент, объявленный в том же `.vue`/`.tsx` файле и не экспортируемый наружу. Глобального `class_name` у него нет, поэтому в окне `Create New Node` редактора он не появится.

### Статические методы (`static func`)
Метод принадлежит самому **классу**, а не конкретному экземпляру (как `static` в TypeScript). Не имеет доступа к `self` и вызывается без `.new()`:
```gdscript
static func token_to_button_flag(token: InputToken) -> int:
	...

var flag: int = MoveData.token_to_button_flag(last_token)
```

### `Callable` — ссылка на функцию (коллбек)
Аналог передачи функции-коллбека `(move) => boolean` в TypeScript (например, предикат в `CommandRecognizer.poll_move`):
```gdscript
# Передаем метод БЕЗ круглых скобок — он автоматически привязан к `self`!
_command_recognizer.poll_move(input_buffer, _combat_moves, stance, _can_use_move)

# Вызываем внутри получателя:
if can_use_predicate.is_valid() and not bool(can_use_predicate.call(move)):
	continue
```

### Анонимные функции / Лямбды (`func() -> void:`)
Прямой аналог стрелочных функций `() => { ... }` в TypeScript (включая замыкание локальных переменных, например индекса кнопки в цикле `MainMenuPanel`):
```gdscript
var idx: int = i
btn.pressed.connect(func() -> void: _activate_index(idx))
```

### `call_deferred("method_name")`
Аналог `queueMicrotask(...)` / `setTimeout(..., 0)` во фронтенде: откладывает вызов метода до конца текущего кадра (используем в `GameFlowOverlay._ready()`, чтобы дождаться завершения `_ready()` у родителя `TestArena`).
