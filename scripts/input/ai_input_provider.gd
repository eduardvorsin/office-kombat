class_name AIInputProvider
extends InputProvider
## Детерминированный ИИ-противник (паттерн Strategy поверх InputProvider).
##
## Ключевые архитектурные свойства:
## 1. Честный ввод: бот НЕ вызывает fighter.transition_to() в обход правил — он формирует
##    обычный InputFrame (включая многокадровые последовательности ↓ → + LP и фаталити!),
##    который проходит через те же InputBuffer и CommandRecognizer, что и клавиатура игрока.
## 2. Детерминизм: использует собственный RandomNumberGenerator с фиксированным seed,
##    никогда не обращаясь к глобальному randf().

var _self_fighter: Fighter
var _opponent: Fighter
var _match_controller: MatchController
var _difficulty: GameSession.AIDifficulty = GameSession.AIDifficulty.MEDIUM
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _prev_held: int = InputFrame.ButtonFlag.NONE
## Пошаговая очередь битовых масок held (для честного ввода спецприемов, прыжков и фаталити).
var _macro_queue: Array[int] = []
var _hold_mask: int = InputFrame.ButtonFlag.NONE
var _hold_ticks: int = 0
var _think_cooldown: int = 0

var _finish_him_decided: bool = false
var _wants_fatality: bool = false
var _fatality_queued: bool = false

## Параметры сложности (настраиваются в _configure_difficulty).
var _reaction_interval: int = 9
var _block_chance: float = 0.62
var _anti_air_chance: float = 0.55
var _special_chance: float = 0.45
var _super_chance: float = 0.52
var _aggression_chance: float = 0.68
var _fatality_chance: float = 0.70


func _init(
	self_fighter: Fighter,
	opponent: Fighter,
	controller: MatchController,
	difficulty: GameSession.AIDifficulty = GameSession.AIDifficulty.MEDIUM,
	seed_value: int = 200209
) -> void:
	_self_fighter = self_fighter
	_opponent = opponent
	_match_controller = controller
	_rng.seed = seed_value
	set_difficulty(difficulty)


func set_difficulty(difficulty: GameSession.AIDifficulty) -> void:
	_difficulty = difficulty
	match _difficulty:
		GameSession.AIDifficulty.EASY:
			_reaction_interval = 16
			_block_chance = 0.28
			_anti_air_chance = 0.18
			_special_chance = 0.28
			_super_chance = 0.18
			_aggression_chance = 0.48
			_fatality_chance = 0.25
		GameSession.AIDifficulty.MEDIUM:
			_reaction_interval = 9
			_block_chance = 0.62
			_anti_air_chance = 0.55
			_special_chance = 0.48
			_super_chance = 0.52
			_aggression_chance = 0.68
			_fatality_chance = 0.70
		GameSession.AIDifficulty.HARD:
			_reaction_interval = 4
			_block_chance = 0.88
			_anti_air_chance = 0.85
			_special_chance = 0.65
			_super_chance = 0.82
			_aggression_chance = 0.86
			_fatality_chance = 0.95


func reset_for_round(round_seed: int) -> void:
	_rng.seed = round_seed
	_prev_held = InputFrame.ButtonFlag.NONE
	_macro_queue.clear()
	_hold_mask = InputFrame.ButtonFlag.NONE
	_hold_ticks = 0
	_think_cooldown = 4
	_finish_him_decided = false
	_wants_fatality = false
	_fatality_queued = false


func save_state() -> Dictionary:
	return {
		"rng_seed": _rng.seed,
		"rng_state": _rng.state,
		"prev_held": _prev_held,
		"macro_queue": _macro_queue.duplicate(),
		"hold_mask": _hold_mask,
		"hold_ticks": _hold_ticks,
		"think_cooldown": _think_cooldown,
		"finish_him_decided": _finish_him_decided,
		"wants_fatality": _wants_fatality,
		"fatality_queued": _fatality_queued,
	}


func load_state(state: Dictionary) -> void:
	_rng.seed = int(state["rng_seed"])
	_rng.state = int(state["rng_state"])
	_prev_held = int(state["prev_held"])
	_macro_queue.clear()
	var saved_q: Array = state["macro_queue"] as Array
	for item: Variant in saved_q:
		_macro_queue.append(int(item))
	_hold_mask = int(state["hold_mask"])
	_hold_ticks = int(state["hold_ticks"])
	_think_cooldown = int(state["think_cooldown"])
	_finish_him_decided = bool(state["finish_him_decided"])
	_wants_fatality = bool(state["wants_fatality"])
	_fatality_queued = bool(state["fatality_queued"])


func poll(tick: int) -> InputFrame:
	var held: int = _compute_held_mask()
	var just_pressed: int = held & ~_prev_held
	_prev_held = held
	return InputFrame.new(held, just_pressed, tick)


func _compute_held_mask() -> int:
	if _self_fighter == null or _opponent == null:
		return InputFrame.ButtonFlag.NONE

	var self_state: StringName = _self_fighter.get_current_state_id()
	if (
		self_state == CombatConstants.STATE_HITSTUN
		or self_state == CombatConstants.STATE_DIZZY
		or self_state == CombatConstants.STATE_DEAD
	):
		_macro_queue.clear()
		_hold_ticks = 0
		return InputFrame.ButtonFlag.NONE

	# 1. Если выполняется многокадровый макрос (например, ↓ → + LP или Фаталити) — выдаем следующий кадр.
	if not _macro_queue.is_empty():
		var next_mask: int = _macro_queue[0]
		_macro_queue.remove_at(0)
		return next_mask

	# 2. Особое поведение в фазе «FINISH HIM!», когда победил бот!
	if _match_controller != null and _match_controller.is_finish_him_winner(_self_fighter.player_id):
		return _decide_finish_him()

	_finish_him_decided = false
	_fatality_queued = false

	# 3. Если бот сейчас посреди собственной атаки — ждем выхода в нейтраль.
	if self_state == CombatConstants.STATE_ATTACK:
		_hold_ticks = 0
		return InputFrame.ButtonFlag.NONE

	if self_state == CombatConstants.STATE_JUMP and not _self_fighter.air_attack_used:
		var air_dist: float = absf(_opponent.global_position.x - _self_fighter.global_position.x)
		if air_dist < 82.0 and _self_fighter.velocity.y > -120.0:
			return InputFrame.ButtonFlag.HK

	# 4. Удерживаемое действие (шаг вперед/назад, присед или блок).
	if _hold_ticks > 0:
		_hold_ticks -= 1
		return _hold_mask

	if _think_cooldown > 0:
		_think_cooldown -= 1
		return InputFrame.ButtonFlag.NONE

	_think_cooldown = _reaction_interval
	return _make_tactical_decision()


func _decide_finish_him() -> int:
	if not _finish_him_decided:
		_finish_him_decided = true
		_wants_fatality = (_rng.randf() <= _fatality_chance)

	var dist: float = absf(_opponent.global_position.x - _self_fighter.global_position.x)
	var fwd_flag: int = _forward_flag()

	if _wants_fatality and _self_fighter.fighter_data != null and not _self_fighter.fighter_data.fatalities.is_empty():
		var fat: FatalityData = _self_fighter.fighter_data.fatalities[0]
		var target_max: float = minf(fat.max_distance - 18.0, 140.0)
		if dist > target_max:
			return fwd_flag
		if dist < fat.min_distance + 8.0:
			return _back_flag()
		if not _fatality_queued and _self_fighter.is_actionable_for_fatality():
			_fatality_queued = true
			# Удерживаем Блок во время ввода фаталити, чтобы бот не прыгал и не отходил — как живой профи MK!
			_enqueue_token_sequence(fat.input_sequence, fat.ignore_block_held)
			return InputFrame.ButtonFlag.BLK if fat.ignore_block_held else InputFrame.ButtonFlag.NONE

	# Обычное добивание без фаталити: подойти и пробить апперкот.
	if dist > 62.0:
		return fwd_flag
	_enqueue_uppercut()
	return InputFrame.ButtonFlag.DOWN


func _make_tactical_decision() -> int:
	var dist: float = absf(_opponent.global_position.x - _self_fighter.global_position.x)
	var fwd: int = _forward_flag()
	var back: int = _back_flag()

	# А. Реакция на летящий в бота снаряд!
	if _match_controller != null:
		var incoming_proj: Projectile = _match_controller.find_approaching_projectile(_self_fighter, 145.0)
		if incoming_proj != null and _rng.randf() <= _block_chance:
			if incoming_proj.move != null and incoming_proj.move.hit_level == MoveData.HitLevel.HIGH:
				if dist > 125.0 and _rng.randf() < 0.55:
					# Перепрыгиваем высокий снаряд вперед с ударом ноги!
					_enqueue_jump_in(fwd)
					return _pop_or_none()
				# Или эффектно ныряем под HIGH-снаряд в присед!
				_set_hold(InputFrame.ButtonFlag.DOWN, 18)
				return _hold_mask
			_set_hold(InputFrame.ButtonFlag.BLK, 16)
			return _hold_mask

	# Б. Защита от ближнего удара соперника (умный стоячий/сидячий блок).
	var opp_state: StringName = _opponent.get_current_state_id()
	if opp_state == CombatConstants.STATE_ATTACK and dist < 105.0:
		if _rng.randf() <= _block_chance:
			var opp_move_id: StringName = _opponent.get_active_move_id()
			var block_mask: int = InputFrame.ButtonFlag.BLK
			if opp_move_id == &"sweep":
				block_mask |= InputFrame.ButtonFlag.DOWN
			elif not _opponent.is_grounded():
				# Против OVERHEAD с воздуха обязательно стоим!
				block_mask = InputFrame.ButtonFlag.BLK
			elif _rng.randf() < 0.35:
				block_mask |= InputFrame.ButtonFlag.DOWN
			_set_hold(block_mask, 14)
			return _hold_mask

	# В. Анти-эйр: соперник прыгает на бота -> встречаем фирменным Апперкотом!
	if not _opponent.is_grounded() and dist < 92.0:
		if _rng.randf() <= _anti_air_chance:
			_enqueue_uppercut()
			return _pop_or_none()

	# Г-0. OVERDRIVE SUPER: при полной шкале 100% бот ищет момент для суперудара!
	var super_mv: MoveData = _find_super()
	if (
		super_mv != null
		and _self_fighter.super_meter >= super_mv.meter_cost
		and _opponent.is_grounded()
	):
		var super_range: float = 285.0 if super_mv.spawns_projectile else 175.0
		if dist <= super_range and _rng.randf() <= _super_chance:
			_enqueue_tap(super_mv.chord_buttons_mask)
			return _pop_or_none()

	# Г. Дальняя дистанция (> 175 px): зонинг снарядом, рывок или сближение.
	if dist > 175.0:
		if _rng.randf() <= _special_chance:
			var proj_move: MoveData = _find_special(true)
			if proj_move != null and _self_fighter.active_projectile_count == 0:
				_enqueue_token_sequence(proj_move.input_sequence, false)
				return _pop_or_none()
			var dash_move: MoveData = _find_special(false)
			if dash_move != null and _rng.randf() < 0.55:
				_enqueue_token_sequence(dash_move.input_sequence, false)
				return _pop_or_none()

		if _rng.randf() < 0.22:
			_enqueue_jump_in(fwd)
			return _pop_or_none()

		_set_hold(fwd, _rng.randi_range(12, 24))
		return _hold_mask

	# Д. Средняя дистанция (74..175 px): футсис, рывок, подсечка, прыжок или дальняя нога.
	if dist > 74.0:
		var roll_mid: float = _rng.randf()
		if roll_mid < _special_chance * 0.6:
			var rush: MoveData = _find_special(false)
			if rush != null:
				_enqueue_token_sequence(rush.input_sequence, false)
				return _pop_or_none()
		elif roll_mid < 0.46 and dist < 105.0:
			# Подсечка (BACK + LK) или High Kick.
			if _rng.randf() < 0.5:
				_enqueue_tap(back | InputFrame.ButtonFlag.LK)
			else:
				_enqueue_tap(InputFrame.ButtonFlag.HK)
			return _pop_or_none()
		elif roll_mid < 0.64:
			_enqueue_jump_in(fwd)
			return _pop_or_none()
		elif roll_mid < 0.86:
			_set_hold(fwd, _rng.randi_range(8, 16))
			return _hold_mask
		else:
			_set_hold(back, _rng.randi_range(6, 12))
			return _hold_mask

	# Е. Ближний бой (< 74 px): миксап из быстрых рук, LOW-подсечки, апперкота и короткого блока.
	if _rng.randf() > _aggression_chance:
		var def_mask: int = InputFrame.ButtonFlag.BLK | (InputFrame.ButtonFlag.DOWN if _rng.randf() < 0.4 else 0)
		_set_hold(def_mask, _rng.randi_range(8, 15))
		return _hold_mask

	var close_roll: float = _rng.randf()
	if close_roll < 0.28:
		# Быстрый джеб + буферизованный удар ногой.
		_enqueue_tap(InputFrame.ButtonFlag.HP)
		if _difficulty != GameSession.AIDifficulty.EASY and _rng.randf() < 0.6:
			for _k: int in range(9):
				_macro_queue.append(InputFrame.ButtonFlag.NONE)
			_enqueue_tap(InputFrame.ButtonFlag.LK)
	elif close_roll < 0.52:
		# MID-удар по сидящим (Low Punch или Low Kick).
		_enqueue_tap(InputFrame.ButtonFlag.LP if _rng.randf() < 0.5 else InputFrame.ButtonFlag.LK)
	elif close_roll < 0.76:
		# Подсечка (LOW — пробивает стоячий блок игрока!).
		_enqueue_tap(back | InputFrame.ButtonFlag.LK)
	else:
		# Мощный Апперкот!
		_enqueue_uppercut()

	return _pop_or_none()


func _set_hold(mask: int, ticks: int) -> void:
	_hold_mask = mask
	_hold_ticks = maxi(ticks - 1, 0)


func _pop_or_none() -> int:
	if _macro_queue.is_empty():
		return InputFrame.ButtonFlag.NONE
	var first: int = _macro_queue[0]
	_macro_queue.remove_at(0)
	return first


func _enqueue_tap(mask: int) -> void:
	_macro_queue.append(mask)
	_macro_queue.append(mask)
	_macro_queue.append(InputFrame.ButtonFlag.NONE)


func _enqueue_uppercut() -> void:
	_macro_queue.append(InputFrame.ButtonFlag.DOWN)
	_macro_queue.append(InputFrame.ButtonFlag.DOWN | InputFrame.ButtonFlag.HP)
	_macro_queue.append(InputFrame.ButtonFlag.DOWN)
	_macro_queue.append(InputFrame.ButtonFlag.NONE)


func _enqueue_jump_in(fwd_flag: int) -> void:
	_macro_queue.append(InputFrame.ButtonFlag.UP | fwd_flag)
	_macro_queue.append(InputFrame.ButtonFlag.UP | fwd_flag)
	for _i: int in range(14):
		_macro_queue.append(InputFrame.ButtonFlag.NONE)
	_macro_queue.append(InputFrame.ButtonFlag.HK)
	_macro_queue.append(InputFrame.ButtonFlag.NONE)


## Переводит массив относительных токенов MoveData.InputToken в покадровый макрос кнопок.
func _enqueue_token_sequence(seq: Array[MoveData.InputToken], hold_block_during_dirs: bool) -> void:
	if seq.is_empty():
		return

	var base_mask: int = InputFrame.ButtonFlag.BLK if hold_block_during_dirs else InputFrame.ButtonFlag.NONE
	var last_dir_mask: int = InputFrame.ButtonFlag.NONE

	for i: int in range(seq.size()):
		var tok: MoveData.InputToken = seq[i]
		var is_last: bool = (i == seq.size() - 1)

		# Если два одинаковых направления подряд (например, BACK, BACK в фаталити) —
		# обязательно вставляем 2 кадра отпускания клавиши!
		if i > 0 and not is_last and tok == seq[i - 1]:
			_macro_queue.append(base_mask)
			_macro_queue.append(base_mask)

		if is_last:
			var btn_flag: int = MoveData.token_to_button_flag(tok)
			# Для фаталити нажимаем финальную кнопку чисто (или с последним направлением для спецприемов).
			var final_dir: int = InputFrame.ButtonFlag.NONE if hold_block_during_dirs else last_dir_mask
			_macro_queue.append(final_dir | btn_flag)
			_macro_queue.append(final_dir | btn_flag)
			_macro_queue.append(InputFrame.ButtonFlag.NONE)
		else:
			var dir_mask: int = _token_to_world_dir_mask(tok)
			last_dir_mask = dir_mask
			_macro_queue.append(base_mask | dir_mask)
			_macro_queue.append(base_mask | dir_mask)


func _token_to_world_dir_mask(tok: MoveData.InputToken) -> int:
	var fwd: int = _forward_flag()
	var back: int = _back_flag()
	match tok:
		MoveData.InputToken.FORWARD:
			return fwd
		MoveData.InputToken.BACK:
			return back
		MoveData.InputToken.UP:
			return InputFrame.ButtonFlag.UP
		MoveData.InputToken.DOWN:
			return InputFrame.ButtonFlag.DOWN
		MoveData.InputToken.DOWN_FORWARD:
			return InputFrame.ButtonFlag.DOWN | fwd
		MoveData.InputToken.DOWN_BACK:
			return InputFrame.ButtonFlag.DOWN | back
		MoveData.InputToken.UP_FORWARD:
			return InputFrame.ButtonFlag.UP | fwd
		MoveData.InputToken.UP_BACK:
			return InputFrame.ButtonFlag.UP | back
		_:
			return InputFrame.ButtonFlag.NONE


func _find_special(want_projectile: bool) -> MoveData:
	if _self_fighter.fighter_data == null:
		return null
	for sp: MoveData in _self_fighter.fighter_data.special_moves:
		if sp != null and sp.spawns_projectile == want_projectile:
			return sp
	return null


func _find_super() -> MoveData:
	if _self_fighter.fighter_data == null:
		return null
	for sup: MoveData in _self_fighter.fighter_data.super_moves:
		if sup != null:
			return sup
	return null


func _forward_flag() -> int:
	return InputFrame.ButtonFlag.RIGHT if _self_fighter.facing_dir >= 0 else InputFrame.ButtonFlag.LEFT


func _back_flag() -> int:
	return InputFrame.ButtonFlag.LEFT if _self_fighter.facing_dir >= 0 else InputFrame.ButtonFlag.RIGHT
