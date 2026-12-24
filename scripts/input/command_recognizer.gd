class_name CommandRecognizer
extends RefCounted
## Распознаватель команд (паттерн Command) поверх кольцевого буфера InputBuffer.
##
## Возможности:
## - Приоритеты: Special (100+) > Directional Normal (50) > Air Normal (20) > Normal (10).
## - Input Buffering: кнопка атаки, нажатая за 1–4 кадра до выхода из Recovery/Hitstun/Hitstop,
##   не теряется, а срабатывает в первый же свободный тик.
## - Обратный поиск (Reverse Matching) с мягким вводом (допускает ↘ в конце ↓ → + LP).
## - Поддержка двойных нажатий (например, ← ← ↓ + HP для фаталити):
##   требует короткого отпускания клавиши между двумя одинаковыми направлениями.
## - Отдельный метод poll_fatality() с проверкой дистанции и флага ignore_block_held.

## Окно буферизации финальной кнопки атаки (5 тиков ≈ 83 мс — 0..4 кадра назад).
const BUTTON_BUFFER_WINDOW: int = 5
## Допуск рассинхрона нажатия двух клавиш в аккорде (например, F+G) — 3 тика ≈ 50 мс.
const CHORD_SLOP_FRAMES: int = 3


class RecognizedCommand:
	var move: MoveData
	var button_age: int
	var button_flag: int
	var is_motion_move: bool
	var is_chord_move: bool

	func _init(
		p_move: MoveData,
		p_age: int,
		p_flag: int,
		p_is_motion: bool,
		p_is_chord: bool = false
	) -> void:
		move = p_move
		button_age = p_age
		button_flag = p_flag
		is_motion_move = p_is_motion
		is_chord_move = p_is_chord


## Ищет самый приоритетный обычный или спецприем и сразу «тратит» кнопку в буфере.
func poll_move(
	buffer: InputBuffer,
	moves: Array[MoveData],
	stance: MoveData.RequiredStance,
	can_use_predicate: Callable
) -> MoveData:
	var best: RecognizedCommand = null

	for move: MoveData in moves:
		if move == null:
			continue
		if best != null and move.priority < best.move.priority:
			continue
		if not move.matches_stance(stance):
			continue
		if can_use_predicate.is_valid() and not bool(can_use_predicate.call(move)):
			continue

		var candidate: RecognizedCommand
		if move.has_motion_sequence():
			candidate = _match_sequence_move(buffer, move)
		elif move.has_chord_input():
			candidate = _match_chord_move(buffer, move)
		else:
			candidate = _match_simple_move(buffer, move)

		if candidate == null:
			continue

		if best == null or candidate.move.priority > best.move.priority:
			best = candidate

	if best == null:
		return null

	if best.is_chord_move:
		buffer.consume_buttons_in_window(best.button_age + CHORD_SLOP_FRAMES, best.button_flag, true)
	else:
		buffer.consume_button(best.button_age, best.button_flag, best.is_motion_move)
	return best.move


## Ищет валидное фаталити (вызывается ТОЛЬКО во время фазы FINISH_HIM для победителя).
func poll_fatality(
	buffer: InputBuffer,
	fatalities: Array[FatalityData],
	distance_to_opponent: float
) -> FatalityData:
	for fatality: FatalityData in fatalities:
		if fatality == null or fatality.input_sequence.is_empty():
			continue
		if not fatality.is_in_range(distance_to_opponent):
			continue

		var matched: Vector2i = _match_sequence(
			buffer,
			fatality.input_sequence,
			fatality.buffer_window_frames,
			fatality.ignore_block_held,
			fatality.fatality_id
		)
		if matched.x >= 0:
			buffer.consume_button(matched.x, matched.y, true)
			return fatality

	return null


func _match_simple_move(buffer: InputBuffer, move: MoveData) -> RecognizedCommand:
	var button_flag: int = int(move.trigger_button)
	var btn_age: int = _find_unconsumed_button_age(buffer, button_flag, BUTTON_BUFFER_WINDOW)
	if btn_age < 0:
		return null

	var btn_entry: InputBuffer.Entry = buffer.get_entry(btn_age)
	if move.required_relative_dir != 0 and btn_entry.rel_dir_x != move.required_relative_dir:
		return null

	return RecognizedCommand.new(move, btn_age, button_flag, false)


func _match_chord_move(buffer: InputBuffer, move: MoveData) -> RecognizedCommand:
	var mask: int = move.chord_buttons_mask
	if mask == 0:
		return null

	var count: int = buffer.get_count()
	var limit: int = mini(BUTTON_BUFFER_WINDOW, count)
	var min_tick: int = buffer.get_min_motion_tick()

	for age: int in range(limit):
		var entry: InputBuffer.Entry = buffer.get_entry(age)
		if entry == null or entry.tick < min_tick:
			break
		if (entry.held & mask) != mask:
			continue
		if ((entry.just_pressed & ~entry.consumed_buttons) & mask) == 0:
			continue
		if move.required_relative_dir != 0 and entry.rel_dir_x != move.required_relative_dir:
			continue

		var recent_pressed: int = 0
		var scan_end: int = mini(age + CHORD_SLOP_FRAMES, count - 1)
		for scan_age: int in range(age, scan_end + 1):
			var scan_entry: InputBuffer.Entry = buffer.get_entry(scan_age)
			if scan_entry == null or scan_entry.tick < min_tick:
				break
			recent_pressed |= scan_entry.just_pressed

		if (recent_pressed & mask) == mask:
			return RecognizedCommand.new(move, age, mask, false, true)

	return null


func _match_sequence_move(buffer: InputBuffer, move: MoveData) -> RecognizedCommand:
	var matched: Vector2i = _match_sequence(
		buffer,
		move.input_sequence,
		move.buffer_window_frames,
		true,
		move.move_id
	)
	if matched.x < 0:
		return null
	return RecognizedCommand.new(move, matched.x, matched.y, true)


## Общий обратный парсер последовательности [направления..., кнопка].
## Возвращает Vector2i(button_age, button_flag), либо Vector2i(-1, 0) если не совпало.
func _match_sequence(
	buffer: InputBuffer,
	seq: Array[MoveData.InputToken],
	window_frames: int,
	ignore_block_held: bool,
	debug_id: StringName
) -> Vector2i:
	var seq_len: int = seq.size()
	if seq_len == 0:
		return Vector2i(-1, 0)

	var last_token: MoveData.InputToken = seq[seq_len - 1]
	var button_flag: int = MoveData.token_to_button_flag(last_token)
	if button_flag == 0:
		push_warning("CommandRecognizer: последний токен '%s' должен быть кнопкой!" % debug_id)
		return Vector2i(-1, 0)

	var btn_age: int = _find_unconsumed_button_age(buffer, button_flag, BUTTON_BUFFER_WINDOW)
	if btn_age < 0:
		return Vector2i(-1, 0)

	if not ignore_block_held:
		var btn_entry: InputBuffer.Entry = buffer.get_entry(btn_age)
		if btn_entry != null and (btn_entry.held & InputFrame.ButtonFlag.BLK) != 0:
			return Vector2i(-1, 0)

	var max_age: int = mini(btn_age + window_frames, buffer.get_count() - 1)
	var min_tick: int = buffer.get_min_motion_tick()
	var search_age: int = btn_age

	for i: int in range(seq_len - 2, -1, -1):
		var token: MoveData.InputToken = seq[i]

		# Два одинаковых направления подряд (например, BACK, BACK) требуют короткого отпускания.
		if i < seq_len - 2 and token == seq[i + 1]:
			var found_release: bool = false
			while search_age <= max_age:
				var rel_entry: InputBuffer.Entry = buffer.get_entry(search_age)
				if rel_entry == null or rel_entry.tick < min_tick:
					return Vector2i(-1, 0)
				if not _matches_direction(rel_entry, token):
					found_release = true
					search_age += 1
					break
				search_age += 1
			if not found_release:
				return Vector2i(-1, 0)

		var found_token: bool = false
		while search_age <= max_age:
			var entry: InputBuffer.Entry = buffer.get_entry(search_age)
			if entry == null or entry.tick < min_tick:
				return Vector2i(-1, 0)
			if _matches_direction(entry, token):
				found_token = true
				search_age += 1
				break
			search_age += 1

		if not found_token:
			return Vector2i(-1, 0)

	return Vector2i(btn_age, button_flag)


func _find_unconsumed_button_age(buffer: InputBuffer, button_flag: int, window: int) -> int:
	var limit: int = mini(window, buffer.get_count())
	for age: int in range(limit):
		var entry: InputBuffer.Entry = buffer.get_entry(age)
		if entry == null:
			break
		var fresh_pressed: int = entry.just_pressed & ~entry.consumed_buttons
		if (fresh_pressed & button_flag) != 0:
			return age
	return -1


func _matches_direction(entry: InputBuffer.Entry, token: MoveData.InputToken) -> bool:
	match token:
		MoveData.InputToken.NEUTRAL:
			return entry.rel_dir_x == 0 and entry.dir_y == 0
		MoveData.InputToken.FORWARD:
			return entry.rel_dir_x == 1 and entry.dir_y >= 0
		MoveData.InputToken.BACK:
			return entry.rel_dir_x == -1 and entry.dir_y >= 0
		MoveData.InputToken.UP:
			return entry.dir_y == -1 and entry.rel_dir_x == 0
		MoveData.InputToken.DOWN:
			return entry.dir_y == 1 and entry.rel_dir_x == 0
		MoveData.InputToken.DOWN_FORWARD:
			return entry.rel_dir_x == 1 and entry.dir_y == 1
		MoveData.InputToken.DOWN_BACK:
			return entry.rel_dir_x == -1 and entry.dir_y == 1
		MoveData.InputToken.UP_FORWARD:
			return entry.rel_dir_x == 1 and entry.dir_y == -1
		MoveData.InputToken.UP_BACK:
			return entry.rel_dir_x == -1 and entry.dir_y == -1
		_:
			return false
