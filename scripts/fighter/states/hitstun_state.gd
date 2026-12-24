class_name HitstunState
extends FighterState
## Реакция на пропущенный удар: обычный хитстан (отшатывание) или нокдаун (полет + падение).

var stun_remaining: int = 0

var _is_knockdown: bool = false
var _is_lying_on_ground: bool = false
var _ground_timer: int = 0


func get_state_id() -> StringName:
	return CombatConstants.STATE_HITSTUN


func enter(payload: Variant = null) -> void:
	_is_knockdown = false
	_is_lying_on_ground = false
	_ground_timer = 0
	stun_remaining = 0
	fighter.set_crouching_pose(false)

	if payload is HitInfo:
		apply_hit(payload as HitInfo)


func exit() -> void:
	var was_knockdown: bool = _is_knockdown
	_is_knockdown = false
	_is_lying_on_ground = false
	_ground_timer = 0
	stun_remaining = 0

	fighter.set_knockdown_visual(false)
	fighter.hurtbox.set_vulnerable(true)

	# Краткая неуязвимость при подъеме с пола (Wake-up Invincibility),
	# чтобы нельзя было бесконечно бить лежачего в первый кадр вставания.
	if was_knockdown:
		fighter.grant_invincibility(CombatConstants.WAKEUP_INVINCIBLE_FRAMES)


## Применяет параметры удара (также вызывается повторно при комбо, если боец уже в Hitstun).
func apply_hit(hit_info: HitInfo) -> void:
	var move: MoveData = hit_info.move
	var bonus_stun: int = CombatConstants.COUNTER_BONUS_HITSTUN_FRAMES if hit_info.is_counter else 0
	stun_remaining = move.hitstun_frames + bonus_stun
	fighter.velocity.x = float(hit_info.attack_dir) * move.pushback_x

	# Попадание по бойцу в воздухе (anti-air) тоже всегда отправляет его в нокдаун!
	if move.knockdown or not fighter.is_grounded():
		_is_knockdown = true
		_is_lying_on_ground = false
		_ground_timer = CombatConstants.KNOCKDOWN_GROUND_FRAMES
		fighter.velocity.y = move.launch_velocity_y if move.launch_velocity_y < 0.0 else -240.0
		fighter.set_knockdown_visual(false)
		fighter.hurtbox.set_vulnerable(true)
	else:
		_is_knockdown = false
		_is_lying_on_ground = false


func physics_step(input: InputFrame, state_frame: int) -> StringName:
	if _is_knockdown:
		if _is_lying_on_ground:
			fighter.velocity.x = move_toward(
				fighter.velocity.x,
				0.0,
				CombatConstants.GROUND_FRICTION * CombatConstants.FIXED_DT
			)
			_ground_timer -= 1
			if _ground_timer <= 0:
				return CombatConstants.STATE_CROUCH if input.is_down() else CombatConstants.STATE_IDLE
			return &""

		# В полете после апперкота/подсечки: ждем приземления (state_frame > 0 защищает от 1-го кадра).
		if state_frame > 0 and fighter.is_grounded() and fighter.velocity.y >= 0.0:
			_is_lying_on_ground = true
			fighter.hurtbox.set_vulnerable(false)
			fighter.set_knockdown_visual(true)
			fighter.velocity.x *= 0.45
			CombatEvents.fighter_landed.emit(fighter.player_id, fighter.global_position)
		return &""

	# Обычный хитстан на земле.
	fighter.velocity.x = move_toward(
		fighter.velocity.x,
		0.0,
		CombatConstants.GROUND_FRICTION * CombatConstants.FIXED_DT
	)
	stun_remaining -= 1
	if stun_remaining <= 0 and fighter.is_grounded():
		return CombatConstants.STATE_CROUCH if input.is_down() else CombatConstants.STATE_IDLE

	return &""


func is_lying_down() -> bool:
	return _is_knockdown and _is_lying_on_ground


func save_state() -> Dictionary:
	return {
		"stun_remaining": stun_remaining,
		"is_knockdown": _is_knockdown,
		"is_lying_on_ground": _is_lying_on_ground,
		"ground_timer": _ground_timer,
	}


func load_state(state: Dictionary) -> void:
	stun_remaining = int(state["stun_remaining"])
	_is_knockdown = bool(state["is_knockdown"])
	_is_lying_on_ground = bool(state["is_lying_on_ground"])
	_ground_timer = int(state["ground_timer"])


func reset_internal_state() -> void:
	stun_remaining = 0
	_is_knockdown = false
	_is_lying_on_ground = false
	_ground_timer = 0
