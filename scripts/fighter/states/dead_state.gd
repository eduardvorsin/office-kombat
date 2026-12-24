class_name DeadState
extends FighterState
## Состояние поражения (конец раунда / после обычного удара в Finish Him / после фаталити).
##
## Ввод полностью игнорируется, Hitbox и Hurtbox выключены.
## Выход возможен только при сбросе раунда (MatchController -> Fighter.reset_for_round).

var _is_obliterated: bool = false
var _collapsed_on_floor: bool = false


func get_state_id() -> StringName:
	return CombatConstants.STATE_DEAD


func enter(payload: Variant = null) -> void:
	_is_obliterated = false
	_collapsed_on_floor = false

	fighter.invincible_frames = 0
	fighter.hitbox.deactivate(false)
	fighter.hurtbox.set_vulnerable(false)
	fighter.set_crouching_pose(false)
	fighter.set_dizzy_visual(false, 0.0)

	if payload is StringName and (payload as StringName) == &"fatality_obliterate":
		_is_obliterated = true
		fighter.velocity = Vector2.ZERO
		fighter.set_fatality_splat_visual(true)
		return

	if payload is HitInfo:
		var info: HitInfo = payload as HitInfo
		fighter.velocity.x = float(info.attack_dir) * maxf(info.move.pushback_x, 150.0)
		fighter.velocity.y = info.move.launch_velocity_y if info.move.launch_velocity_y < 0.0 else -200.0
	else:
		# Простое падение (например, истек таймер «FINISH HIM!» или chip-KO).
		fighter.velocity.x = -float(fighter.facing_dir) * 40.0
		fighter.velocity.y = 0.0
		_collapsed_on_floor = true
		fighter.set_dead_visual(true)


func exit() -> void:
	_is_obliterated = false
	_collapsed_on_floor = false
	fighter.set_dead_visual(false)
	fighter.set_fatality_splat_visual(false)
	fighter.hurtbox.set_vulnerable(true)


func physics_step(_input: InputFrame, state_frame: int) -> StringName:
	if _is_obliterated:
		return &""

	if _collapsed_on_floor:
		fighter.velocity.x = move_toward(
			fighter.velocity.x,
			0.0,
			CombatConstants.GROUND_FRICTION * CombatConstants.FIXED_DT
		)
		return &""

	if state_frame > 0 and fighter.is_grounded() and fighter.velocity.y >= 0.0:
		_collapsed_on_floor = true
		fighter.velocity.x *= 0.4
		fighter.set_dead_visual(true)

	return &""


func save_state() -> Dictionary:
	return {
		"is_obliterated": _is_obliterated,
		"collapsed_on_floor": _collapsed_on_floor,
	}


func load_state(state: Dictionary) -> void:
	_is_obliterated = bool(state["is_obliterated"])
	_collapsed_on_floor = bool(state["collapsed_on_floor"])


func reset_internal_state() -> void:
	_is_obliterated = false
	_collapsed_on_floor = false
