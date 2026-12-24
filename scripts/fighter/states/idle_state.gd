class_name IdleState
extends FighterState
## Нейтральная стойка: боец стоит на месте и готов перейти в любое действие.


func get_state_id() -> StringName:
	return CombatConstants.STATE_IDLE


func enter(_payload: Variant = null) -> void:
	fighter.set_crouching_pose(false)
	fighter.velocity.x = 0.0


func physics_step(input: InputFrame, _state_frame: int) -> StringName:
	# Приоритет проверок (docs/02_architecture/state_machine.md):
	# 1. Атака -> 2. Блок -> 3. Прыжок -> 4. Присед -> 5. Ходьба.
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

	if input.get_horizontal() != 0:
		return CombatConstants.STATE_WALK

	fighter.velocity.x = 0.0
	return &""


func allows_auto_facing() -> bool:
	return true
