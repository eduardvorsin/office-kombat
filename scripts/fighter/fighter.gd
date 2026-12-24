class_name Fighter
extends CharacterBody2D
## Главный контроллер бойца.
##
## Жесткие правила (см. docs/00_AI_CONTEXT.md):
## 1. У бойца НЕТ собственного _physics_process() — его тик вызывает MatchController.step().
## 2. Боец НЕ читает Input напрямую — он получает InputFrame аргументом.
## 3. Отзеркаливание выполняется через Visuals.scale.x (чистый Node2D), а не CharacterBody2D.
## 4. Если у FighterData задан sprite_sheet, автоматически отображается Sprite2D с шейдером
##    fighter_visual.gdshader (Hit Flash, Mirror Tint / Palette Swap) и поэтапная графика
##    боевых ранений по уровню HP (65%–34% и <= 33%). Иначе работают ColorRect (Grayboxing).

const FIGHTER_SHADER_PATH: String = "res://resources/shaders/fighter_visual.gdshader"

## Data-Driven профиль бойца (.tres со статами, спрайтшитом, портретом и приёмами).
@export var fighter_data: FighterData

## Запасные параметры движения и габаритов (если fighter_data не назначен).
@export var walk_forward_speed: float = 165.0
@export var walk_backward_speed: float = 130.0
@export var jump_velocity_y: float = -610.0
@export var jump_velocity_x: float = 195.0
@export var gravity: float = 1650.0
@export var body_width: float = 34.0
@export var standing_height: float = 88.0
@export var crouching_height: float = 56.0
@export var marker_top_offset: float = 14.0

var player_id: int = 1
var display_name: String = "FIGHTER"
var portrait: Texture2D = null
## Направление взгляда: +1 (вправо) или -1 (влево).
var facing_dir: int = 1
var max_hp: int = CombatConstants.DEFAULT_MAX_HP
var current_hp: int = CombatConstants.DEFAULT_MAX_HP
var super_meter: int = 0
var air_attack_used: bool = false
var invincible_frames: int = 0
var active_projectile_count: int = 0

var input_buffer: InputBuffer = InputBuffer.new()

var _command_recognizer: CommandRecognizer = CommandRecognizer.new()
var _animator: FighterAnimator = FighterAnimator.new()
var _combat_moves: Array[MoveData] = []
var _fatalities: Array[FatalityData] = []
var _base_color: Color = Color.WHITE
var _use_mirror_tint: bool = false
var _mirror_shift_color: Color = Color(0.35, 0.72, 1.0, 1.0)
var _hit_flash_frames: int = 0
var _hit_flash_color: Color = Color.WHITE
var _is_blocking_visual: bool = false
var _is_dizzy_visual: bool = false
var _is_dead_visual: bool = false
var _is_fatality_splat: bool = false
var _is_win_visual: bool = false
var _fatality_pose_stage: int = 0
var _fatality_charge_pulse: float = -1.0
var _fatality_charge_color: Color = Color(1.0, 0.2, 0.2, 1.0)
var _super_aura_active: bool = false
var _super_aura_color: Color = Color(1.0, 0.86, 0.24, 1.0)
var _shake_during_hitstop: bool = false
var _hitstop_shake_sign: float = 1.0
var _is_grounded: bool = true
var _combo_hits_taken: int = 0
var _combo_damage_taken: int = 0
var _last_landed_move_id: StringName = &""
var _same_move_streak: int = 0

var _sprite: Sprite2D = null
var _sprite_material: ShaderMaterial = null
var _damage_stage: int = 0

@onready var hitbox: Hitbox = $Hitbox
@onready var hurtbox: Hurtbox = $Hurtbox

@onready var _pushbox_shape: CollisionShape2D = $PushboxShape
@onready var _visuals: Node2D = $Visuals
@onready var _body_rect: ColorRect = $Visuals/BodyRect
@onready var _facing_marker: ColorRect = $Visuals/FacingMarker
@onready var _state_machine: StateMachine = $StateMachine


func _ready() -> void:
	if _pushbox_shape.shape != null:
		_pushbox_shape.shape = _pushbox_shape.shape.duplicate()

	_body_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_facing_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_sprite_nodes()


func _draw() -> void:
	# Мягкая контактная тень на полу арены (остается на полу и уменьшается при прыжке!).
	var floor_offset_y: float = maxf(CombatConstants.FLOOR_Y - global_position.y, 0.0)
	var height_factor: float = clampf(1.0 - floor_offset_y / 145.0, 0.35, 1.0)
	var is_flat: bool = _is_lying_down() or get_current_state_id() == CombatConstants.STATE_DEAD
	var rx: float = body_width * (1.3 if is_flat else 0.78) * height_factor
	var ry: float = 4.5 * height_factor
	var center: Vector2 = Vector2(0.0, floor_offset_y + 1.0)
	var points: PackedVector2Array = PackedVector2Array()
	const SEGMENTS: int = 16
	for i: int in range(SEGMENTS):
		var a: float = float(i) * TAU / float(SEGMENTS)
		points.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(points, Color(0.05, 0.04, 0.08, 0.42 * height_factor))
	if _is_win_visual:
		var rx_ring: float = rx * 1.32
		var ry_ring: float = ry * 1.45
		var ring_pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(SEGMENTS + 1):
			var a: float = float(i % SEGMENTS) * TAU / float(SEGMENTS)
			ring_pts.append(center + Vector2(cos(a) * rx_ring, sin(a) * ry_ring))
		draw_polyline(ring_pts, Color(1.0, 0.82, 0.22, 0.28), 2.8)
		draw_polyline(ring_pts, Color(1.0, 0.94, 0.48, 0.72), 1.2)
	if _super_aura_active:
		var aura_center: Vector2 = Vector2(0.0, -standing_height * 0.45)
		var aura_fill: Color = Color(_super_aura_color.r, _super_aura_color.g, _super_aura_color.b, 0.22)
		var aura_ring: Color = Color(_super_aura_color.r, _super_aura_color.g, _super_aura_color.b, 0.72)
		draw_circle(aura_center, body_width * 0.95, aura_fill)
		draw_arc(aura_center, body_width * 1.05, 0.0, TAU, 24, aura_ring, 2.0)
		draw_arc(center, rx * 1.25, 0.0, TAU, 20, aura_ring, 1.5)


## Инициализирует бойца перед стартом матча (вызывается из MatchController._ready).
func setup(p_player_id: int, initial_facing_dir: int, body_color: Color, use_mirror_tint: bool = false) -> void:
	player_id = p_player_id
	_base_color = body_color
	_use_mirror_tint = use_mirror_tint
	_load_fighter_data()

	collision_layer = (
		CombatConstants.LAYER_P1_PUSHBOX
		if player_id == 1
		else CombatConstants.LAYER_P2_PUSHBOX
	)
	collision_mask = CombatConstants.LAYER_WORLD

	hitbox.setup(player_id)
	hurtbox.setup(player_id)
	_state_machine.setup(self, CombatConstants.STATE_IDLE)
	super_meter = 0

	reset_for_round(global_position, initial_facing_dir)


## Полностью сбрасывает бойца в начальное состояние нового раунда (без перезагрузки сцены!).
func reset_for_round(start_pos: Vector2, initial_facing_dir: int) -> void:
	global_position = start_pos
	velocity = Vector2.ZERO
	_is_grounded = (global_position.y >= CombatConstants.FLOOR_Y - 0.001)
	current_hp = max_hp
	invincible_frames = 0
	active_projectile_count = 0
	air_attack_used = false
	_hit_flash_frames = 0
	_is_blocking_visual = false
	_is_dizzy_visual = false
	_is_dead_visual = false
	_is_fatality_splat = false
	_is_win_visual = false
	_fatality_pose_stage = 0
	_fatality_charge_pulse = -1.0
	_fatality_charge_color = Color(1.0, 0.2, 0.2, 1.0)
	_super_aura_active = false
	_shake_during_hitstop = false
	_hitstop_shake_sign = 1.0
	_combo_hits_taken = 0
	_combo_damage_taken = 0
	_last_landed_move_id = &""
	_same_move_streak = 0
	_visuals.position = Vector2.ZERO
	_visuals.rotation = 0.0
	_visuals.modulate = Color.WHITE
	_visuals.scale = Vector2(float(initial_facing_dir), 1.0)

	input_buffer.clear()
	hitbox.deactivate(false)
	hurtbox.set_vulnerable(true)

	set_facing(initial_facing_dir)
	set_crouching_pose(false)
	_state_machine.transition_to(CombatConstants.STATE_IDLE, null, true)
	_refresh_damage_stage_visual(true)
	_sync_sprite_animation()
	_refresh_body_color()
	queue_redraw()

	CombatEvents.fighter_health_changed.emit(player_id, current_hp, max_hp)
	CombatEvents.fighter_meter_changed.emit(player_id, super_meter, CombatConstants.MAX_SUPER_METER)


func record_input(input: InputFrame) -> void:
	input_buffer.push(input, facing_dir)


func step(input: InputFrame) -> void:
	_step_timers()
	_state_machine.step(input)
	_apply_physics()
	_sync_sprite_animation()
	queue_redraw()


func step_hitstop_visual() -> void:
	if not _shake_during_hitstop:
		return
	_hitstop_shake_sign = -_hitstop_shake_sign
	_visuals.position.x = _hitstop_shake_sign * 2.5


func end_hitstop_visual() -> void:
	_shake_during_hitstop = false
	_visuals.position.x = 0.0


func find_move_for_input(_input: InputFrame, stance: MoveData.RequiredStance) -> MoveData:
	if _combat_moves.is_empty():
		return null
	return _command_recognizer.poll_move(input_buffer, _combat_moves, stance, _can_use_move)


func find_super_cancel_for_input(stance: MoveData.RequiredStance) -> MoveData:
	if fighter_data == null or fighter_data.super_moves.is_empty():
		return null
	return _command_recognizer.poll_move(input_buffer, fighter_data.super_moves, stance, _can_use_move)


func poll_fatality(distance_to_opponent: float) -> FatalityData:
	if _fatalities.is_empty():
		return null
	return _command_recognizer.poll_fatality(input_buffer, _fatalities, distance_to_opponent)


func is_actionable_for_fatality() -> bool:
	if not is_grounded():
		return false
	var id: StringName = get_current_state_id()
	return (
		id == CombatConstants.STATE_IDLE
		or id == CombatConstants.STATE_WALK
		or id == CombatConstants.STATE_CROUCH
		or id == CombatConstants.STATE_BLOCK
	)


func get_primary_fatality() -> FatalityData:
	for fatality: FatalityData in _fatalities:
		if fatality != null:
			return fatality
	return null


func get_primary_fatality_hint() -> String:
	var fatality: FatalityData = get_primary_fatality()
	return fatality.input_hint if fatality != null else ""


func is_in_counter_window() -> bool:
	if get_current_state_id() != CombatConstants.STATE_ATTACK:
		return false
	var move: MoveData = _get_active_move()
	if move == null:
		return false
	return get_state_frame() < (move.startup_frames + move.active_frames)


func is_in_combo_hitstun() -> bool:
	return get_current_state_id() == CombatConstants.STATE_HITSTUN and not _is_lying_down()


func will_block_hit(hit_level: MoveData.HitLevel) -> bool:
	return _state_machine.can_block(hit_level)


func register_landed_move_and_get_stale_pct(move_id: StringName) -> int:
	if move_id != &"" and move_id == _last_landed_move_id:
		_same_move_streak = mini(_same_move_streak + 1, 8)
	else:
		_last_landed_move_id = move_id
		_same_move_streak = 1

	if _same_move_streak <= 2:
		return 100
	if _same_move_streak == 3:
		return 85
	return 70


func force_idle() -> void:
	_state_machine.transition_to(CombatConstants.STATE_IDLE, null, true)
	_sync_sprite_animation()


func force_dizzy() -> void:
	_state_machine.transition_to(CombatConstants.STATE_DIZZY)
	_sync_sprite_animation()


func force_dead(hit_info: HitInfo = null) -> void:
	_state_machine.transition_to(CombatConstants.STATE_DEAD, hit_info)
	_sync_sprite_animation()


func force_fatality_death() -> void:
	_state_machine.transition_to(CombatConstants.STATE_DEAD, &"fatality_obliterate", true)
	_sync_sprite_animation()


func force_win() -> void:
	_state_machine.transition_to(CombatConstants.STATE_WIN, null, true)
	_sync_sprite_animation()


func spawn_projectile(move: MoveData) -> void:
	var offset: Vector2 = Vector2(
		move.projectile_spawn_offset.x * float(facing_dir),
		move.projectile_spawn_offset.y
	)
	CombatEvents.projectile_spawn_requested.emit(player_id, move, facing_dir, global_position + offset)


func can_be_hit() -> bool:
	return hurtbox.is_vulnerable and invincible_frames <= 0


func receive_hit(hit_info: HitInfo, stale_pct: int = 100, pre_hit_in_combo: bool = false) -> int:
	var move: MoveData = hit_info.move
	var blocked: bool = _state_machine.can_block(move.hit_level)
	hit_info.was_blocked = blocked
	if blocked:
		_combo_hits_taken = 0
		_combo_damage_taken = 0
		hit_info.is_counter = false
		hit_info.is_first_attack = false
		hit_info.combo_count = 0
		hit_info.combo_total_damage = 0
		hit_info.damage_dealt = move.chip_damage
	else:
		if pre_hit_in_combo:
			_combo_hits_taken += 1
		else:
			_combo_hits_taken = 1
			_combo_damage_taken = 0

		var combo_pct: int = 100
		if _combo_hits_taken == 2:
			combo_pct = 85
		elif _combo_hits_taken == 3:
			combo_pct = 72
		elif _combo_hits_taken >= 4:
			combo_pct = 60

		var counter_pct: int = 110 if hit_info.is_counter else 100
		hit_info.damage_dealt = maxi((move.damage * combo_pct * stale_pct * counter_pct) / 1000000, 5)
		_combo_damage_taken += hit_info.damage_dealt
		hit_info.combo_count = _combo_hits_taken
		hit_info.combo_total_damage = _combo_damage_taken

	current_hp = maxi(current_hp - hit_info.damage_dealt, 0)
	CombatEvents.fighter_health_changed.emit(player_id, current_hp, max_hp)
	_refresh_damage_stage_visual()

	_hit_flash_frames = CombatConstants.HIT_FLASH_FRAMES
	_hit_flash_color = Color(0.55, 0.9, 1.0, 1.0) if blocked else Color(1.0, 1.0, 1.0, 1.0)
	_shake_during_hitstop = true

	if blocked:
		_refresh_body_color()
		var block_state: BlockState = _state_machine.current_state as BlockState
		if block_state != null:
			block_state.apply_blockstun(
				move.blockstun_frames,
				float(hit_info.attack_dir) * move.block_pushback_x
			)
		return move.block_hitstop_frames

	if _state_machine.current_state is HitstunState:
		var hitstun_state: HitstunState = _state_machine.current_state as HitstunState
		_state_machine.state_frame = 0
		hitstun_state.apply_hit(hit_info)
	else:
		_state_machine.transition_to(CombatConstants.STATE_HITSTUN, hit_info)

	_sync_sprite_animation()
	_refresh_body_color()
	return move.hitstop_frames


func apply_corner_recoil(recoil_velocity_x: float) -> void:
	if is_grounded():
		velocity.x = recoil_velocity_x


func grant_invincibility(frames: int) -> void:
	invincible_frames = maxi(invincible_frames, frames)


func reset_meter_for_match() -> void:
	super_meter = 0
	_super_aura_active = false
	CombatEvents.fighter_meter_changed.emit(player_id, super_meter, CombatConstants.MAX_SUPER_METER)


func add_super_meter(amount: int) -> void:
	if amount <= 0 or super_meter >= CombatConstants.MAX_SUPER_METER:
		return
	var next_val: int = mini(super_meter + amount, CombatConstants.MAX_SUPER_METER)
	if next_val != super_meter:
		super_meter = next_val
		CombatEvents.fighter_meter_changed.emit(player_id, super_meter, CombatConstants.MAX_SUPER_METER)


func spend_super_meter(cost: int) -> void:
	if cost <= 0:
		return
	super_meter = maxi(super_meter - cost, 0)
	CombatEvents.fighter_meter_changed.emit(player_id, super_meter, CombatConstants.MAX_SUPER_METER)


func restore_full_super_meter() -> void:
	if super_meter == CombatConstants.MAX_SUPER_METER:
		return
	super_meter = CombatConstants.MAX_SUPER_METER
	CombatEvents.fighter_meter_changed.emit(player_id, super_meter, CombatConstants.MAX_SUPER_METER)


func set_super_aura_visual(active: bool, aura_color: Color = Color(1.0, 0.86, 0.24, 1.0)) -> void:
	_super_aura_active = active
	if active:
		_super_aura_color = aura_color
	_refresh_body_color()
	queue_redraw()


func restore_full_hp() -> void:
	if current_hp == max_hp:
		return
	current_hp = max_hp
	_refresh_damage_stage_visual()
	_refresh_body_color()
	CombatEvents.fighter_health_changed.emit(player_id, current_hp, max_hp)


func set_facing(new_dir: int) -> void:
	if new_dir != 1 and new_dir != -1:
		return
	facing_dir = new_dir
	_visuals.scale.x = float(facing_dir)


func set_crouching_pose(is_crouching_now: bool) -> void:
	var height: float = crouching_height if is_crouching_now else standing_height
	var half_width: float = body_width * 0.5

	var rect_shape: RectangleShape2D = _pushbox_shape.shape as RectangleShape2D
	if rect_shape != null:
		rect_shape.size = Vector2(body_width, height)
	_pushbox_shape.position = Vector2(0.0, -height * 0.5)

	if hurtbox != null:
		hurtbox.set_box_size(body_width, height)

	_body_rect.size = Vector2(body_width, height)
	_body_rect.position = Vector2(-half_width, -height)
	_facing_marker.position.y = -height + marker_top_offset


func set_block_visual(is_blocking_now: bool) -> void:
	_is_blocking_visual = is_blocking_now
	_refresh_body_color()


func set_dizzy_visual(active: bool, sway_angle: float) -> void:
	_is_dizzy_visual = active
	_visuals.rotation = sway_angle if active else 0.0
	_visuals.position.y = 0.0
	_refresh_body_color()


func set_knockdown_visual(is_knocked_down: bool) -> void:
	# Для реального спрайтшита кадр 15 уже нарисован лежа — не переворачиваем Visuals на 90°!
	if _has_sprite_sheet():
		_visuals.rotation = 0.0
		_visuals.position.y = 0.0
		return

	if is_knocked_down:
		_visuals.rotation = -PI * 0.5 * float(facing_dir)
		_visuals.position.y = -body_width * 0.5
	else:
		_visuals.rotation = 0.0
		_visuals.position.y = 0.0


func set_dead_visual(active: bool) -> void:
	_is_dead_visual = active
	set_knockdown_visual(active)
	_refresh_body_color()


func set_fatality_splat_visual(active: bool) -> void:
	_is_fatality_splat = active
	if _has_sprite_sheet():
		_visuals.rotation = 0.0
		_visuals.position = Vector2.ZERO
		_visuals.scale = Vector2(float(facing_dir), 1.0)
	elif active:
		_visuals.rotation = 0.0
		_visuals.position = Vector2.ZERO
		_visuals.scale = Vector2(float(facing_dir) * 1.45, 0.2)
	else:
		_visuals.scale = Vector2(float(facing_dir), 1.0)
	_refresh_body_color()


func set_fatality_charge_visual(
	active: bool,
	pulse: float = 0.0,
	theme_color: Color = Color(1.0, 0.2, 0.2, 1.0)
) -> void:
	_fatality_charge_pulse = clampf(pulse, 0.0, 1.0) if active else -1.0
	if active:
		_fatality_charge_color = theme_color
	_refresh_body_color()


func set_win_visual(active: bool) -> void:
	_is_win_visual = active
	_refresh_body_color()
	queue_redraw()


func set_fatality_pose_stage(stage: int) -> void:
	_fatality_pose_stage = stage
	_sync_sprite_animation()


func is_grounded() -> bool:
	return _is_grounded


func is_crouching() -> bool:
	return _state_machine.is_crouching()


func is_blocking() -> bool:
	return _state_machine.is_blocking()


func allows_auto_facing() -> bool:
	return _state_machine.allows_auto_facing()


func get_current_state_id() -> StringName:
	return _state_machine.get_current_state_id()


func get_active_move_id() -> StringName:
	var move: MoveData = _get_active_move()
	return move.move_id if move != null else &""


func get_state_frame() -> int:
	return _state_machine.state_frame


func get_half_width() -> float:
	return body_width * 0.5


func get_pushbox_world_rect() -> Rect2:
	var rect_shape: RectangleShape2D = _pushbox_shape.shape as RectangleShape2D
	var box_size: Vector2 = rect_shape.size if rect_shape != null else Vector2(body_width, standing_height)
	return Rect2(_pushbox_shape.global_position - box_size * 0.5, box_size)


func _ensure_sprite_nodes() -> void:
	_sprite = _visuals.get_node_or_null("FighterSprite") as Sprite2D
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.name = "FighterSprite"
		_sprite.centered = true
		_sprite.hframes = 4
		_sprite.vframes = 4
		_sprite.visible = false
		_visuals.add_child(_sprite)

	if ResourceLoader.exists(FIGHTER_SHADER_PATH):
		var shader: Shader = load(FIGHTER_SHADER_PATH) as Shader
		if shader != null:
			_sprite_material = ShaderMaterial.new()
			_sprite_material.shader = shader
			_sprite.material = _sprite_material


func _load_fighter_data() -> void:
	_combat_moves.clear()
	_fatalities.clear()
	portrait = null

	if fighter_data == null:
		display_name = "PLAYER %d" % player_id
		push_warning("Fighter P%d: не назначен FighterData (.tres) — удары не будут работать!" % player_id)
		_apply_sprite_sheet(null)
		return

	display_name = fighter_data.display_name
	portrait = fighter_data.portrait
	max_hp = fighter_data.max_hp
	body_width = fighter_data.body_width
	standing_height = fighter_data.standing_height
	crouching_height = fighter_data.crouching_height
	walk_forward_speed = fighter_data.walk_forward_speed
	walk_backward_speed = fighter_data.walk_backward_speed
	jump_velocity_y = fighter_data.jump_velocity_y
	jump_velocity_x = fighter_data.jump_velocity_x
	gravity = fighter_data.gravity
	_mirror_shift_color = fighter_data.mirror_shift_color
	_combat_moves = fighter_data.get_all_combat_moves()
	# duplicate() обязателен: Array в GDScript передается по ссылке (как в JS). Без копии _fatalities.clear()
	# при следующем setup() очищал бы массив внутри закэшированного .tres — и фаталити пропадало до перезапуска.
	_fatalities = fighter_data.fatalities.duplicate()
	_damage_stage = 0
	_apply_sprite_sheet(fighter_data.sprite_sheet)


func _apply_sprite_sheet(sheet: Texture2D) -> void:
	var has_sheet: bool = sheet != null
	if _sprite != null:
		var target_vframes: int = (
			maxi(int(round(float(sheet.get_height()) / 256.0)), 4)
			if has_sheet
			else 4
		)
		var max_frame: int = 4 * target_vframes - 1
		if _sprite.frame > max_frame:
			_sprite.frame = 0
		_sprite.texture = sheet
		_sprite.hframes = 4
		_sprite.vframes = target_vframes
		_sprite.visible = has_sheet
	_body_rect.visible = not has_sheet
	_facing_marker.visible = not has_sheet
	if _sprite_material != null:
		_sprite_material.set_shader_parameter(&"use_mirror_tint", _use_mirror_tint)
		_sprite_material.set_shader_parameter(&"mirror_shift_color", _mirror_shift_color)


func _refresh_damage_stage_visual(force: bool = false) -> void:
	if fighter_data == null or _sprite == null:
		return
	var target_stage: int = FighterData.compute_damage_stage(current_hp, max_hp)
	var target_sheet: Texture2D = fighter_data.get_sprite_sheet_for_stage(target_stage)
	if not force and target_stage == _damage_stage and _sprite.texture == target_sheet:
		return
	_damage_stage = target_stage
	_apply_sprite_sheet(target_sheet)


func _has_sprite_sheet() -> bool:
	return _sprite != null and _sprite.texture != null


func _get_active_move() -> MoveData:
	var attack_state: AttackState = _state_machine.current_state as AttackState
	return attack_state.current_move if attack_state != null else null


func _is_lying_down() -> bool:
	var hitstun_state: HitstunState = _state_machine.current_state as HitstunState
	return hitstun_state != null and hitstun_state.is_lying_down()


func _sync_sprite_animation() -> void:
	if not _has_sprite_sheet():
		return
	var state_id: StringName = get_current_state_id()
	var lying: bool = _is_lying_down()
	var fid: StringName = fighter_data.fighter_id if fighter_data != null else &""
	_animator.apply_pose(
		_sprite,
		state_id,
		get_state_frame(),
		_get_active_move(),
		is_crouching(),
		lying,
		_is_fatality_splat,
		fid,
		_fatality_pose_stage
	)


func _can_use_move(move: MoveData) -> bool:
	if move.meter_cost > super_meter:
		return false
	if (
		move.spawns_projectile
		and not move.is_super_move
		and active_projectile_count >= CombatConstants.MAX_PROJECTILES_PER_FIGHTER
	):
		return false
	return true


func _step_timers() -> void:
	if _hit_flash_frames > 0:
		_hit_flash_frames -= 1
		if _hit_flash_frames == 0:
			_refresh_body_color()

	if invincible_frames > 0:
		invincible_frames -= 1
		_visuals.modulate.a = 0.45 if (invincible_frames % 4) < 2 else 1.0
		if invincible_frames == 0:
			_visuals.modulate.a = 1.0


func _refresh_body_color() -> void:
	var has_dedicated_damage_sheets: bool = (
		fighter_data != null
		and fighter_data.get_sprite_sheet_for_stage(1) != fighter_data.sprite_sheet
	)
	var wear: float = (
		0.0
		if has_dedicated_damage_sheets
		else (1.0 - clampf(float(current_hp) / float(maxi(max_hp, 1)), 0.0, 1.0))
	)

	if _has_sprite_sheet() and _sprite_material != null:
		_sprite_material.set_shader_parameter(&"wear_amount", wear)
		_sprite_material.set_shader_parameter(&"darken_amount", 0.35 if (_is_dead_visual or _is_fatality_splat) else 0.0)

		if _hit_flash_frames > 0:
			_sprite_material.set_shader_parameter(&"flash_color", _hit_flash_color)
			_sprite_material.set_shader_parameter(&"flash_amount", 0.85)
		elif _fatality_charge_pulse >= 0.0:
			var charge_col: Color = _fatality_charge_color.lerp(Color(1.0, 0.96, 0.55, 1.0), _fatality_charge_pulse)
			_sprite_material.set_shader_parameter(&"flash_color", charge_col)
			_sprite_material.set_shader_parameter(&"flash_amount", 0.55)
		else:
			_sprite_material.set_shader_parameter(&"flash_amount", 0.0)

		if _is_dizzy_visual:
			_sprite_material.set_shader_parameter(&"tint_color", Color(1.0, 0.9, 0.35, 1.0))
			_sprite_material.set_shader_parameter(&"tint_amount", 0.22)
		elif _is_blocking_visual:
			_sprite_material.set_shader_parameter(&"tint_color", Color(0.55, 0.85, 1.0, 1.0))
			_sprite_material.set_shader_parameter(&"tint_amount", 0.28)
		elif _super_aura_active:
			_sprite_material.set_shader_parameter(&"tint_color", _super_aura_color)
			_sprite_material.set_shader_parameter(&"tint_amount", 0.36)
		else:
			_sprite_material.set_shader_parameter(&"tint_amount", 0.0)
		return

	# Fallback для Grayboxing-прямоугольников (если sprite_sheet не назначен).
	if _is_fatality_splat:
		_body_rect.color = Color(0.55, 0.04, 0.08, 1.0)
	elif _hit_flash_frames > 0:
		_body_rect.color = _hit_flash_color
	elif _fatality_charge_pulse >= 0.0:
		_body_rect.color = _fatality_charge_color.lerp(Color(1.0, 0.96, 0.55, 1.0), _fatality_charge_pulse)
	elif _is_dead_visual:
		_body_rect.color = _base_color.darkened(0.5)
	elif _is_dizzy_visual:
		_body_rect.color = _base_color.lerp(Color(0.95, 0.85, 0.3, 1.0), 0.4)
	elif _is_blocking_visual:
		_body_rect.color = _base_color.lerp(Color(0.75, 0.88, 1.0, 1.0), 0.55)
	elif _super_aura_active:
		_body_rect.color = _base_color.lerp(_super_aura_color, 0.55)
	else:
		_body_rect.color = _base_color


func _apply_physics() -> void:
	# Чистая арифметическая кинематика вместо move_and_slide() / PhysicsServer2D:
	# гарантирует 100% идентичный результат при многократных вызовах simulate_tick()
	# внутри одного кадра во время отката Rollback Netcode!
	velocity.y += gravity * CombatConstants.FIXED_DT
	global_position.x += velocity.x * CombatConstants.FIXED_DT
	global_position.y += velocity.y * CombatConstants.FIXED_DT
	if global_position.y >= CombatConstants.FLOOR_Y:
		global_position.y = CombatConstants.FLOOR_Y
		if velocity.y > 0.0:
			velocity.y = 0.0
		_is_grounded = true
	else:
		_is_grounded = false


func save_state() -> Dictionary:
	return {
		"global_position": global_position,
		"velocity": velocity,
		"is_grounded": _is_grounded,
		"facing_dir": facing_dir,
		"current_hp": current_hp,
		"super_meter": super_meter,
		"air_attack_used": air_attack_used,
		"invincible_frames": invincible_frames,
		"active_projectile_count": active_projectile_count,
		"hit_flash_frames": _hit_flash_frames,
		"hit_flash_color": _hit_flash_color,
		"is_blocking_visual": _is_blocking_visual,
		"is_dizzy_visual": _is_dizzy_visual,
		"is_dead_visual": _is_dead_visual,
		"is_fatality_splat": _is_fatality_splat,
		"is_win_visual": _is_win_visual,
		"fatality_pose_stage": _fatality_pose_stage,
		"fatality_charge_pulse": _fatality_charge_pulse,
		"fatality_charge_color": _fatality_charge_color,
		"super_aura_active": _super_aura_active,
		"super_aura_color": _super_aura_color,
		"shake_during_hitstop": _shake_during_hitstop,
		"hitstop_shake_sign": _hitstop_shake_sign,
		"visuals_pos": _visuals.position,
		"visuals_rot": _visuals.rotation,
		"visuals_scale": _visuals.scale,
		"combo_hits_taken": _combo_hits_taken,
		"combo_damage_taken": _combo_damage_taken,
		"last_landed_move_id": _last_landed_move_id,
		"same_move_streak": _same_move_streak,
		"state_machine": _state_machine.save_state(),
		"hitbox": hitbox.save_state(),
		"hurtbox": hurtbox.save_state(),
		"input_buffer": input_buffer.save_state(),
	}


func load_state(state: Dictionary) -> void:
	_state_machine.load_state(state["state_machine"] as Dictionary)

	global_position = state["global_position"] as Vector2
	velocity = state["velocity"] as Vector2
	_is_grounded = bool(state["is_grounded"])
	current_hp = int(state["current_hp"])
	super_meter = int(state.get("super_meter", 0))
	air_attack_used = bool(state["air_attack_used"])
	invincible_frames = int(state["invincible_frames"])
	active_projectile_count = int(state["active_projectile_count"])

	set_facing(int(state["facing_dir"]))
	_visuals.scale = state["visuals_scale"] as Vector2
	set_crouching_pose(is_crouching())

	hitbox.load_state(state["hitbox"] as Dictionary)
	hurtbox.load_state(state["hurtbox"] as Dictionary)
	input_buffer.load_state(state["input_buffer"] as Dictionary)

	_hit_flash_frames = int(state["hit_flash_frames"])
	_hit_flash_color = state["hit_flash_color"] as Color
	_is_blocking_visual = bool(state["is_blocking_visual"])
	_is_dizzy_visual = bool(state["is_dizzy_visual"])
	_is_dead_visual = bool(state["is_dead_visual"])
	_is_fatality_splat = bool(state["is_fatality_splat"])
	_is_win_visual = bool(state.get("is_win_visual", false))
	_fatality_pose_stage = int(state.get("fatality_pose_stage", 0))
	_fatality_charge_pulse = float(state["fatality_charge_pulse"])
	_fatality_charge_color = state.get("fatality_charge_color", Color(1.0, 0.2, 0.2, 1.0)) as Color
	_super_aura_active = bool(state.get("super_aura_active", false))
	_super_aura_color = state.get("super_aura_color", Color(1.0, 0.86, 0.24, 1.0)) as Color
	_shake_during_hitstop = bool(state["shake_during_hitstop"])
	_hitstop_shake_sign = float(state["hitstop_shake_sign"])
	_combo_hits_taken = int(state.get("combo_hits_taken", 0))
	_combo_damage_taken = int(state.get("combo_damage_taken", 0))
	_last_landed_move_id = StringName(state.get("last_landed_move_id", &""))
	_same_move_streak = int(state.get("same_move_streak", 0))
	_visuals.position = state["visuals_pos"] as Vector2
	_visuals.rotation = float(state["visuals_rot"])
	_visuals.modulate.a = 0.45 if (invincible_frames > 0 and (invincible_frames % 4) < 2) else 1.0

	_refresh_damage_stage_visual(true)
	_sync_sprite_animation()
	_refresh_body_color()
	queue_redraw()

	if not CombatEvents.is_resimulating:
		CombatEvents.fighter_health_changed.emit(player_id, current_hp, max_hp)
		CombatEvents.fighter_meter_changed.emit(player_id, super_meter, CombatConstants.MAX_SUPER_METER)


func compute_hash() -> int:
	var h: int = 1469598103934665603
	var px: int = int(round(global_position.x * 10000.0))
	var py: int = int(round(global_position.y * 10000.0))
	var vx: int = int(round(velocity.x * 10000.0))
	var vy: int = int(round(velocity.y * 10000.0))
	h = ((h * 1099511628211) ^ px) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ py) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ vx) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ vy) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ facing_dir) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ current_hp) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ super_meter) & 0x7FFFFFFFFFFFFFFF
	var flags: int = (
		(1 if _is_grounded else 0)
		| (2 if air_attack_used else 0)
		| (4 if hitbox.is_active else 0)
		| (8 if hitbox.has_hit() else 0)
		| (16 if hurtbox.is_vulnerable else 0)
		| (32 if _super_aura_active else 0)
		| (64 if _is_win_visual else 0)
	)
	h = ((h * 1099511628211) ^ flags) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ _fatality_pose_stage) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ invincible_frames) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ active_projectile_count) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ hash(String(get_current_state_id()))) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ get_state_frame()) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ hash(String(get_active_move_id()))) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ input_buffer.compute_hash()) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ _combo_hits_taken) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ _combo_damage_taken) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ hash(String(_last_landed_move_id))) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ _same_move_streak) & 0x7FFFFFFFFFFFFFFF
	return h
