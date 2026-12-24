class_name Hurtbox
extends Area2D
## Уязвимая область тела бойца, в которую могут попадать вражеские Hitbox.
##
## Меняет высоту при приседе (чтобы HIGH-удары пролетали над головой)
## и временно выключается во время нокдауна на земле.

var is_vulnerable: bool = true

@onready var _shape: CollisionShape2D = $HurtboxShape


func _ready() -> void:
	if _shape.shape == null:
		push_warning("Hurtbox: у HurtboxShape не задана форма — создаю RectangleShape2D автоматически.")
		_shape.shape = RectangleShape2D.new()
	else:
		# Клонируем ресурс, чтобы приседание P1 не уменьшило Hurtbox у P2.
		_shape.shape = _shape.shape.duplicate()


func setup(owner_player_id: int) -> void:
	collision_layer = (
		CombatConstants.LAYER_P1_HURTBOX
		if owner_player_id == 1
		else CombatConstants.LAYER_P2_HURTBOX
	)
	collision_mask = 0
	monitoring = false
	set_vulnerable(true)


func set_box_size(width: float, height: float) -> void:
	var rect_shape: RectangleShape2D = _shape.shape as RectangleShape2D
	if rect_shape != null:
		rect_shape.size = Vector2(width, height)
	_shape.position = Vector2(0.0, -height * 0.5)


func set_vulnerable(vulnerable: bool) -> void:
	is_vulnerable = vulnerable
	monitorable = vulnerable


func get_world_rect() -> Rect2:
	var rect_shape: RectangleShape2D = _shape.shape as RectangleShape2D
	var box_size: Vector2 = rect_shape.size if rect_shape != null else Vector2.ZERO
	return Rect2(_shape.global_position - box_size * 0.5, box_size)


func save_state() -> Dictionary:
	var rect_shape: RectangleShape2D = _shape.shape as RectangleShape2D
	var box_size: Vector2 = rect_shape.size if rect_shape != null else Vector2.ZERO
	return {
		"is_vulnerable": is_vulnerable,
		"box_size": box_size,
	}


func load_state(state: Dictionary) -> void:
	set_vulnerable(bool(state["is_vulnerable"]))
	var box_size: Vector2 = state["box_size"] as Vector2
	set_box_size(box_size.x, box_size.y)
