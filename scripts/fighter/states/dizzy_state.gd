class_name DizzyState
extends FighterState
## Состояние оглушения в фазе «FINISH HIM!».
##
## Проигравший стоит и пошатывается, его ввод полностью игнорируется, Hurtbox открыт.
## Выход из состояния — только принудительный (из MatchController):
## - обычный удар / спецприем -> DeadState
## - успешное фаталити -> DeadState (с эффектом добивания)
## - истечение таймера -> DeadState


func get_state_id() -> StringName:
	return CombatConstants.STATE_DIZZY


func enter(_payload: Variant = null) -> void:
	fighter.velocity.x = 0.0
	fighter.invincible_frames = 0
	fighter.set_crouching_pose(false)
	fighter.set_knockdown_visual(false)
	fighter.hurtbox.set_vulnerable(true)
	fighter.set_dizzy_visual(true, 0.0)


func exit() -> void:
	fighter.set_dizzy_visual(false, 0.0)


func physics_step(_input: InputFrame, state_frame: int) -> StringName:
	fighter.velocity.x = move_toward(
		fighter.velocity.x,
		0.0,
		CombatConstants.GROUND_FRICTION * CombatConstants.FIXED_DT
	)

	# Классическое пошатывание MK на месте (детерминировано по целому state_frame).
	var sway_angle: float = sin(float(state_frame) * 0.2) * 0.14 if fighter.is_grounded() else 0.0
	fighter.set_dizzy_visual(true, sway_angle)
	return &""
