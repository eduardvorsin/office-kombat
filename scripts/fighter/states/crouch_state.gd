class_name CrouchState
extends FighterState
## Присед: высота Pushbox и Hurtbox уменьшается (HIGH-удары пролетают над головой!).
## Из приседа доступен Апперкот (DOWN + HP) и сидячий блок (DOWN + BLK).


func get_state_id() -> StringName:
	return CombatConstants.STATE_CROUCH


func enter(_payload: Variant = null) -> void:
	fighter.set_crouching_pose(true)
	fighter.velocity.x = 0.0


func exit() -> void:
	# Страховка инварианта: как бы мы ни вышли из приседа (даже через Hitstun),
	# высота тела гарантированно вернется в норму.
	fighter.set_crouching_pose(false)


func physics_step(input: InputFrame, _state_frame: int) -> StringName:
	var move: MoveData = fighter.find_move_for_input(input, MoveData.RequiredStance.CROUCHING)
	if move != null:
		state_machine.transition_to(CombatConstants.STATE_ATTACK, move)
		return &""

	if input.is_held(InputFrame.ButtonFlag.BLK):
		return CombatConstants.STATE_BLOCK

	if not input.is_down():
		if input.is_up() and fighter.is_grounded():
			return CombatConstants.STATE_JUMP
		return CombatConstants.STATE_IDLE

	fighter.velocity.x = 0.0
	return &""


func allows_auto_facing() -> bool:
	return true


func is_crouching() -> bool:
	return true
