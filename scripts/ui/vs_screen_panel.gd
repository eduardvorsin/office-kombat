class_name VsScreenPanel
extends Control
## Аркадная заставка «P1 ⚡ VS ⚡ P2» перед первым раундом матча (Шаг 9.2).
##
## Чистая презентация: живет в GameFlowOverlay ДО старта матча, анимируется в _process(delta)
## и ничего не знает о бое.

signal finished()

const DURATION: float = 2.8
const SLIDE_TIME: float = 0.38
const SLAM_TIME: float = 0.42
const SLAM_GROW_TIME: float = 0.16
const OUTRO_TIME: float = 0.3
const MIN_SKIP_TIME: float = 0.6

const PORTRAIT_SIZE: float = 140.0
const COLUMN_WIDTH: float = 170.0
const COLUMN_Y: float = 36.0
const P1_COLUMN_X: float = 14.0
const P2_COLUMN_X: float = 480.0 - 14.0 - COLUMN_WIDTH
const VS_RECT: Rect2 = Rect2(185.0, 86.0, 110.0, 64.0)

var _time: float = -1.0
var _skippable: bool = true
var _slammed: bool = false
var _flash: float = 0.0
var _shake: float = 0.0

var _last_p1_data: FighterData = null
var _last_p2_data: FighterData = null
var _last_p1_tag: String = "1P"
var _last_p2_tag: String = "2P"

var _stage: Control
var _decor: VsDecor
var _p1_column: VBoxContainer
var _p2_column: VBoxContainer
var _p1_portrait: ArcadePortrait
var _p2_portrait: ArcadePortrait
var _p1_name: Label
var _p2_name: Label
var _p1_chip_holder: HBoxContainer
var _p2_chip_holder: HBoxContainer
var _p1_info: Label
var _p2_info: Label
var _vs_label: Label
var _subtitle_label: Label
var _ready_label: Label
var _skip_label: Label
var _flash_rect: ColorRect
var _fade_rect: ColorRect


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	_build_ui()
	CombatEvents.language_changed.connect(_on_language_changed)


## Запускает ролик. skippable = false в онлайне: оба игрока должны стартовать матч одновременно.
func open_vs(p1_data: FighterData, p2_data: FighterData, p1_tag: String, p2_tag: String, subtitle: String, skippable: bool) -> void:
	_last_p1_data = p1_data
	_last_p2_data = p2_data
	_last_p1_tag = p1_tag
	_last_p2_tag = p2_tag
	_fill_side(true, p1_data, p1_tag)
	_fill_side(false, p2_data, p2_tag)
	_subtitle_label.text = subtitle
	_refresh_static_texts()
	_skippable = skippable
	_skip_label.visible = skippable
	_time = 0.0
	_slammed = false
	_flash = 0.0
	_shake = 0.0
	_vs_label.visible = false
	_decor.bolt_strength = 0.0
	_fade_rect.color.a = 0.0
	_flash_rect.color.a = 0.0
	visible = true
	_apply_animation()
	CombatEvents.ui_sfx_requested.emit(&"super_flash")


func _process(delta: float) -> void:
	if not visible or _time < 0.0:
		return
	_time += delta
	if not _slammed and _time >= SLAM_TIME:
		_slammed = true
		_flash = 1.0
		_shake = 1.0
		CombatEvents.ui_sfx_requested.emit(&"clash")
	_flash = maxf(_flash - delta * 3.2, 0.0)
	_shake = maxf(_shake - delta * 4.0, 0.0)
	_apply_animation()
	if _time >= DURATION:
		_finish()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _time < 0.0:
		return
	if event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if key.pressed and not key.echo:
			match key.physical_keycode:
				KEY_F, KEY_G, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_KP_4, KEY_KP_5:
					_try_skip()
		get_viewport().set_input_as_handled()


func _try_skip() -> void:
	if not _skippable or _time < MIN_SKIP_TIME:
		return
	if not _slammed:
		_slammed = true
	_time = maxf(_time, DURATION - OUTRO_TIME)


func _finish() -> void:
	_time = -1.0
	visible = false
	finished.emit()


func _apply_animation() -> void:
	var slide: float = _ease_out_cubic(clampf(_time / SLIDE_TIME, 0.0, 1.0))
	_p1_column.position = Vector2(lerpf(-COLUMN_WIDTH - 20.0, P1_COLUMN_X, slide), COLUMN_Y)
	_p2_column.position = Vector2(lerpf(500.0, P2_COLUMN_X, slide), COLUMN_Y)

	if _time >= SLAM_TIME:
		var grow: float = _ease_out_cubic(clampf((_time - SLAM_TIME) / SLAM_GROW_TIME, 0.0, 1.0))
		var s: float = lerpf(3.2, 1.0, grow)
		_vs_label.visible = true
		_vs_label.scale = Vector2(s, s)
		_vs_label.modulate.a = grow
		_ready_label.modulate.a = clampf((_time - SLAM_TIME - 0.3) / 0.3, 0.0, 1.0)
		var crackle: float = 1.0 if fmod(_time * 7.0, 1.0) < 0.35 else 0.25
		_decor.bolt_strength = maxf(_flash, crackle * 0.8)
		_decor.bolt_seed = int(_time * 14.0)
	else:
		_ready_label.modulate.a = 0.0

	_stage.position = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 4.0 * _shake
	_flash_rect.color.a = _flash * 0.85
	var outro_start: float = DURATION - OUTRO_TIME
	_fade_rect.color.a = clampf((_time - outro_start) / OUTRO_TIME, 0.0, 1.0)
	_decor.queue_redraw()


static func _ease_out_cubic(t: float) -> float:
	return 1.0 - pow(1.0 - t, 3.0)


func _on_language_changed(_lang: StringName) -> void:
	_refresh_static_texts()
	if _last_p1_data != null or _last_p2_data != null:
		_fill_side(true, _last_p1_data, _last_p1_tag)
		_fill_side(false, _last_p2_data, _last_p2_tag)


func _refresh_static_texts() -> void:
	if _ready_label != null:
		_ready_label.text = Loc.tr_pair("ROUND 1   •   GET READY!", "РАУНД 1   •   ПРИГОТОВИТЬСЯ!")
		ArcadeStyle.sync_text_gradient(_ready_label)
	if _skip_label != null:
		_skip_label.text = Loc.tr_pair("F / ENTER / CLICK — SKIP", "F / ENTER / КЛИК — ПРОПУСК")


func _fill_side(is_p1: bool, data: FighterData, tag: String) -> void:
	var portrait: ArcadePortrait = _p1_portrait if is_p1 else _p2_portrait
	var name_lbl: Label = _p1_name if is_p1 else _p2_name
	var chip_holder: HBoxContainer = _p1_chip_holder if is_p1 else _p2_chip_holder
	var info: Label = _p1_info if is_p1 else _p2_info
	var accent: Color = ArcadeStyle.P1_ACCENT if is_p1 else ArcadeStyle.P2_ACCENT

	portrait.texture = data.portrait if data != null else null
	name_lbl.text = Loc.fighter_name(data) if data != null else "???"
	for child: Node in chip_holder.get_children():
		chip_holder.remove_child(child)
		child.queue_free()
	chip_holder.add_child(ArcadeStyle.make_chip(Loc.role_tag(tag), accent.darkened(0.25), 8))

	var info_parts: PackedStringArray = PackedStringArray()
	if data != null:
		info_parts.append(Loc.tr_pair("HP %d", "ХП %d") % data.max_hp)
		if not data.special_moves.is_empty() and data.special_moves[0] != null:
			info_parts.append("★ " + Loc.move_name(data.special_moves[0]))
	info.text = "   •   ".join(info_parts)


# =====================================================================
#  ПОСТРОЕНИЕ
# =====================================================================

func _build_ui() -> void:
	var backdrop: CyberGridBackdrop = CyberGridBackdrop.new()
	backdrop.opacity = 1.0
	add_child(backdrop)
	backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			_try_skip()
	)

	_stage = Control.new()
	_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)

	_decor = VsDecor.new()
	_decor.set_anchors_preset(Control.PRESET_FULL_RECT)
	_decor.vs_center = VS_RECT.get_center()
	_stage.add_child(_decor)

	_p1_column = _build_column(true)
	_p2_column = _build_column(false)

	_vs_label = ArcadeStyle.make_label("VS", 44, Color.WHITE, 6)
	_vs_label.position = VS_RECT.position
	_vs_label.size = VS_RECT.size
	_vs_label.pivot_offset = VS_RECT.size * 0.5
	_vs_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vs_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_vs_label.add_theme_constant_override(&"shadow_offset_x", 3)
	_vs_label.add_theme_constant_override(&"shadow_offset_y", 3)
	_stage.add_child(_vs_label)
	ArcadeStyle.apply_text_gradient(_vs_label, Color("#fff4c0"), Color("#ff7a1a"), Color("#a80f0c"))

	_subtitle_label = ArcadeStyle.make_label("", 9, ArcadeStyle.NEON_CYAN, 2)
	_subtitle_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_subtitle_label.offset_top = 10.0
	_subtitle_label.offset_bottom = 26.0
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_subtitle_label)

	var band: Panel = Panel.new()
	band.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	band.offset_top = -40.0
	band.offset_bottom = -16.0
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var band_style: StyleBoxFlat = StyleBoxFlat.new()
	band_style.bg_color = Color(ArcadeStyle.NAVY_DEEP, 0.75)
	band_style.border_color = Color(ArcadeStyle.GOLD, 0.85)
	band_style.border_width_top = 1
	band_style.border_width_bottom = 1
	band.add_theme_stylebox_override(&"panel", band_style)
	add_child(band)

	_ready_label = ArcadeStyle.make_label("", 13, Color.WHITE, 3)
	_ready_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ready_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ready_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	band.add_child(_ready_label)
	ArcadeStyle.apply_text_gradient(_ready_label)

	_skip_label = ArcadeStyle.make_label("", 6, ArcadeStyle.TEXT_DIM, 1)
	_skip_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_skip_label.offset_top = -13.0
	_skip_label.offset_bottom = -3.0
	_skip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_skip_label)

	_refresh_static_texts()

	_flash_rect = _make_overlay(Color(1.0, 1.0, 1.0, 0.0))
	_fade_rect = _make_overlay(Color(0.0, 0.0, 0.0, 0.0))


func _build_column(is_p1: bool) -> VBoxContainer:
	var accent: Color = ArcadeStyle.P1_ACCENT if is_p1 else ArcadeStyle.P2_ACCENT
	var column: VBoxContainer = VBoxContainer.new()
	column.size = Vector2(COLUMN_WIDTH, 200.0)
	column.add_theme_constant_override(&"separation", 3)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(column)

	var portrait: ArcadePortrait = ArcadePortrait.new()
	portrait.custom_minimum_size = Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE)
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	portrait.mirrored = not is_p1
	portrait.accent = accent
	portrait.cut = 24.0
	portrait.glow_color = Color(accent, 0.45)
	column.add_child(portrait)

	var name_row: HBoxContainer = HBoxContainer.new()
	name_row.alignment = BoxContainer.ALIGNMENT_CENTER
	name_row.add_theme_constant_override(&"separation", 5)
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(name_row)

	var chip_holder: HBoxContainer = HBoxContainer.new()
	chip_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_lbl: Label = ArcadeStyle.make_label("", 20, Color.WHITE, 4)
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if is_p1:
		name_row.add_child(chip_holder)
		name_row.add_child(name_lbl)
	else:
		name_row.add_child(name_lbl)
		name_row.add_child(chip_holder)
	ArcadeStyle.apply_text_gradient(name_lbl)

	var info: Label = ArcadeStyle.make_label("", 7, accent.lightened(0.4), 2)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(info)

	if is_p1:
		_p1_portrait = portrait
		_p1_name = name_lbl
		_p1_chip_holder = chip_holder
		_p1_info = info
	else:
		_p2_portrait = portrait
		_p2_name = name_lbl
		_p2_chip_holder = chip_holder
		_p2_info = info
	return column


func _make_overlay(color: Color) -> ColorRect:
	var rect: ColorRect = ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	return rect


class VsDecor:
	extends Control

	var vs_center: Vector2 = Vector2(240.0, 118.0)
	var bolt_strength: float = 0.0
	var bolt_seed: int = 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var top_x: float = w * 0.5 + 26.0
		var bottom_x: float = w * 0.5 - 26.0
		var left_half: PackedVector2Array = PackedVector2Array([Vector2(0.0, 0.0), Vector2(top_x, 0.0), Vector2(bottom_x, h), Vector2(0.0, h)])
		var right_half: PackedVector2Array = PackedVector2Array([Vector2(top_x, 0.0), Vector2(w, 0.0), Vector2(w, h), Vector2(bottom_x, h)])
		draw_polygon(left_half, PackedColorArray([
			Color(ArcadeStyle.P1_ACCENT, 0.05), Color(ArcadeStyle.P1_ACCENT, 0.28),
			Color(ArcadeStyle.P1_ACCENT, 0.28), Color(ArcadeStyle.P1_ACCENT, 0.05),
		]))
		draw_polygon(right_half, PackedColorArray([
			Color(ArcadeStyle.P2_ACCENT, 0.28), Color(ArcadeStyle.P2_ACCENT, 0.05),
			Color(ArcadeStyle.P2_ACCENT, 0.05), Color(ArcadeStyle.P2_ACCENT, 0.28),
		]))
		var seam: PackedVector2Array = PackedVector2Array([
			Vector2(top_x - 1.5, 0.0), Vector2(top_x + 1.5, 0.0), Vector2(bottom_x + 1.5, h), Vector2(bottom_x - 1.5, h),
		])
		draw_colored_polygon(seam, Color(ArcadeStyle.GOLD_LIGHT, 0.55 + 0.45 * bolt_strength))

		if bolt_strength <= 0.01:
			return
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = bolt_seed
		for side: float in [-1.0, 1.0]:
			var pts: PackedVector2Array = PackedVector2Array()
			var steps: int = 9
			for i: int in range(steps + 1):
				var t: float = float(i) / float(steps)
				var base_x: float = lerpf(top_x, bottom_x, t) + side * 30.0
				pts.append(Vector2(base_x + rng.randf_range(-10.0, 10.0), t * h))
			draw_polyline(pts, Color(ArcadeStyle.NEON_CYAN, 0.35 * bolt_strength), 4.0)
			draw_polyline(pts, Color(1.0, 1.0, 1.0, 0.9 * bolt_strength), 1.2)

		for side: float in [-1.0, 1.0]:
			_draw_bolt_icon(vs_center + Vector2(side * 52.0, 0.0), 26.0, side < 0.0)

	func _draw_bolt_icon(center: Vector2, height: float, flip: bool) -> void:
		var shape: Array[Vector2] = [
			Vector2(0.15, -0.5), Vector2(-0.3, 0.06), Vector2(-0.02, 0.06),
			Vector2(-0.18, 0.5), Vector2(0.32, -0.12), Vector2(0.04, -0.12), Vector2(0.22, -0.5),
		]
		var pts: PackedVector2Array = PackedVector2Array()
		for p: Vector2 in shape:
			pts.append(center + Vector2(-p.x if flip else p.x, p.y) * height)
		var outline: PackedVector2Array = ArcadeStyle.inflate(pts, 1.2)
		if outline.size() >= 3:
			draw_colored_polygon(outline, ArcadeStyle.INK)
		ArcadeStyle.fill_gradient(self, pts, ArcadeStyle.GOLD_LIGHT, ArcadeStyle.GOLD_DEEP, center.y - height * 0.5, center.y + height * 0.5)
