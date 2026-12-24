class_name Projectile
extends Area2D
## Детерминированный снаряд (вешается на сцену scenes/fighter/projectile.tscn).
##
## Если в MoveData задана projectile_texture, автоматически отображает пиксельный Sprite2D
## (и скрывает временный ColorRect Visual). Управляется строго из MatchController.

var owner_id: int = 0
var move: MoveData = null
var direction: int = 1
var speed: float = 240.0
var lifetime_ticks: int = 180
var is_expired: bool = false

var _sprite: Sprite2D = null

@onready var _shape: CollisionShape2D = $HitboxShape
@onready var _visual: ColorRect = $Visual


func _ready() -> void:
	if _shape.shape == null:
		push_warning("Projectile: у HitboxShape не задана форма — создаю RectangleShape2D автоматически.")
		_shape.shape = RectangleShape2D.new()
	else:
		_shape.shape = _shape.shape.duplicate()

	if _visual != null:
		_visual.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_sprite = Sprite2D.new()
	_sprite.centered = true
	_sprite.visible = false
	add_child(_sprite)


func setup(p_owner_id: int, p_move: MoveData, p_direction: int, spawn_pos: Vector2) -> void:
	owner_id = p_owner_id
	move = p_move
	direction = 1 if p_direction >= 0 else -1
	speed = p_move.projectile_speed
	lifetime_ticks = p_move.projectile_lifetime_frames
	is_expired = false
	global_position = spawn_pos

	if owner_id == 1:
		collision_layer = CombatConstants.LAYER_P1_HITBOX
		collision_mask = CombatConstants.LAYER_P2_HURTBOX | CombatConstants.LAYER_P2_HITBOX
	else:
		collision_layer = CombatConstants.LAYER_P2_HITBOX
		collision_mask = CombatConstants.LAYER_P1_HURTBOX | CombatConstants.LAYER_P1_HITBOX

	var rect_shape: RectangleShape2D = _shape.shape as RectangleShape2D
	if rect_shape != null:
		rect_shape.size = p_move.projectile_size

	if p_move.projectile_texture != null:
		_sprite.texture = p_move.projectile_texture
		_sprite.flip_h = (direction == -1)
		_sprite.scale = Vector2(1.5, 1.5) if p_move.is_super_move else Vector2.ONE
		_sprite.modulate = (
			p_move.super_aura_color.lerp(Color.WHITE, 0.55)
			if p_move.is_super_move
			else Color.WHITE
		)
		_sprite.visible = true
		if _visual != null:
			_visual.visible = false
	elif _visual != null:
		_sprite.visible = false
		_visual.visible = true
		_visual.size = p_move.projectile_size
		_visual.position = -p_move.projectile_size * 0.5
		_visual.color = p_move.projectile_color


func step() -> void:
	if is_expired:
		return

	global_position.x += float(direction) * speed * CombatConstants.FIXED_DT
	lifetime_ticks -= 1

	var out_left: bool = global_position.x < CombatConstants.ARENA_LEFT - CombatConstants.PROJECTILE_DESPAWN_MARGIN
	var out_right: bool = global_position.x > CombatConstants.ARENA_RIGHT + CombatConstants.PROJECTILE_DESPAWN_MARGIN
	if lifetime_ticks <= 0 or out_left or out_right:
		is_expired = true


func mark_consumed() -> void:
	is_expired = true


func get_world_rect() -> Rect2:
	var rect_shape: RectangleShape2D = _shape.shape as RectangleShape2D
	var box_size: Vector2 = rect_shape.size if rect_shape != null else Vector2.ZERO
	return Rect2(_shape.global_position - box_size * 0.5, box_size)


func save_state() -> Dictionary:
	return {
		"owner_id": owner_id,
		"move": move,
		"direction": direction,
		"speed": speed,
		"lifetime_ticks": lifetime_ticks,
		"is_expired": is_expired,
		"global_position": global_position,
	}


func load_state(state: Dictionary) -> void:
	var saved_move: MoveData = state["move"] as MoveData
	var saved_owner: int = int(state["owner_id"])
	var saved_dir: int = int(state["direction"])
	var saved_pos: Vector2 = state["global_position"] as Vector2
	if saved_move != null:
		setup(saved_owner, saved_move, saved_dir, saved_pos)
	else:
		owner_id = saved_owner
		direction = saved_dir
		global_position = saved_pos
	speed = float(state["speed"])
	lifetime_ticks = int(state["lifetime_ticks"])
	is_expired = bool(state["is_expired"])
