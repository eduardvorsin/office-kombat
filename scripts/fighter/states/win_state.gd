class_name WinState
extends FighterState
## Победная стойка (WON POSE) в конце раунда и матча.
##
## Ввод полностью игнорируется, Hitbox и Hurtbox выключены,
## выход — только через Fighter.reset_for_round() в начале следующего раунда.


func get_state_id() -> StringName:
	return CombatConstants.STATE_WIN


func enter(_payload: Variant = null) -> void:
	fighter.invincible_frames = 0
	fighter.velocity.x = 0.0
	fighter.hitbox.deactivate(false)
	fighter.hurtbox.set_vulnerable(false)
	fighter.set_crouching_pose(false)
	fighter.set_win_visual(true)


func exit() -> void:
	fighter.set_win_visual(false)
	fighter.hurtbox.set_vulnerable(true)


func physics_step(_input: InputFrame, _state_frame: int) -> StringName:
	fighter.velocity.x = move_toward(
		fighter.velocity.x,
		0.0,
		CombatConstants.GROUND_FRICTION * CombatConstants.FIXED_DT
	)
	return &""
