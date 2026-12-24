class_name BlockState
extends FighterState
## Классический блок Mortal Kombat (выделенная кнопка BLK): стоячий или сидячий.
##
## Правила блокирования:
## - Стоячий блок:  блокирует HIGH, MID, OVERHEAD | пробивается LOW (подсечка).
## - Сидячий блок:  блокирует HIGH, MID, LOW      | пробивается OVERHEAD (удар в прыжке).

var blockstun_remaining: int = 0

var _is_crouching: bool = false


func get_state_id() -> StringName:
	return CombatConstants.STATE_BLOCK


func enter(payload: Variant = null) -> void:
	_is_crouching = (payload is InputFrame and (payload as InputFrame).is_down())
	blockstun_remaining = 0
	fighter.velocity.x = 0.0
	fighter.set_crouching_pose(_is_crouching)
	fighter.set_block_visual(true)


func exit() -> void:
	blockstun_remaining = 0
	_is_crouching = false
	fighter.set_block_visual(false)
	fighter.set_crouching_pose(false)


## Вызывается из Fighter.receive_hit(), когда входящий удар успешно заблокирован.
func apply_blockstun(frames: int, pushback_velocity_x: float) -> void:
	blockstun_remaining = maxi(blockstun_remaining, frames)
	fighter.velocity.x = pushback_velocity_x


func physics_step(input: InputFrame, _state_frame: int) -> StringName:
	fighter.velocity.x = move_toward(
		fighter.velocity.x,
		0.0,
		CombatConstants.GROUND_FRICTION * CombatConstants.FIXED_DT
	)

	# Пока идет blockstun, боец обязан отстоять в блоке и не может отпустить защиту.
	if blockstun_remaining > 0:
		blockstun_remaining -= 1
		return &""

	var want_crouch: bool = input.is_down()
	if want_crouch != _is_crouching:
		_is_crouching = want_crouch
		fighter.set_crouching_pose(_is_crouching)

	if not input.is_held(InputFrame.ButtonFlag.BLK):
		return CombatConstants.STATE_CROUCH if _is_crouching else CombatConstants.STATE_IDLE

	return &""


func allows_auto_facing() -> bool:
	return blockstun_remaining == 0


func is_crouching() -> bool:
	return _is_crouching


func is_blocking() -> bool:
	return true


func can_block(hit_level: MoveData.HitLevel) -> bool:
	match hit_level:
		MoveData.HitLevel.HIGH, MoveData.HitLevel.MID:
			return true
		MoveData.HitLevel.LOW:
			return _is_crouching
		MoveData.HitLevel.OVERHEAD:
			return not _is_crouching
		MoveData.HitLevel.UNBLOCKABLE:
			return false
		_:
			return false


func save_state() -> Dictionary:
	return {
		"blockstun_remaining": blockstun_remaining,
		"is_crouching": _is_crouching,
	}


func load_state(state: Dictionary) -> void:
	blockstun_remaining = int(state["blockstun_remaining"])
	_is_crouching = bool(state["is_crouching"])


func reset_internal_state() -> void:
	blockstun_remaining = 0
	_is_crouching = false
