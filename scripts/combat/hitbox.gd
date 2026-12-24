class_name Hitbox
extends Area2D
## Зона нанесения урона (кулак, нога, оружие).
##
## Используется как Area2D + CollisionShape2D, а пересечение Hitbox <-> Hurtbox проверяется
## в MatchController через Rect2.intersects() в тот же тик — мгновенно и детерминированно.
## Цветные прямоугольники фаз (Startup/Active/Recovery) скрыты в обычном режиме
## и включаются клавишей F1 вместе с DebugOverlay.

var is_active: bool = false
var active_move: MoveData = null
var show_debug_visual: bool = false

var _has_hit_current_attack: bool = false
var _wants_visual: bool = false

@onready var _shape: CollisionShape2D = $HitboxShape
@onready var _visual: ColorRect = $HitboxVisual


func _ready() -> void:
	if _shape.shape == null:
		push_warning("Hitbox: у HitboxShape не задана форма — создаю RectangleShape2D автоматически.")
		_shape.shape = RectangleShape2D.new()
	else:
		_shape.shape = _shape.shape.duplicate()

	if _visual != null:
		_visual.visible = false
		_visual.mouse_filter = Control.MOUSE_FILTER_IGNORE

	CombatEvents.debug_toggled.connect(_on_debug_toggled)


func setup(owner_player_id: int) -> void:
	if owner_player_id == 1:
		collision_layer = CombatConstants.LAYER_P1_HITBOX
		collision_mask = CombatConstants.LAYER_P2_HURTBOX
	else:
		collision_layer = CombatConstants.LAYER_P2_HITBOX
		collision_mask = CombatConstants.LAYER_P1_HURTBOX

	deactivate(false)


func reset_for_move(move: MoveData, facing_dir: int) -> void:
	active_move = move
	_has_hit_current_attack = false
	is_active = false
	monitoring = false
	monitorable = false

	position = Vector2(move.hitbox_offset.x * float(facing_dir), move.hitbox_offset.y)

	var rect_shape: RectangleShape2D = _shape.shape as RectangleShape2D
	if rect_shape != null:
		rect_shape.size = move.hitbox_size

	if _visual != null:
		_visual.size = move.hitbox_size
		_visual.position = -move.hitbox_size * 0.5


func show_phase_visual(color: Color) -> void:
	_wants_visual = true
	if _visual == null:
		return
	_visual.color = color
	_visual.visible = show_debug_visual


func activate() -> void:
	is_active = true
	monitoring = true
	monitorable = true


func deactivate(keep_visual: bool = false) -> void:
	is_active = false
	monitoring = false
	monitorable = false
	if not keep_visual:
		active_move = null
		_wants_visual = false
		if _visual != null:
			_visual.visible = false


func can_hit() -> bool:
	return is_active and active_move != null and not _has_hit_current_attack


func has_hit() -> bool:
	return _has_hit_current_attack


func mark_hit() -> void:
	_has_hit_current_attack = true


func get_world_rect() -> Rect2:
	var rect_shape: RectangleShape2D = _shape.shape as RectangleShape2D
	var box_size: Vector2 = rect_shape.size if rect_shape != null else Vector2.ZERO
	return Rect2(_shape.global_position - box_size * 0.5, box_size)


func save_state() -> Dictionary:
	var rect_shape: RectangleShape2D = _shape.shape as RectangleShape2D
	var box_size: Vector2 = rect_shape.size if rect_shape != null else Vector2.ZERO
	var vis_col: Color = _visual.color if _visual != null else Color.TRANSPARENT
	return {
		"is_active": is_active,
		"active_move": active_move,
		"has_hit": _has_hit_current_attack,
		"wants_visual": _wants_visual,
		"position": position,
		"box_size": box_size,
		"visual_color": vis_col,
	}


func load_state(state: Dictionary) -> void:
	is_active = bool(state["is_active"])
	active_move = state["active_move"] as MoveData
	_has_hit_current_attack = bool(state["has_hit"])
	_wants_visual = bool(state["wants_visual"])
	position = state["position"] as Vector2
	monitoring = is_active
	monitorable = is_active

	var box_size: Vector2 = state["box_size"] as Vector2
	var rect_shape: RectangleShape2D = _shape.shape as RectangleShape2D
	if rect_shape != null:
		rect_shape.size = box_size
	if _visual != null:
		_visual.size = box_size
		_visual.position = -box_size * 0.5
		_visual.color = state["visual_color"] as Color
		_visual.visible = show_debug_visual and _wants_visual


func _on_debug_toggled(enabled: bool) -> void:
	show_debug_visual = enabled
	if _visual != null:
		_visual.visible = enabled and _wants_visual
