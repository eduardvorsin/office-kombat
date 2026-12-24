class_name StateMachine
extends Node
## Конечный автомат (Finite State Machine) бойца.
##
## Хранит ровно ОДНО активное состояние и номер тика внутри него (state_frame).
## Все дочерние ноды-наследники FighterState регистрируются один раз при setup(),
## поэтому во время боя не создается новых объектов (нулевые аллокации).

var current_state: FighterState = null
var state_frame: int = 0

var _owner_fighter: Fighter = null
var _states: Dictionary[StringName, FighterState] = {}
var _transitioned_this_step: bool = false


## Инициализирует машину состояний, собирая все дочерние FighterState, и входит в initial_state_id.
func setup(owner_fighter: Fighter, initial_state_id: StringName) -> void:
	if current_state != null:
		current_state.exit()
		current_state = null
	state_frame = 0
	_owner_fighter = owner_fighter
	_states.clear()

	for child: Node in get_children():
		if child is FighterState:
			var state: FighterState = child as FighterState
			var id: StringName = state.get_state_id()
			if id == &"":
				push_warning("StateMachine: у состояния '%s' не задан get_state_id()." % state.name)
				continue
			state.fighter = owner_fighter
			state.state_machine = self
			_states[id] = state

	if not _states.has(CombatConstants.STATE_WIN):
		var win_state: WinState = WinState.new()
		win_state.name = "WinState"
		add_child(win_state)
		win_state.fighter = owner_fighter
		win_state.state_machine = self
		_states[CombatConstants.STATE_WIN] = win_state

	transition_to(initial_state_id)


## Выполняет 1 детерминированный тик текущего состояния.
func step(input: InputFrame) -> void:
	if current_state == null:
		return

	_transitioned_this_step = false
	var active_state: FighterState = current_state
	var next_state_id: StringName = active_state.physics_step(input, state_frame)

	if next_state_id != &"":
		# Передаем текущий InputFrame как payload, чтобы следующее состояние (Jump / Block)
		# могло мгновенно прочитать направление в тот же тик без задержки.
		transition_to(next_state_id, input)
	elif not _transitioned_this_step:
		# Увеличиваем счетчик, только если состояние не переключило себя вручную (например, Kara/Super Cancel).
		state_frame += 1


## Выполняет немедленный переход в состояние next_state_id.
## При force_restart = true перезапускает даже текущее состояние (удобно при сбросе раунда).
func transition_to(next_state_id: StringName, payload: Variant = null, force_restart: bool = false) -> void:
	if not _states.has(next_state_id):
		push_error("StateMachine: состояние '%s' не найдено." % next_state_id)
		return

	var next_state: FighterState = _states[next_state_id]
	if current_state == next_state and not force_restart:
		return

	var prev_id: StringName = current_state.get_state_id() if current_state != null else &""
	if current_state != null:
		current_state.exit()

	current_state = next_state
	state_frame = 0
	_transitioned_this_step = true
	current_state.enter(payload)

	if _owner_fighter != null and prev_id != &"":
		CombatEvents.fighter_state_changed.emit(_owner_fighter.player_id, prev_id, next_state_id)


func get_current_state_id() -> StringName:
	return current_state.get_state_id() if current_state != null else &""


func allows_auto_facing() -> bool:
	return current_state.allows_auto_facing() if current_state != null else false


func is_crouching() -> bool:
	return current_state.is_crouching() if current_state != null else false


func is_blocking() -> bool:
	return current_state.is_blocking() if current_state != null else false


func can_block(hit_level: MoveData.HitLevel) -> bool:
	return current_state.can_block(hit_level) if current_state != null else false


func save_state() -> Dictionary:
	var id: StringName = get_current_state_id()
	var sub: Dictionary = current_state.save_state() if current_state != null else {}
	return {
		"state_id": id,
		"state_frame": state_frame,
		"state_data": sub,
	}


## Бесшовно восстанавливает состояние FSM без побочных вызовов exit() / enter() и сигналов.
func load_state(state: Dictionary) -> void:
	for st: FighterState in _states.values():
		st.reset_internal_state()

	var target_id: StringName = StringName(state["state_id"])
	if _states.has(target_id):
		current_state = _states[target_id]
		var sub: Dictionary = state["state_data"] as Dictionary
		current_state.load_state(sub)
	else:
		current_state = null
	state_frame = int(state["state_frame"])
