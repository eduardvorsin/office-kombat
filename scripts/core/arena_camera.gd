class_name ArenaCamera
extends Camera2D
## Динамическая 2D-камера арены + Screen Shake (тряска при ударах).
##
## Полностью КОСМЕТИЧЕСКИЙ компонент:
## - Работает в _process(delta) и никак не влияет на физику или координаты бойцов.
## - Подписывается на CombatEvents (бойцы вообще не знают о существовании камеры!).
## - Здесь разрешен randf_range(), так как offset камеры не участвует в симуляции.

@export var fighter_p1: Fighter
@export var fighter_p2: Fighter

@export_group("Follow & Zoom")
@export var min_zoom: float = 1.0
@export var max_zoom: float = 1.2
@export var win_zoom: float = 1.32
@export var fatality_zoom: float = 1.45
@export var min_distance: float = 90.0
@export var max_distance: float = 300.0
@export var follow_speed: float = 10.0
@export var zoom_speed: float = 6.0
@export var vertical_offset: float = -48.0

@export_group("Arena Limits")
@export var arena_top: int = 0
@export var arena_bottom: int = 270

@export_group("Screen Shake")
@export var shake_decay: float = 36.0

var _shake_strength: float = 0.0
var _is_fatality_zoom: bool = false
var _win_focus_player_id: int = 0


func _ready() -> void:
	limit_left = int(CombatConstants.ARENA_LEFT)
	limit_right = int(CombatConstants.ARENA_RIGHT)
	limit_top = arena_top
	limit_bottom = arena_bottom

	global_position = Vector2(
		(CombatConstants.ARENA_LEFT + CombatConstants.ARENA_RIGHT) * 0.5,
		float(arena_top + arena_bottom) * 0.5
	)
	make_current()

	CombatEvents.hit_landed.connect(_on_hit_landed)
	CombatEvents.hit_blocked.connect(_on_hit_blocked)
	CombatEvents.projectiles_clashed.connect(_on_projectiles_clashed)
	CombatEvents.super_activated.connect(_on_super_activated)
	CombatEvents.fatality_triggered.connect(_on_fatality_triggered)
	CombatEvents.fatality_impacted.connect(_on_fatality_impacted)
	CombatEvents.win_pose_started.connect(_on_win_pose_started)
	CombatEvents.round_intro_started.connect(_on_round_intro_started)
	CombatEvents.round_fight_started.connect(_on_round_fight_started)
	CombatEvents.match_started.connect(_on_match_started)


func _process(delta: float) -> void:
	_update_follow_and_zoom(delta)
	_update_shake(delta)


func add_shake(amount: float) -> void:
	_shake_strength = maxf(_shake_strength, amount)


func _update_follow_and_zoom(delta: float) -> void:
	if fighter_p1 == null or fighter_p2 == null:
		return

	var midpoint: Vector2 = (fighter_p1.global_position + fighter_p2.global_position) * 0.5
	midpoint.y += vertical_offset

	var distance: float = absf(fighter_p2.global_position.x - fighter_p1.global_position.x)
	var t: float = clampf((distance - min_distance) / maxf(max_distance - min_distance, 1.0), 0.0, 1.0)
	var target_zoom_val: float = lerpf(max_zoom, min_zoom, t)
	if _win_focus_player_id == 1 or _win_focus_player_id == 2:
		var win_f: Fighter = fighter_p1 if _win_focus_player_id == 1 else fighter_p2
		midpoint = midpoint.lerp(win_f.global_position + Vector2(0.0, vertical_offset + 6.0), 0.72)
		target_zoom_val = win_zoom
	elif _is_fatality_zoom:
		target_zoom_val = fatality_zoom

	var follow_weight: float = clampf(follow_speed * delta, 0.0, 1.0)
	var zoom_weight: float = clampf(zoom_speed * delta, 0.0, 1.0)

	global_position = global_position.lerp(midpoint, follow_weight)
	var next_zoom: float = lerpf(zoom.x, target_zoom_val, zoom_weight)
	zoom = Vector2(next_zoom, next_zoom)


func _update_shake(delta: float) -> void:
	if _shake_strength > 0.01:
		offset = Vector2(
			randf_range(-_shake_strength, _shake_strength),
			randf_range(-_shake_strength, _shake_strength)
		)
		_shake_strength = move_toward(_shake_strength, 0.0, shake_decay * delta)
	else:
		_shake_strength = 0.0
		offset = Vector2.ZERO


func _on_hit_landed(hit_info: HitInfo) -> void:
	if CombatEvents.is_resimulating or hit_info.move == null:
		return
	add_shake(hit_info.move.screen_shake)


func _on_hit_blocked(hit_info: HitInfo) -> void:
	if CombatEvents.is_resimulating or hit_info.move == null:
		return
	add_shake(hit_info.move.screen_shake * 0.35)


func _on_projectiles_clashed(_contact_point: Vector2) -> void:
	if CombatEvents.is_resimulating:
		return
	add_shake(CombatConstants.PROJECTILE_CLASH_SHAKE)


func _on_super_activated(_player_id: int, _move: MoveData, _origin_pos: Vector2) -> void:
	if CombatEvents.is_resimulating:
		return
	add_shake(CombatConstants.SUPER_ACTIVATE_SHAKE)


func _on_fatality_triggered(_attacker_id: int, _fatality_data: FatalityData) -> void:
	if CombatEvents.is_resimulating:
		return
	_is_fatality_zoom = true


func _on_fatality_impacted(_attacker_id: int, _fatality_data: FatalityData, _impact_pos: Vector2) -> void:
	if CombatEvents.is_resimulating:
		return
	add_shake(CombatConstants.FATALITY_IMPACT_SHAKE)


func _on_win_pose_started(winner_id: int, _fighter_data: FighterData, _winner_pos: Vector2) -> void:
	if CombatEvents.is_resimulating:
		return
	_is_fatality_zoom = false
	_win_focus_player_id = winner_id


func _on_round_intro_started(_round_number: int) -> void:
	if CombatEvents.is_resimulating:
		return
	_is_fatality_zoom = false
	_win_focus_player_id = 0


func _on_round_fight_started(_round_number: int) -> void:
	if CombatEvents.is_resimulating:
		return
	_is_fatality_zoom = false
	_win_focus_player_id = 0


func _on_match_started(
	_p1_name: String,
	_p2_name: String,
	_p1_portrait: Texture2D,
	_p2_portrait: Texture2D
) -> void:
	if CombatEvents.is_resimulating:
		return
	_is_fatality_zoom = false
	_win_focus_player_id = 0
