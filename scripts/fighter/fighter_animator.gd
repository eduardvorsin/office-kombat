class_name FighterAnimator
extends RefCounted
## Детерминированный контроллер кадров спрайтшита 4x4 (16 кадров) или 4x5 (20 кадров) для одного бойца.
##
## Правило детерминизма: ЛОГИКА управляет анимацией, а не AnimationPlayer!
## Кадр вычисляется строго как чистая функция от (state_id, state_frame, move_id, is_lying, is_crouching),
## поэтому при сетевом откате (Rollback) поза бойца мгновенно совпадает с симуляцией.

## Индексы кадров в спрайтшите 4x5 (1280x1280, ячейка 320x256):
enum FrameIdx {
	IDLE_1 = 0,
	IDLE_2 = 1,
	WALK_1 = 2,
	WALK_2 = 3,
	CROUCH = 4,
	JUMP = 5,
	GUARD = 6,
	DIZZY = 7,
	PUNCH = 8,
	KICK = 9,
	UPPERCUT = 10,
	SWEEP = 11,
	JUMP_KICK = 12,
	SPECIAL = 13,
	HITSTUN = 14,
	KNOCKDOWN = 15,
	WON_POSE = 16,
	WALK_3 = 17,
	CROUCH_ATTACK = 18,
	SUPER_CHARGE = 19,
}

## Масштаб 0.5x отображает 180px спрайт (высокая четкость KOF 2002) как 90 логических px.
const BASE_SPRITE_SCALE: Vector2 = Vector2(0.5, 0.5)
## В ячейке 320x256 подошвы ног лежат на y=252 (отступ 4px снизу).
## При centered=true центр ячейки y=128 -> сдвиг -124 ставит ноги ровно в (0, 0).
const BASE_SPRITE_OFFSET: Vector2 = Vector2(0.0, -124.0)


func apply_pose(
	sprite: Sprite2D,
	state_id: StringName,
	state_frame: int,
	active_move: MoveData,
	is_crouching: bool,
	is_lying_down: bool,
	is_fatality_splat: bool,
	fighter_id: StringName = &"",
	fatality_pose_stage: int = 0
) -> void:
	if sprite == null or sprite.texture == null:
		return

	var total_sheet_frames: int = sprite.hframes * sprite.vframes
	var has_row5: bool = total_sheet_frames >= 20
	var target_frame: int = FrameIdx.IDLE_1
	var scale_mult: Vector2 = Vector2.ONE
	var offset_shift: Vector2 = Vector2.ZERO
	var tilt: float = 0.0

	match state_id:
		CombatConstants.STATE_IDLE:
			if fatality_pose_stage == 1:
				target_frame = FrameIdx.SUPER_CHARGE if has_row5 else FrameIdx.SPECIAL
				tilt = -0.05
				offset_shift = Vector2(-4.0, 0.0)
			elif fatality_pose_stage == 2:
				target_frame = FrameIdx.UPPERCUT
				offset_shift = Vector2(10.0, 0.0)
			else:
				var step_idx: int = (state_frame / 18) % 2
				target_frame = FrameIdx.IDLE_1 if step_idx == 0 else FrameIdx.IDLE_2
				# Легкое аркадное «дыхание» (1.5% присед), чтобы стойка была живой как в KOF.
				if step_idx == 1:
					scale_mult = Vector2(1.015, 0.985)

		CombatConstants.STATE_WALK:
			if has_row5:
				var walk_step: int = (state_frame / 8) % 4
				if walk_step == 0:
					target_frame = FrameIdx.WALK_1
				elif walk_step == 2:
					target_frame = FrameIdx.WALK_2
				else:
					target_frame = FrameIdx.WALK_3
			else:
				var walk_idx: int = (state_frame / 10) % 2
				target_frame = FrameIdx.WALK_1 if walk_idx == 0 else FrameIdx.WALK_2

		CombatConstants.STATE_CROUCH:
			target_frame = FrameIdx.CROUCH

		CombatConstants.STATE_JUMP:
			target_frame = FrameIdx.JUMP
			offset_shift = Vector2(0.0, -8.0)

		CombatConstants.STATE_BLOCK:
			target_frame = FrameIdx.GUARD
			if is_crouching:
				scale_mult = Vector2(1.06, 0.72)

		CombatConstants.STATE_DIZZY:
			target_frame = FrameIdx.DIZZY

		CombatConstants.STATE_HITSTUN:
			if is_lying_down:
				target_frame = FrameIdx.KNOCKDOWN
			else:
				target_frame = FrameIdx.HITSTUN
				offset_shift = Vector2(-4.0, 0.0)

		CombatConstants.STATE_DEAD:
			target_frame = FrameIdx.KNOCKDOWN
			if is_fatality_splat:
				scale_mult = Vector2(1.18, 0.65)

		CombatConstants.STATE_WIN:
			if has_row5:
				if state_frame < 8:
					target_frame = FrameIdx.IDLE_2
					scale_mult = Vector2(1.02, 0.97)
				elif state_frame < 20:
					var pop: float = sin(float(state_frame - 8) / 12.0 * PI)
					target_frame = FrameIdx.WON_POSE
					scale_mult = Vector2(1.0 + 0.025 * pop, 1.0 + 0.025 * pop)
				else:
					var win_pulse: float = 0.5 + 0.5 * sin(float(state_frame - 20) * 0.14)
					target_frame = FrameIdx.WON_POSE
					scale_mult = Vector2(1.0 + 0.01 * win_pulse, 1.0 - 0.01 * win_pulse)
			elif state_frame < 10:
				target_frame = FrameIdx.IDLE_2
				scale_mult = Vector2(1.02, 0.97)
			elif state_frame < 24:
				var hop: float = sin(float(state_frame - 10) / 14.0 * PI)
				target_frame = FrameIdx.UPPERCUT
				offset_shift = Vector2(0.0, -5.0 * hop)
				scale_mult = Vector2(1.03, 1.03)
			else:
				var pulse: float = 0.5 + 0.5 * sin(float(state_frame - 24) * 0.14)
				if fighter_id == &"phantom" or fighter_id == &"nova":
					target_frame = FrameIdx.SPECIAL if fighter_id == &"phantom" else FrameIdx.IDLE_1
					scale_mult = Vector2(1.0 + 0.015 * pulse, 1.0 - 0.01 * pulse)
				else:
					target_frame = FrameIdx.UPPERCUT
					scale_mult = Vector2(1.0 + 0.015 * pulse, 1.01 + 0.015 * pulse)

		CombatConstants.STATE_ATTACK:
			if active_move != null:
				var active_start: int = active_move.startup_frames
				var active_end: int = active_start + active_move.active_frames
				var is_crouch_strike: bool = (
					has_row5
					and is_crouching
					and (active_move.move_id == &"low_punch" or active_move.move_id == &"low_kick")
				)
				var attack_frame: int = (
					FrameIdx.CROUCH_ATTACK if is_crouch_strike else _move_to_frame(active_move)
				)
				if state_frame < active_start:
					# Короткий замах (anticipation): зарядка Овердрайва или легкий отклон перед ударом.
					if has_row5 and active_move.is_super_move:
						target_frame = FrameIdx.SUPER_CHARGE
						scale_mult = Vector2(1.02, 0.98)
					else:
						target_frame = FrameIdx.CROUCH if is_crouching or active_move.move_id == &"uppercut" else FrameIdx.IDLE_2
						tilt = -0.06
						offset_shift = Vector2(-6.0, 0.0)
				elif state_frame < active_end:
					target_frame = attack_frame
					offset_shift = Vector2(10.0, 0.0)
				else:
					target_frame = attack_frame
					offset_shift = Vector2(4.0, 0.0)
					if not has_row5 and (active_move.move_id == &"low_punch" or active_move.move_id == &"low_kick"):
						scale_mult = Vector2(1.0, 0.95)
			else:
				target_frame = FrameIdx.PUNCH

	sprite.frame = target_frame
	sprite.scale = BASE_SPRITE_SCALE * scale_mult
	sprite.offset = BASE_SPRITE_OFFSET + offset_shift
	sprite.rotation = tilt


func _move_to_frame(move: MoveData) -> int:
	match move.move_id:
		&"high_punch", &"low_punch":
			return FrameIdx.PUNCH
		&"high_kick", &"low_kick":
			return FrameIdx.KICK
		&"uppercut":
			return FrameIdx.UPPERCUT
		&"sweep":
			return FrameIdx.SWEEP
		&"jump_kick":
			return FrameIdx.JUMP_KICK
		_:
			return FrameIdx.SPECIAL
