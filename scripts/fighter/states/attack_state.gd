class_name AttackState
extends FighterState
## Исполнение любого приема из MoveData строго по кадрам (Startup -> Active -> Recovery).
##
## Поддерживает обычные удары, воздушные удары, рывки (apply_dash_during_active)
## и приемы со спавном снарядов (spawns_projectile).

var current_move: MoveData = null

var _is_air_attack: bool = false


func get_state_id() -> StringName:
	return CombatConstants.STATE_ATTACK


func enter(payload: Variant = null) -> void:
	current_move = payload as MoveData
	if current_move == null:
		push_error("AttackState: вход без MoveData!")
		return

	_is_air_attack = (current_move.required_stance == MoveData.RequiredStance.AIRBORNE)
	if not _is_air_attack:
		fighter.velocity.x = 0.0

	# Подсечка визуально выполняется в низкой стойке, апперкот — в полный рост.
	fighter.set_crouching_pose(current_move.move_id == &"sweep")

	fighter.hitbox.reset_for_move(current_move, fighter.facing_dir)
	fighter.hitbox.show_phase_visual(current_move.startup_color)

	if current_move.meter_cost > 0:
		fighter.spend_super_meter(current_move.meter_cost)
	if current_move.startup_invincible_frames > 0:
		fighter.grant_invincibility(current_move.startup_invincible_frames)
	if current_move.is_super_move:
		fighter.set_super_aura_visual(true, current_move.super_aura_color)
		var origin: Vector2 = fighter.global_position + Vector2(float(fighter.facing_dir) * 8.0, -fighter.standing_height * 0.56)
		CombatEvents.super_activated.emit(fighter.player_id, current_move, origin)
		CombatEvents.hitstop_requested.emit(CombatConstants.SUPER_FLASH_HITSTOP_FRAMES)

	CombatEvents.attack_started.emit(fighter.player_id, current_move)


func exit() -> void:
	# Критическая страховка инварианта: если атаку прервал встречный удар (Attack -> Hitstun),
	# Hitbox гарантированно выключится и никогда не «зависнет» активным!
	fighter.hitbox.deactivate(false)
	fighter.set_crouching_pose(false)
	fighter.set_super_aura_visual(false)
	current_move = null
	_is_air_attack = false


func physics_step(input: InputFrame, state_frame: int) -> StringName:
	if current_move == null:
		return CombatConstants.STATE_IDLE

	var active_start: int = current_move.startup_frames
	var active_end: int = active_start + current_move.active_frames
	var total_frames: int = active_end + current_move.recovery_frames
	var is_in_active_window: bool = (state_frame >= active_start and state_frame < active_end)

	if _is_air_attack:
		# Воздушная атака мгновенно отменяется при касании пола (как в классических файтингах).
		if fighter.is_grounded() and fighter.velocity.y >= 0.0:
			fighter.air_attack_used = false
			fighter.velocity.x = 0.0
			CombatEvents.fighter_landed.emit(fighter.player_id, fighter.global_position)
			return CombatConstants.STATE_CROUCH if input.is_down() else CombatConstants.STATE_IDLE
	else:
		# 3-кадровый Kara-Cancel (если F и G нажаты с разбросом в 1-2 кадра) + Cancel обычного удара в Супер!
		if not current_move.is_super_move and fighter.super_meter > 0:
			var can_kara: bool = state_frame < mini(3, active_start)
			var can_hit_cancel: bool = (
				current_move.priority < 100
				and fighter.hitbox.has_hit()
				and not current_move.knockdown
				and state_frame <= active_end + 6
			)
			if can_kara or can_hit_cancel:
				var cancel_stance: MoveData.RequiredStance = (
					MoveData.RequiredStance.CROUCHING
					if input.is_down()
					else MoveData.RequiredStance.STANDING
				)
				var super_move: MoveData = fighter.find_super_cancel_for_input(cancel_stance)
				if super_move != null:
					state_machine.transition_to(CombatConstants.STATE_ATTACK, super_move, true)
					return &""

		if is_in_active_window and current_move.apply_dash_during_active and not fighter.hitbox.has_hit():
			# Во время активной фазы рывка (Deadline Dash / Overdrive Rush) летим вперед до контакта.
			fighter.velocity.x = float(fighter.facing_dir) * current_move.active_velocity_x
		else:
			# Плавное гашение скорости для торможения после рывка и для Corner Pushback.
			fighter.velocity.x = move_toward(
				fighter.velocity.x,
				0.0,
				CombatConstants.GROUND_FRICTION * CombatConstants.FIXED_DT
			)

	if state_frame == active_start:
		if not current_move.is_super_move:
			fighter.add_super_meter(CombatConstants.SUPER_GAIN_ON_WHIFF)
		if current_move.spawns_projectile:
			# Урон у броска снаряда наносит сам Projectile, а не ближний Hitbox.
			fighter.spawn_projectile(current_move)
		else:
			fighter.hitbox.activate()
		fighter.hitbox.show_phase_visual(current_move.active_color)
	elif state_frame == active_end:
		fighter.hitbox.deactivate(true)
		fighter.hitbox.show_phase_visual(current_move.recovery_color)

	if state_frame >= total_frames:
		if _is_air_attack:
			state_machine.transition_to(CombatConstants.STATE_JUMP, &"resume_air")
			return &""
		return CombatConstants.STATE_CROUCH if input.is_down() else CombatConstants.STATE_IDLE

	return &""


func is_crouching() -> bool:
	return current_move != null and current_move.move_id == &"sweep"


func save_state() -> Dictionary:
	return {
		"current_move": current_move,
		"is_air_attack": _is_air_attack,
	}


func load_state(state: Dictionary) -> void:
	current_move = state["current_move"] as MoveData
	_is_air_attack = bool(state["is_air_attack"])


func reset_internal_state() -> void:
	current_move = null
	_is_air_attack = false
