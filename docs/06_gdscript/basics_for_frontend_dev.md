# 06. GDScript 4 для фронтенд-разработчика (TypeScript → GDScript)

> GDScript — встроенный язык Godot, по синтаксису очень похожий на **Python**, но с поддержкой **строгой статической типизации** (как в TypeScript). Если ты знаешь TS/JS, ты прочитаешь 90% кода уже через 10 минут.

---

## 1. Главные отличия синтаксиса от TypeScript

| Фича | TypeScript / JS | GDScript 4 |
|---|---|---|
| Блоки кода | Фигурные скобки `{ ... }` | **Отступы (табы)** + двоеточие `:` (как в Python) |
| Точка с запятой | `;` | Не нужна |
| Пустое тело функции | `{}` | Ключевое слово `pass` |
| Комментарии | `//` и `/** ... */` | `#` и `##` (докстринг для подсказок в редакторе) |
| Логические операторы | `&&`, `\|\|`, `!` | **`and`**, **`or`**, **`not`** |
| Пустое значение | `null` / `undefined` | Только **`null`** |
| Булевы | `true` / `false` | `true` / `false` |
| `else if` | `else if (...)` | **`elif ...:`** |
| Тернарник | `cond ? a : b` | **`a if cond else b`** |
| Текущий объект | `this` | **`self`** (обычно можно опускать) |
| Сравнение | `===` / `!==` | `==` / `!=` (типы здесь и так строгие!) |

---

## 2. Переменные, константы и типы

В отличие от JS, где все числа — `number`, в GDScript **целые (`int`) и дробные (`float`) разделены**.

```gdscript
# Переменные (var — аналог let)
var player_id: int = 1
var speed: float = 150.0        # Лучше писать .0 для float
var is_grounded: bool = true
var title: String = "Office Kombat"

# Вывод типа (как в TS, когда пишешь `let x = 5`) — оператор `:=`
var total := 5 + 3              # GDScript сам поймет, что это int

# Константы (вычисляются на этапе компиляции)
const PHYSICS_FPS: int = 60
const FIXED_DT: float = 1.0 / float(PHYSICS_FPS)
```

> **Осторожно с делением целых чисел!**
> В GDScript `1 / 60` дает **`0`** (целочисленное деление, как в C++/Java!), а `1.0 / 60.0` дает `0.016666...`. Поэтому в `CombatConstants` мы явно пишем `1.0 / float(PHYSICS_FPS)`.

### `String` vs `StringName` (`&"idle"`)
- `String` — обычная строка для текста игроку (`"TICK: 120"`).
- `StringName` (пишется с амперсандом **`&"idle"`**) — уникальная интернированная строка (ближайший аналог в JS — **`Symbol.for("idle")`**).
  - Сравниваются за `O(1)` (по адресу в памяти, а не посимвольно).
  - Используем для ID состояний (`&"idle"`, `&"jump"`), имен действий (`&"p1_left"`) и имен ударов (`&"uppercut"`).

### `Variant`
Аналог `any` / `unknown` в TypeScript — переменная может хранить любой тип. В нашем проекте используем его **очень редко**, только там, где реально нужен полиморфный payload (например, `FighterState.enter(payload: Variant = null)`).

---

## 3. Коллекции (Массивы и Словари)

```gdscript
# Типизированный массив (TS: StringName[])
var actions: Array[StringName] = [&"p1_up", &"p1_down"]
actions.append(&"p1_left")      # аналог .push()
actions.is_empty()              # аналог .length === 0
actions.size()                  # аналог .length

# Упакованный массив строк — быстрее и компактнее обычного Array[String]
var parts: PackedStringArray = PackedStringArray()
parts.append("L")
parts.append("HP")
var joined: String = " ".join(parts)  # -> "L HP" (как parts.join(" "))

# Типизированный словарь (TS: Record<StringName, FighterState> / Map)
var _states: Dictionary[StringName, FighterState] = {}
_states[&"idle"] = idle_state
if _states.has(&"idle"):        # аналог map.has("idle")
	var s: FighterState = _states[&"idle"]
_states.clear()
```

---

## 4. Функции и циклы

```gdscript
# Имя функции, типы аргументов и возвращаемый тип после `->`
func get_relative_horizontal(facing_dir: int) -> int:
	return get_horizontal() * facing_dir

# Ничего не возвращает -> `void`
# Подчеркивание перед именем `_delta` говорит компилятору:
# «да, я знаю, что этот аргумент не используется, не ругайся предупреждением!»
func _physics_process(_delta: float) -> void:
	pass

# Цикл for (аналог `for (const child of getChildren())`)
for child: Node in get_children():
	if child is FighterState:
		continue                # пропустить итерацию

# Оператор `match` — аналог `switch` в JS, но БЕЗ `break` (ветки не «проваливаются»!)
# Несколько значений через запятую, а `_:` — аналог `default:`.
match hit_level:
	MoveData.HitLevel.HIGH, MoveData.HitLevel.MID:
		return true
	MoveData.HitLevel.LOW:
		return _is_crouching
	_:
		return false
```

### Форматирование строк (оператор `%`)
Аналог шаблонных строк `` `${tag} | ${hp}` `` в JS (используется формат `printf`):
```gdscript
"TICK: %d" % tick                       # %d — целое число (int)
"Ошибка в '%s'" % action_name           # %s — строка (String / StringName)
"pos:(%3.0f,%3.0f)" % [x, y]            # %3.0f — float шириной 3 символа, 0 знаков после запятой
"%-6s" % "idle"                         # %-6s — строка, выровненная по левому краю до 6 символов
```

---

## 5. `enum` и битовые флаги (как в `InputFrame`)

В `input_frame.gd` и `combat_constants.gd` мы используем **битовые маски**. Это супер-полезный прием из системного программирования и геймдева:

```gdscript
enum ButtonFlag {
	NONE  = 0,       # 0000
	UP    = 1 << 0,  # 0001 (1) — единица сдвинута влево на 0 бит
	DOWN  = 1 << 1,  # 0010 (2) — на 1 бит
	LEFT  = 1 << 2,  # 0100 (4) — на 2 бита
	RIGHT = 1 << 3,  # 1000 (8) — на 3 бита
}
```

Четыре операции, которые полностью покрывают работу с флагами:
1. **Включить флаг (`|=` — битовое ИЛИ):**
   `held |= ButtonFlag.UP` → в числе зажигается бит `UP` (`0000 | 0001 = 0001`).
2. **Проверить флаг (`&` — битовое И):**
   `(held & ButtonFlag.UP) != 0` → вернет `true`, если бит `UP` включен.
3. **Выключить флаг (`&= ~` — И с инверсией):**
   `held &= ~LR_MASK` → гасит биты `LEFT` и `RIGHT`, не трогая остальные кнопки (наш SOCD!).
4. **Поймать момент нажатия (`held & ~_prev_held`):**
   Бит равен `1`, **только** если кнопка нажата сейчас (`1`) **и** не была нажата на прошлом тике (`0`). Это наш детерминированный `just_pressed`!
