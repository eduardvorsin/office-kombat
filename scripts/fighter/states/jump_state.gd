class_name JumpState
extends FighterState
## Прыжок (вертикальный, вперед или назад).
##
## Классическое правило Mortal Kombat: горизонтальная скорость фиксируется в момент отрыва
## от земли и в воздухе НЕ меняется (никакого air-control, как в платформерах).
## За один прыжок можно выполнить 1 воздушный удар (Jump Kick — уровень OVERHEAD).


func get_state_id() -> StringName:
	return CombatConstants.STATE_JUMP


func enter(payload: Variant = null) -> void:
	fighter.set_crouching_pose(false)

	# Если вошли с земли — передается InputFrame (задаем импульс прыжка).
	# Если вернулись из воздушной атаки (&"resume_air") — просто продолжаем полет без второго прыжка!
	if payload is InputFrame:
		var launch_dir: int = (payload as InputFrame).get_horizontal()
		fighter.velocity.x = float(launch_dir) * fighter.jump_velocity_x
		fighter.velocity.y = fighter.jump_velocity_y
		fighter.air_attack_used = false
		CombatEvents.fighter_jumped.emit(fighter.player_id)


func physics_step(input: InputFrame, _state_frame: int) -> StringName:
	# Проверяем velocity.y >= 0.0, чтобы не засчитать приземление в первый момент отрыва.
	if fighter.is_grounded() and fighter.velocity.y >= 0.0:
		fighter.air_attack_used = false
		fighter.velocity.x = 0.0
		CombatEvents.fighter_landed.emit(fighter.player_id, fighter.global_position)
		return CombatConstants.STATE_CROUCH if input.is_down() else CombatConstants.STATE_IDLE

	if not fighter.air_attack_used:
		var move: MoveData = fighter.find_move_for_input(input, MoveData.RequiredStance.AIRBORNE)
		if move != null:
			fighter.air_attack_used = true
			state_machine.transition_to(CombatConstants.STATE_ATTACK, move)
			return &""

	return &""


func allows_auto_facing() -> bool:
	# В воздухе боец не разворачивается — разворот случится сразу после приземления.
	return false
