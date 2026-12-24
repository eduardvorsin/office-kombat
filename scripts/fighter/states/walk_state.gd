class_name WalkState
extends FighterState
## Ходьба вперед или назад. Вперед боец идет быстрее, чем назад (классика файтингов).


func get_state_id() -> StringName:
	return CombatConstants.STATE_WALK


func enter(_payload: Variant = null) -> void:
	fighter.set_crouching_pose(false)


func physics_step(input: InputFrame, _state_frame: int) -> StringName:
	var stance: MoveData.RequiredStance = (
		MoveData.RequiredStance.CROUCHING
		if input.is_down()
		else MoveData.RequiredStance.STANDING
	)
	var move: MoveData = fighter.find_move_for_input(input, stance)
	if move != null:
		state_machine.transition_to(CombatConstants.STATE_ATTACK, move)
		return &""

	if input.is_held(InputFrame.ButtonFlag.BLK):
		return CombatConstants.STATE_BLOCK

	if input.is_up() and fighter.is_grounded():
		return CombatConstants.STATE_JUMP

	if input.is_down():
		return CombatConstants.STATE_CROUCH

	var dir: int = input.get_horizontal()
	if dir == 0:
		return CombatConstants.STATE_IDLE

	var is_moving_forward: bool = input.get_relative_horizontal(fighter.facing_dir) > 0
	var speed: float = fighter.walk_forward_speed if is_moving_forward else fighter.walk_backward_speed
	fighter.velocity.x = float(dir) * speed
	return &""


func allows_auto_facing() -> bool:
	return true
