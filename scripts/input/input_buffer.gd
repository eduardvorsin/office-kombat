class_name InputBuffer
extends RefCounted
## Кольцевой буфер (Ring Buffer) истории ввода фиксированного размера.
##
## Зачем кольцевой буфер, а не обычный Array с pop_front()?
## Запись идет за O(1) — мы просто перезаписываем самую старую ячейку по кругу
## с помощью остатка от деления (`% capacity`), без сдвигов массива и лишних аллокаций.
##
## Размер 90 тиков (1.5 сек при 60 FPS):
## - Спецприемы сканируют последние ~15 тиков (250 мс).
## - Фаталити на Этапе 4 будут сканировать ~75 тиков (1.25 сек).


## Вложенный класс (inner class): одна запись буфера за 1 физический тик.
## Хранит направления уже в ОТНОСИТЕЛЬНЫХ координатах (FORWARD/BACK) относительно facing_dir.
class Entry:
	var valid: bool = false
	var tick: int = -1
	## -1 = BACK (от врага), 0 = нейтраль, +1 = FORWARD (к врагу).
	var rel_dir_x: int = 0
	## -1 = UP, 0 = нейтраль, +1 = DOWN.
	var dir_y: int = 0
	var held: int = 0
	var just_pressed: int = 0
	## Битовая маска кнопок just_pressed, которые уже были «потрачены» на запуск приема.
	var consumed_buttons: int = 0


const DEFAULT_CAPACITY: int = 90
const HISTORY_DISPLAY_LIMIT: int = 8

var capacity: int = DEFAULT_CAPACITY

var _entries: Array[Entry] = []
## Индекс ячейки, куда будет записан СЛЕДУЮЩИЙ тик.
var _write_index: int = 0
var _count: int = 0
## Тики строго меньше _min_motion_tick игнорируются при поиске направлений спецприемов
## (защита от повторного срабатывания спецприема при двойном нажатии кнопки атаки).
var _min_motion_tick: int = 0

## Компактная история последних заметных событий для DebugOverlay (как в Training Mode).
var _display_history: Array[String] = []
var _last_rel_x: int = 0
var _last_dir_y: int = 0


func _init(p_capacity: int = DEFAULT_CAPACITY) -> void:
	capacity = maxi(p_capacity, 1)
	_entries.resize(capacity)
	for i: int in range(capacity):
		_entries[i] = Entry.new()


## Полностью очищает буфер (при старте/сбросе раунда).
func clear() -> void:
	for entry: Entry in _entries:
		entry.valid = false
		entry.tick = -1
		entry.consumed_buttons = 0
	_write_index = 0
	_count = 0
	_min_motion_tick = 0
	_display_history.clear()
	_last_rel_x = 0
	_last_dir_y = 0


## Записывает новый InputFrame (должен вызываться КАЖДЫЙ тик, включая Hitstop и Hitstun!).
func push(input: InputFrame, facing_dir: int) -> void:
	var entry: Entry = _entries[_write_index]
	entry.valid = true
	entry.tick = input.tick
	entry.rel_dir_x = input.get_relative_horizontal(facing_dir)
	entry.dir_y = int(input.is_down()) - int(input.is_up())
	entry.held = input.held
	entry.just_pressed = input.just_pressed
	entry.consumed_buttons = 0

	_write_index = (_write_index + 1) % capacity
	_count = mini(_count + 1, capacity)

	_record_display_event(entry)


## Возвращает запись возрастом `age` тиков назад (0 = самый последний тик, 1 = прошлый и т.д.).
func get_entry(age: int) -> Entry:
	if age < 0 or age >= _count:
		return null
	# Добавляем capacity перед `%`, чтобы в GDScript не получить отрицательный индекс!
	var index: int = (_write_index - 1 - age + capacity) % capacity
	var entry: Entry = _entries[index]
	return entry if entry.valid else null


## Возвращает количество тиков, доступных для чтения.
func get_count() -> int:
	return _count


## Возвращает минимальный тик, разрешенный для поиска направлений спецприема.
func get_min_motion_tick() -> int:
	return _min_motion_tick


## Помечает кнопку just_pressed как «потраченную», чтобы один клик не запустил 2 удара.
func consume_button(age: int, button_flag: int, reset_motion_history: bool = false) -> void:
	var entry: Entry = get_entry(age)
	if entry == null:
		return
	entry.consumed_buttons |= button_flag
	if reset_motion_history:
		_min_motion_tick = entry.tick + 1


## Помечает маску кнопок (аккорд, например HP + LP) как «потраченную» во всем окне нажатия.
func consume_buttons_in_window(max_age: int, button_mask: int, reset_motion_history: bool = false) -> void:
	var limit: int = mini(max_age + 1, _count)
	for age: int in range(limit):
		var entry: Entry = get_entry(age)
		if entry != null:
			entry.consumed_buttons |= button_mask
	if reset_motion_history:
		var newest: Entry = get_entry(0)
		if newest != null:
			_min_motion_tick = newest.tick + 1


## Форматирует последние нажатия для Training-Mode строки в DebugOverlay.
func format_history() -> String:
	if _display_history.is_empty():
		return "-"
	return " ".join(PackedStringArray(_display_history))


## Сохраняет весь кольцевой буфер в плоский PackedInt32Array (аналог Int32Array в JS) —
## 1 аллокация вместо 90 словарей, идеально для ежекадровых снапшотов Rollback!
func save_state() -> Dictionary:
	var packed: PackedInt32Array = PackedInt32Array()
	packed.resize(capacity * 7)
	for i: int in range(capacity):
		var e: Entry = _entries[i]
		var base: int = i * 7
		packed[base] = 1 if e.valid else 0
		packed[base + 1] = e.tick
		packed[base + 2] = e.rel_dir_x
		packed[base + 3] = e.dir_y
		packed[base + 4] = e.held
		packed[base + 5] = e.just_pressed
		packed[base + 6] = e.consumed_buttons
	var hist_copy: Array[String] = _display_history.duplicate()
	return {
		"entries": packed,
		"write_index": _write_index,
		"count": _count,
		"min_motion_tick": _min_motion_tick,
		"last_rel_x": _last_rel_x,
		"last_dir_y": _last_dir_y,
		"display_history": hist_copy,
	}


func load_state(state: Dictionary) -> void:
	var packed: PackedInt32Array = state["entries"] as PackedInt32Array
	var n: int = mini(capacity, packed.size() / 7)
	for i: int in range(n):
		var e: Entry = _entries[i]
		var base: int = i * 7
		e.valid = (packed[base] != 0)
		e.tick = packed[base + 1]
		e.rel_dir_x = packed[base + 2]
		e.dir_y = packed[base + 3]
		e.held = packed[base + 4]
		e.just_pressed = packed[base + 5]
		e.consumed_buttons = packed[base + 6]
	_write_index = int(state["write_index"])
	_count = int(state["count"])
	_min_motion_tick = int(state["min_motion_tick"])
	_last_rel_x = int(state["last_rel_x"])
	_last_dir_y = int(state["last_dir_y"])
	_display_history.clear()
	var saved_hist: Array = state["display_history"] as Array
	for item: Variant in saved_hist:
		_display_history.append(String(item))


func compute_hash() -> int:
	var h: int = 1469598103934665603
	h = ((h * 1099511628211) ^ _write_index) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ _count) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ _min_motion_tick) & 0x7FFFFFFFFFFFFFFF
	var check_count: int = mini(_count, 16)
	for age: int in range(check_count):
		var e: Entry = get_entry(age)
		if e != null:
			var packed_entry: int = (e.tick << 16) ^ (e.held << 8) ^ (e.just_pressed << 2) ^ e.consumed_buttons
			h = ((h * 1099511628211) ^ packed_entry) & 0x7FFFFFFFFFFFFFFF
	return h


func _record_display_event(entry: Entry) -> void:
	const ATTACK_MASK: int = (
		InputFrame.ButtonFlag.HP
		| InputFrame.ButtonFlag.LP
		| InputFrame.ButtonFlag.HK
		| InputFrame.ButtonFlag.LK
		| InputFrame.ButtonFlag.BLK
	)
	var pressed_buttons: int = entry.just_pressed & ATTACK_MASK
	var dir_changed: bool = (entry.rel_dir_x != _last_rel_x or entry.dir_y != _last_dir_y)
	_last_rel_x = entry.rel_dir_x
	_last_dir_y = entry.dir_y

	# Пропускаем пустое удержание, чтобы в логе были только реальные изменения/нажатия.
	if not dir_changed and pressed_buttons == 0:
		return
	if dir_changed and entry.rel_dir_x == 0 and entry.dir_y == 0 and pressed_buttons == 0:
		return

	var token_parts: PackedStringArray = PackedStringArray()
	var dir_label: String = _dir_to_label(entry.rel_dir_x, entry.dir_y)
	if dir_label != "" and (dir_changed or pressed_buttons != 0):
		token_parts.append(dir_label)

	if (pressed_buttons & InputFrame.ButtonFlag.HP) != 0:
		token_parts.append("HP")
	if (pressed_buttons & InputFrame.ButtonFlag.LP) != 0:
		token_parts.append("LP")
	if (pressed_buttons & InputFrame.ButtonFlag.HK) != 0:
		token_parts.append("HK")
	if (pressed_buttons & InputFrame.ButtonFlag.LK) != 0:
		token_parts.append("LK")
	if (pressed_buttons & InputFrame.ButtonFlag.BLK) != 0:
		token_parts.append("BLK")

	if token_parts.is_empty():
		return

	_display_history.append("+".join(token_parts))
	if _display_history.size() > HISTORY_DISPLAY_LIMIT:
		_display_history.remove_at(0)


func _dir_to_label(rel_x: int, dir_y: int) -> String:
	var vertical: String = ""
	if dir_y < 0:
		vertical = "U"
	elif dir_y > 0:
		vertical = "D"

	var horizontal: String = ""
	if rel_x > 0:
		horizontal = "F"
	elif rel_x < 0:
		horizontal = "B"

	return vertical + horizontal
