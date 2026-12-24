class_name DebugOverlay
extends CanvasLayer
## Временный отладочный HUD (вешается на DebugOverlay в TestArena).
## Нажми F1 во время игры, чтобы скрыть или показать отладочную панель.

var _last_event_text: String = "-"

@onready var _label: Label = $DebugLabel


func _ready() -> void:
	layer = 20
	# По умолчанию скрыт, чтобы видеть чистый KOF-экран; F1 включает панель и цветные хитбоксы.
	visible = false
	_label.position = Vector2(8.0, 44.0)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override(&"font_size", 8)
	_label.add_theme_color_override(&"font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_label.add_theme_constant_override(&"shadow_offset_x", 1)
	_label.add_theme_constant_override(&"shadow_offset_y", 1)

	CombatEvents.hit_landed.connect(_on_hit_landed)
	CombatEvents.hit_blocked.connect(_on_hit_blocked)
	CombatEvents.projectiles_clashed.connect(_on_projectiles_clashed)
	CombatEvents.super_activated.connect(_on_super_activated)
	CombatEvents.fatality_triggered.connect(_on_fatality_triggered)


func _unhandled_input(event: InputEvent) -> void:
	# F1 — чисто косметический переключатель UI-панели (не влияет на бой!).
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.physical_keycode == KEY_F1:
			visible = not visible
			CombatEvents.debug_toggled.emit(visible)


func update_info(
	tick: int,
	hitstop_frames: int,
	phase: CombatConstants.MatchPhase,
	p1: Fighter,
	p1_input: InputFrame,
	p2: Fighter,
	p2_input: InputFrame,
	state_hash: int = 0
) -> void:
	if not visible:
		return

	var phase_name: String = CombatConstants.MatchPhase.keys()[phase]
	var dist: float = absf(p2.global_position.x - p1.global_position.x)
	var header: String = "[F1] %s | T:%d STOP:%d DIST:%3.0f | H:%08X | %s" % [
		phase_name, tick, hitstop_frames, dist, state_hash & 0xFFFFFFFF, _last_event_text
	]
	_label.text = "%s\n%s\n%s\nBUF1: %s\nBUF2: %s" % [
		header,
		_format_fighter("P1", p1, p1_input),
		_format_fighter("P2", p2, p2_input),
		p1.input_buffer.format_history(),
		p2.input_buffer.format_history(),
	]


func _format_fighter(tag: String, fighter: Fighter, input: InputFrame) -> String:
	var state_text: String = String(fighter.get_current_state_id())
	var move_id: StringName = fighter.get_active_move_id()
	if move_id != &"":
		state_text = "%s(%s)" % [state_text, String(move_id)]

	var facing_str: String = "->" if fighter.facing_dir == 1 else "<-"
	var inv_str: String = " INV" if fighter.invincible_frames > 0 else ""
	return "%s HP:%4d MP:%4d | %-18s f:%-2d %s%s | [%s]" % [
		tag,
		fighter.current_hp,
		fighter.super_meter,
		state_text,
		fighter.get_state_frame(),
		facing_str,
		inv_str,
		input.format_debug(),
	]


func _on_hit_landed(hit_info: HitInfo) -> void:
	if CombatEvents.is_resimulating or hit_info.move == null:
		return
	_last_event_text = "P%d %s [%s] -> HIT -%d" % [
		hit_info.attacker_id,
		hit_info.move.display_name,
		hit_info.move.get_hit_level_short(),
		hit_info.damage_dealt,
	]


func _on_hit_blocked(hit_info: HitInfo) -> void:
	if CombatEvents.is_resimulating or hit_info.move == null:
		return
	_last_event_text = "P%d %s [%s] -> BLOCK -%d" % [
		hit_info.attacker_id,
		hit_info.move.display_name,
		hit_info.move.get_hit_level_short(),
		hit_info.damage_dealt,
	]


func _on_projectiles_clashed(_contact_point: Vector2) -> void:
	if CombatEvents.is_resimulating:
		return
	_last_event_text = "PROJECTILE CLASH!"


func _on_super_activated(player_id: int, move: MoveData, _origin_pos: Vector2) -> void:
	if CombatEvents.is_resimulating or move == null:
		return
	_last_event_text = "P%d OVERDRIVE: %s" % [player_id, move.display_name]


func _on_fatality_triggered(attacker_id: int, fatality_data: FatalityData) -> void:
	if CombatEvents.is_resimulating or fatality_data == null:
		return
	_last_event_text = "P%d FATALITY: %s" % [attacker_id, fatality_data.display_name]
