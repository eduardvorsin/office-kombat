class_name CharacterSelectPanel
extends Control
## Экран выбора персонажей в стиле KOF 2002 UM (для всех 5 бойцов ростера).
##
## Особенности:
## - Симметричные карточки предпросмотра P1 и P2 с внутренними отступами 10/8 px и нишей под спрайт.
## - Живой «дышащий» предпросмотр спрайтов (кадры 0 и 1 спрайтшита 4x4) + переключение палитры.
## - Полная поддержка переключения языка EN / RU.

signal selection_confirmed(session: GameSession)
signal back_requested()

const FIGHTER_SHADER_PATH: String = "res://resources/shaders/fighter_visual.gdshader"
const CELL_WIDTH: float = 320.0
const CELL_HEIGHT: float = 256.0
const LAUNCH_DELAY_SEC: float = 0.45

var _roster: Array[FighterData] = []
var _mode: GameSession.GameMode = GameSession.GameMode.VERSUS_CPU
var _ai_difficulty: GameSession.AIDifficulty = GameSession.AIDifficulty.MEDIUM

var _p1_index: int = 0
var _p2_index: int = 1
var _p1_locked: bool = false
var _p2_locked: bool = false
var _p1_alt_color: bool = false
var _p2_alt_color: bool = false

var _anim_timer: float = 0.0
var _anim_frame: int = 0
var _launch_timer: float = -1.0

var _back_btn: Button
var _header_label: Label
var _status_label: Label
var _difficulty_btn: Button
var _footer_label: Label
var _portrait_cards: Array[PanelContainer] = []
var _portrait_tag_labels: Array[Label] = []
var _portrait_name_labels: Array[Label] = []

var _p1_atlas: AtlasTexture = AtlasTexture.new()
var _p2_atlas: AtlasTexture = AtlasTexture.new()
var _p1_preview_mat: ShaderMaterial = null
var _p2_preview_mat: ShaderMaterial = null
var _p1_name_label: Label
var _p2_name_label: Label
var _p1_stats_label: Label
var _p2_stats_label: Label
var _p1_move_labels: Array[Label] = []
var _p2_move_labels: Array[Label] = []
var _p1_color_btn: Button
var _p2_color_btn: Button
var _p1_lock_label: Label
var _p2_lock_label: Label
var _cards_row: HBoxContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	_init_preview_shaders()
	_build_ui()
	CombatEvents.language_changed.connect(_on_language_changed)


func open_select(roster: Array[FighterData], mode: GameSession.GameMode) -> void:
	_roster = roster
	_mode = mode
	_p1_index = clampi(_p1_index, 0, maxi(_roster.size() - 1, 0))
	_p2_index = clampi(_p2_index, 0, maxi(_roster.size() - 1, 0))
	if _roster.size() > 1 and _p1_index == _p2_index:
		_p2_index = (_p1_index + 1) % _roster.size()

	_p1_locked = false
	_p2_locked = false
	_launch_timer = -1.0
	visible = true

	_rebuild_portrait_cards()
	_refresh_static_texts()
	_refresh_all()


func _process(delta: float) -> void:
	if not visible:
		return

	_anim_timer += delta
	if _anim_timer >= 0.32:
		_anim_timer = 0.0
		_anim_frame = 1 - _anim_frame
		_update_atlas_regions()

	if _launch_timer >= 0.0:
		_launch_timer -= delta
		if _launch_timer <= 0.0:
			_launch_timer = -1.0
			_emit_confirmed_session()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _roster.is_empty() or _launch_timer >= 0.0:
		return
	if not (event is InputEventKey):
		return

	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo:
		return

	var code: Key = key.physical_keycode

	if code == KEY_ESCAPE:
		if _p2_locked:
			_p2_locked = false
			CombatEvents.ui_sfx_requested.emit(&"ui_back")
			_refresh_all()
		elif _p1_locked:
			_p1_locked = false
			CombatEvents.ui_sfx_requested.emit(&"ui_back")
			_refresh_all()
		else:
			CombatEvents.ui_sfx_requested.emit(&"ui_back")
			back_requested.emit()
		get_viewport().set_input_as_handled()
		return

	if _mode == GameSession.GameMode.VERSUS_CPU:
		if code == KEY_W or code == KEY_UP:
			_cycle_difficulty(1)
			get_viewport().set_input_as_handled()
			return
		if code == KEY_S or code == KEY_DOWN:
			_cycle_difficulty(-1)
			get_viewport().set_input_as_handled()
			return

	if not _p1_locked:
		if code == KEY_A:
			_move_cursor(1, -1)
			get_viewport().set_input_as_handled()
			return
		if code == KEY_D:
			_move_cursor(1, 1)
			get_viewport().set_input_as_handled()
			return
		if code == KEY_SPACE:
			_toggle_palette(1)
			get_viewport().set_input_as_handled()
			return
		if code == KEY_F or code == KEY_ENTER or code == KEY_KP_ENTER:
			_lock_player(1)
			get_viewport().set_input_as_handled()
			return
		if code == KEY_G:
			CombatEvents.ui_sfx_requested.emit(&"ui_back")
			back_requested.emit()
			get_viewport().set_input_as_handled()
			return
	elif not _p2_locked:
		if code == KEY_A:
			_move_cursor(2, -1)
			get_viewport().set_input_as_handled()
			return
		if code == KEY_D:
			_move_cursor(2, 1)
			get_viewport().set_input_as_handled()
			return
		if code == KEY_SPACE:
			_toggle_palette(2)
			get_viewport().set_input_as_handled()
			return
		if code == KEY_F or code == KEY_ENTER or code == KEY_KP_ENTER:
			_lock_player(2)
			get_viewport().set_input_as_handled()
			return
		if code == KEY_G:
			_p1_locked = false
			CombatEvents.ui_sfx_requested.emit(&"ui_back")
			_refresh_all()
			get_viewport().set_input_as_handled()
			return

	if not _p2_locked:
		if code == KEY_LEFT:
			_move_cursor(2, -1)
			get_viewport().set_input_as_handled()
		elif code == KEY_RIGHT:
			_move_cursor(2, 1)
			get_viewport().set_input_as_handled()
		elif code == KEY_KP_0 or code == KEY_SHIFT:
			_toggle_palette(2)
			get_viewport().set_input_as_handled()
		elif code == KEY_KP_4:
			_lock_player(2)
			get_viewport().set_input_as_handled()
	elif code == KEY_KP_5:
		_p2_locked = false
		CombatEvents.ui_sfx_requested.emit(&"ui_back")
		_refresh_all()
		get_viewport().set_input_as_handled()


func _move_cursor(slot: int, delta_idx: int) -> void:
	var n: int = _roster.size()
	if n == 0:
		return
	if slot == 1:
		_p1_index = (_p1_index + delta_idx + n) % n
	else:
		_p2_index = (_p2_index + delta_idx + n) % n
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	_refresh_all()


func _toggle_palette(slot: int) -> void:
	if slot == 1:
		_p1_alt_color = not _p1_alt_color
	else:
		_p2_alt_color = not _p2_alt_color
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	_refresh_all()


func _lock_player(slot: int) -> void:
	if slot == 1:
		_p1_locked = true
	else:
		_p2_locked = true
	CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
	if _p1_locked and _p2_locked:
		_launch_timer = LAUNCH_DELAY_SEC
	_refresh_all()


func _on_card_clicked(idx: int) -> void:
	if _launch_timer >= 0.0:
		return
	if not _p1_locked:
		_p1_index = idx
		_lock_player(1)
	elif not _p2_locked:
		_p2_index = idx
		_lock_player(2)


func _emit_confirmed_session() -> void:
	if _roster.is_empty():
		return
	var session: GameSession = GameSession.new()
	session.mode = _mode
	session.ai_difficulty = _ai_difficulty
	session.p1_fighter = _roster[_p1_index]
	session.p2_fighter = _roster[_p2_index]
	session.p1_use_alt_palette = _p1_alt_color
	session.p2_use_alt_palette = _p2_alt_color
	selection_confirmed.emit(session)


func _cycle_difficulty(step: int) -> void:
	var count: int = GameSession.AIDifficulty.size()
	_ai_difficulty = ((int(_ai_difficulty) + step + count) % count) as GameSession.AIDifficulty
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	_refresh_all()


func _init_preview_shaders() -> void:
	if not ResourceLoader.exists(FIGHTER_SHADER_PATH):
		return
	var shader: Shader = load(FIGHTER_SHADER_PATH) as Shader
	if shader == null:
		return
	_p1_preview_mat = ShaderMaterial.new()
	_p1_preview_mat.shader = shader
	_p2_preview_mat = ShaderMaterial.new()
	_p2_preview_mat.shader = shader


func _on_language_changed(_lang: StringName) -> void:
	_refresh_static_texts()
	if not _roster.is_empty():
		for i: int in range(mini(_portrait_name_labels.size(), _roster.size())):
			_portrait_name_labels[i].text = Loc.fighter_name(_roster[i])
		_refresh_all()


func _refresh_static_texts() -> void:
	if _back_btn != null:
		_back_btn.text = Loc.tr_pair("< BACK", "< НАЗАД")


func _build_ui() -> void:
	add_child(CyberGridBackdrop.new())

	_back_btn = Button.new()
	_back_btn.text = Loc.tr_pair("< BACK", "< НАЗАД")
	ArcadeStyle.style_button(_back_btn, false, 8, 0.22)
	_back_btn.mouse_entered.connect(func() -> void: ArcadeStyle.style_button(_back_btn, true, 8, 0.22))
	_back_btn.mouse_exited.connect(func() -> void: ArcadeStyle.style_button(_back_btn, false, 8, 0.22))
	_back_btn.pressed.connect(func() -> void:
		CombatEvents.ui_sfx_requested.emit(&"ui_back")
		back_requested.emit()
	)
	add_child(_back_btn)
	_back_btn.position = Vector2(12.0, 5.0)
	_back_btn.size = Vector2(60.0, 16.0)

	_header_label = Label.new()
	_header_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_header_label.offset_left = 76.0
	_header_label.offset_right = -76.0
	_header_label.offset_top = 4.0
	_header_label.offset_bottom = 23.0
	_header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_header_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ArcadeStyle.style_label(_header_label, 12, Color.WHITE, 3)
	add_child(_header_label)
	ArcadeStyle.apply_text_gradient(_header_label)

	# Карточки предпросмотра P1 (слева) и P2 (справа) — строго симметричны вокруг X = 240.
	add_child(_build_preview_card(1, Vector2(12.0, 26.0)))
	add_child(_build_preview_card(2, Vector2(274.0, 26.0)))

	# Центральная колонка: сложность CPU, эмблема VS и статус.
	_difficulty_btn = Button.new()
	_difficulty_btn.focus_mode = Control.FOCUS_NONE
	_difficulty_btn.pressed.connect(func() -> void: _cycle_difficulty(1))
	add_child(_difficulty_btn)
	_difficulty_btn.position = Vector2(210.0, 28.0)
	_difficulty_btn.size = Vector2(60.0, 34.0)

	var vs_label: Label = Label.new()
	vs_label.text = "VS"
	vs_label.position = Vector2(210.0, 70.0)
	vs_label.size = Vector2(60.0, 32.0)
	vs_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vs_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ArcadeStyle.style_label(vs_label, 22, Color.WHITE, 4)
	vs_label.add_theme_constant_override(&"shadow_offset_x", 2)
	vs_label.add_theme_constant_override(&"shadow_offset_y", 2)
	add_child(vs_label)
	ArcadeStyle.apply_text_gradient(vs_label, Color("#ffe0b0"), Color("#ff5a24"), Color("#a3100c"))

	_status_label = Label.new()
	_status_label.position = Vector2(206.0, 106.0)
	_status_label.size = Vector2(68.0, 38.0)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ArcadeStyle.style_label(_status_label, 8, Color(0.95, 0.92, 0.65, 1.0), 1)
	add_child(_status_label)

	# Нижняя галерея из 5 портретов.
	_cards_row = HBoxContainer.new()
	_cards_row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_cards_row.offset_top = -88.0
	_cards_row.offset_bottom = -22.0
	_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_row.add_theme_constant_override(&"separation", 8)
	add_child(_cards_row)

	_footer_label = Label.new()
	_footer_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_footer_label.offset_left = 10.0
	_footer_label.offset_right = -10.0
	_footer_label.offset_top = -17.0
	_footer_label.offset_bottom = -3.0
	_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ArcadeStyle.style_label(_footer_label, 7, Color(0.75, 0.8, 0.9, 0.85), 1)
	add_child(_footer_label)


func _build_preview_card(slot: int, pos: Vector2) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.position = pos
	panel.size = Vector2(194.0, 148.0)

	var accent: Color = ArcadeStyle.P1_ACCENT if slot == 1 else ArcadeStyle.P2_ACCENT
	var st: StyleBoxFlat = ArcadeStyle.make_panel_box(accent)
	st.content_margin_left = 10.0
	st.content_margin_right = 10.0
	st.content_margin_top = 8.0
	st.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override(&"panel", st)

	var root_box: VBoxContainer = VBoxContainer.new()
	root_box.add_theme_constant_override(&"separation", 6)
	root_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(root_box)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_row.add_theme_constant_override(&"separation", 6)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_box.add_child(top_row)

	var sprite_frame: PanelContainer = PanelContainer.new()
	sprite_frame.custom_minimum_size = Vector2(68.0, 104.0)
	sprite_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sprite_box: StyleBoxFlat = StyleBoxFlat.new()
	sprite_box.bg_color = Color(ArcadeStyle.NAVY_DEEP, 0.55)
	sprite_box.border_color = Color(accent, 0.28)
	sprite_box.set_border_width_all(1)
	sprite_box.set_content_margin_all(3.0)
	sprite_frame.add_theme_stylebox_override(&"panel", sprite_box)

	var sprite_rect: TextureRect = TextureRect.new()
	sprite_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sprite_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sprite_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite_rect.texture = _p1_atlas if slot == 1 else _p2_atlas
	sprite_rect.flip_h = (slot == 2)
	sprite_rect.material = _p1_preview_mat if slot == 1 else _p2_preview_mat
	sprite_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sprite_frame.add_child(sprite_rect)

	var info_box: VBoxContainer = VBoxContainer.new()
	info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.alignment = BoxContainer.ALIGNMENT_CENTER
	info_box.add_theme_constant_override(&"separation", 2)
	info_box.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var name_color: Color = Color(0.5, 0.84, 1.0, 1.0) if slot == 1 else Color(1.0, 0.55, 0.66, 1.0)
	var name_lbl: Label = ArcadeStyle.make_label("", 10, name_color, 2)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info_box.add_child(name_lbl)

	var stats_lbl: Label = ArcadeStyle.make_label("", 7, Color(0.9, 0.92, 0.96, 0.95), 1)
	stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats_lbl.clip_text = true
	stats_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info_box.add_child(stats_lbl)

	var divider: ColorRect = ColorRect.new()
	divider.custom_minimum_size = Vector2(0.0, 1.0)
	divider.color = Color(accent, 0.35)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_box.add_child(divider)

	var move_labels: Array[Label] = []
	for m_idx: int in range(3):
		var m_color: Color = Color(1.0, 0.64, 0.56, 0.95) if m_idx == 2 else Color(0.86, 0.94, 1.0, 0.95)
		var m_size: int = 6 if m_idx == 2 else 7
		var m_lbl: Label = ArcadeStyle.make_label("", m_size, m_color, 1)
		m_lbl.custom_minimum_size = Vector2(0.0, 10.0)
		m_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		m_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		m_lbl.clip_text = true
		m_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		info_box.add_child(m_lbl)
		move_labels.append(m_lbl)

	if slot == 1:
		top_row.add_child(sprite_frame)
		top_row.add_child(info_box)
	else:
		top_row.add_child(info_box)
		top_row.add_child(sprite_frame)

	var footer_row: HBoxContainer = HBoxContainer.new()
	footer_row.custom_minimum_size = Vector2(0.0, 18.0)
	footer_row.alignment = BoxContainer.ALIGNMENT_CENTER
	footer_row.add_theme_constant_override(&"separation", 6)
	root_box.add_child(footer_row)

	var color_btn: Button = Button.new()
	color_btn.custom_minimum_size = Vector2(104.0, 17.0)
	ArcadeStyle.style_button(color_btn, false, 6, 0.20)
	color_btn.mouse_entered.connect(func() -> void: ArcadeStyle.style_button(color_btn, true, 6, 0.20))
	color_btn.mouse_exited.connect(func() -> void: ArcadeStyle.style_button(color_btn, false, 6, 0.20))
	color_btn.pressed.connect(func() -> void: _toggle_palette(slot))

	var lock_lbl: Label = ArcadeStyle.make_label("", 7, Color(0.95, 0.85, 0.35, 0.9), 1)
	lock_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lock_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lock_lbl.clip_text = true

	if slot == 1:
		footer_row.add_child(color_btn)
		footer_row.add_child(lock_lbl)
		_p1_name_label = name_lbl
		_p1_stats_label = stats_lbl
		_p1_move_labels = move_labels
		_p1_color_btn = color_btn
		_p1_lock_label = lock_lbl
	else:
		footer_row.add_child(lock_lbl)
		footer_row.add_child(color_btn)
		_p2_name_label = name_lbl
		_p2_stats_label = stats_lbl
		_p2_move_labels = move_labels
		_p2_color_btn = color_btn
		_p2_lock_label = lock_lbl

	return panel


func _rebuild_portrait_cards() -> void:
	for child: Node in _cards_row.get_children():
		child.queue_free()
	_portrait_cards.clear()
	_portrait_tag_labels.clear()
	_portrait_name_labels.clear()

	for i: int in range(_roster.size()):
		var data: FighterData = _roster[i]
		var card: PanelContainer = PanelContainer.new()
		card.custom_minimum_size = Vector2(64.0, 64.0)
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		var idx: int = i
		card.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton:
				var mb: InputEventMouseButton = ev as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
					_on_card_clicked(idx)
		)

		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.add_theme_constant_override(&"separation", 1)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(vbox)

		var tag_lbl: Label = ArcadeStyle.make_label(" ", 7, ArcadeStyle.TEXT_MAIN, 1)
		tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(tag_lbl)

		var tex: TextureRect = TextureRect.new()
		tex.texture = data.portrait
		tex.custom_minimum_size = Vector2(36.0, 36.0)
		tex.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(tex)

		var nm: Label = ArcadeStyle.make_label(Loc.fighter_name(data), 7, ArcadeStyle.TEXT_MAIN, 1)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.clip_text = true
		vbox.add_child(nm)

		_cards_row.add_child(card)
		_portrait_cards.append(card)
		_portrait_tag_labels.append(tag_lbl)
		_portrait_name_labels.append(nm)


func _refresh_all() -> void:
	if _roster.is_empty():
		return

	var mode_str: String = Loc.mode_title(_mode)
	var p2_short_tag: String = "P2"
	match _mode:
		GameSession.GameMode.VERSUS_CPU:
			mode_str = "%s  •  %s" % [Loc.tr_pair("1P VS CPU", "1P ПРОТИВ ИИ"), Loc.difficulty_title(_ai_difficulty)]
			p2_short_tag = Loc.role_tag("CPU")
		GameSession.GameMode.TRAINING:
			p2_short_tag = Loc.role_tag("DMY")
		_:
			p2_short_tag = "P2"

	_header_label.text = "%s   •   %s" % [Loc.tr_pair("SELECT FIGHTER", "ВЫБОР БОЙЦА"), mode_str]
	_refresh_difficulty_button()
	_refresh_footer_text()

	var p1_data: FighterData = _roster[_p1_index]
	var p2_data: FighterData = _roster[_p2_index]
	var same_fighter: bool = (p1_data.fighter_id == p2_data.fighter_id)
	var eff_p2_alt: bool = _p2_alt_color or (same_fighter and not _p1_alt_color)

	_update_preview_slot(1, p1_data, _p1_alt_color, _p1_locked)
	_update_preview_slot(2, p2_data, eff_p2_alt, _p2_locked)
	_update_atlas_regions()

	if _p1_locked and _p2_locked:
		_status_label.text = Loc.tr_pair("GET READY!\nFIGHT!", "ГОТОВЬТЕСЬ!\nВ БОЙ!")
	elif not _p1_locked:
		_status_label.text = Loc.tr_pair("PICK P1", "ВЫБОР P1")
	else:
		match _mode:
			GameSession.GameMode.VERSUS_CPU:
				_status_label.text = Loc.tr_pair("PICK CPU", "ВЫБОР ИИ")
			GameSession.GameMode.TRAINING:
				_status_label.text = Loc.tr_pair("PICK DUMMY", "ВЫБОР\nМАНЕКЕНА")
			_:
				_status_label.text = Loc.tr_pair("PICK P2", "ВЫБОР P2")

	for i: int in range(_portrait_cards.size()):
		var is_p1: bool = (i == _p1_index)
		var is_p2: bool = (i == _p2_index)
		var st: StyleBoxFlat = StyleBoxFlat.new()
		st.bg_color = Color(ArcadeStyle.NAVY_LIGHT, 0.96) if (is_p1 or is_p2) else Color(ArcadeStyle.NAVY_PANEL, 0.9)

		if is_p1 and is_p2:
			st.border_color = Color(1.0, 0.86, 0.22, 1.0)
			st.set_border_width_all(2)
			_portrait_tag_labels[i].text = "P1 • " + p2_short_tag
			_portrait_tag_labels[i].add_theme_color_override(&"font_color", Color(1.0, 0.88, 0.3, 1.0))
		elif is_p1:
			st.border_color = Color(0.28, 0.75, 1.0, 1.0)
			st.set_border_width_all(2)
			_portrait_tag_labels[i].text = "P1 OK" if _p1_locked else "P1"
			_portrait_tag_labels[i].add_theme_color_override(&"font_color", Color(0.45, 0.86, 1.0, 1.0))
		elif is_p2:
			st.border_color = Color(1.0, 0.32, 0.46, 1.0)
			st.set_border_width_all(2)
			_portrait_tag_labels[i].text = (p2_short_tag + " OK") if _p2_locked else p2_short_tag
			_portrait_tag_labels[i].add_theme_color_override(&"font_color", Color(1.0, 0.52, 0.62, 1.0))
		else:
			st.border_color = Color(0.26, 0.32, 0.46, 0.8)
			st.set_border_width_all(1)
			_portrait_tag_labels[i].text = " "

		_portrait_cards[i].add_theme_stylebox_override(&"panel", st)


func _refresh_difficulty_button() -> void:
	if _difficulty_btn == null:
		return
	_difficulty_btn.visible = (_mode == GameSession.GameMode.VERSUS_CPU)
	if not _difficulty_btn.visible:
		return

	var short_name: String = Loc.difficulty_short(_ai_difficulty)
	var accent: Color = Color(1.0, 0.85, 0.28, 1.0)
	match _ai_difficulty:
		GameSession.AIDifficulty.EASY:
			accent = Color(0.38, 0.92, 0.62, 1.0)
		GameSession.AIDifficulty.MEDIUM:
			accent = Color(1.0, 0.85, 0.28, 1.0)
		GameSession.AIDifficulty.HARD:
			accent = Color(1.0, 0.38, 0.32, 1.0)

	_difficulty_btn.text = "%s [W/S]\n%s" % [Loc.role_tag("CPU"), short_name]
	var st: StyleBoxFlat = ArcadeStyle.make_button_box(Color(ArcadeStyle.NAVY_PANEL, 0.96), accent, 1, Color(accent, 0.3), 0.16)
	var font: Font = ArcadeStyle.get_font()
	if font != null:
		_difficulty_btn.add_theme_font_override(&"font", font)
	_difficulty_btn.add_theme_font_size_override(&"font_size", 7)
	_difficulty_btn.add_theme_stylebox_override(&"normal", st)
	_difficulty_btn.add_theme_stylebox_override(&"hover", st)
	_difficulty_btn.add_theme_stylebox_override(&"pressed", st)
	_difficulty_btn.add_theme_color_override(&"font_color", accent)


func _refresh_footer_text() -> void:
	if _footer_label == null:
		return
	match _mode:
		GameSession.GameMode.VERSUS_CPU:
			_footer_label.text = Loc.tr_pair(
				"1P: A/D Choose P1 & CPU, F/Enter Lock, Space Color  |  W/S or Click: CPU Level  |  Mouse Click Portrait",
				"1P: A/D Выбор P1 и ИИ, F/Enter Подтв., Space Цвет  |  W/S или Клик: Уровень ИИ  |  Клик мышью по портрету"
			)
		GameSession.GameMode.TRAINING:
			_footer_label.text = Loc.tr_pair(
				"1P: A/D Choose P1 & Dummy, F/Enter Lock, Space Color  |  In Match: [F4] Dummy Mode  |  Mouse Click Portrait",
				"1P: A/D Выбор P1 и Манекена, F/Enter Подтв., Space Цвет  |  В бою: [F4] Режим манекена  |  Клик по портрету"
			)
		_:
			_footer_label.text = Loc.tr_pair(
				"P1: A/D Move, F/Enter Lock, Space Color  |  P2: Arrows Move, Num4 Lock, Num0 Color  |  Mouse Click Portrait",
				"P1: A/D Выбор, F/Enter Подтв., Space Цвет  |  P2: Стрелки Выбор, Num4 Подтв., Num0 Цвет  |  Клик по портрету"
			)


func _update_preview_slot(slot: int, data: FighterData, use_alt: bool, locked: bool) -> void:
	var atlas: AtlasTexture = _p1_atlas if slot == 1 else _p2_atlas
	var mat: ShaderMaterial = _p1_preview_mat if slot == 1 else _p2_preview_mat
	var name_lbl: Label = _p1_name_label if slot == 1 else _p2_name_label
	var stats_lbl: Label = _p1_stats_label if slot == 1 else _p2_stats_label
	var move_labels: Array[Label] = _p1_move_labels if slot == 1 else _p2_move_labels
	var color_btn: Button = _p1_color_btn if slot == 1 else _p2_color_btn
	var lock_lbl: Label = _p1_lock_label if slot == 1 else _p2_lock_label

	atlas.atlas = data.sprite_sheet
	if mat != null:
		mat.set_shader_parameter(&"use_mirror_tint", use_alt)
		mat.set_shader_parameter(&"mirror_shift_color", data.mirror_shift_color)

	var tag: String = "P1"
	if slot == 2:
		match _mode:
			GameSession.GameMode.VERSUS_CPU:
				tag = Loc.role_tag("CPU")
			GameSession.GameMode.TRAINING:
				tag = Loc.role_tag("DUMMY")
			_:
				tag = "P2"
	name_lbl.text = "%s: %s" % [tag, Loc.fighter_name(data)]
	stats_lbl.text = Loc.tr_pair(
		"HP: %d  |  SPD: %d",
		"ХП: %d  |  СКР: %d"
	) % [data.max_hp, int(data.walk_forward_speed)]

	for idx: int in range(2):
		if idx < data.special_moves.size() and data.special_moves[idx] != null:
			move_labels[idx].text = "• " + Loc.move_name(data.special_moves[idx])
		else:
			move_labels[idx].text = ""

	var fat_name: String = (
		Loc.fatality_name(data.fatalities[0])
		if not data.fatalities.is_empty() and data.fatalities[0] != null
		else "-"
	)
	move_labels[2].text = ">> " + fat_name

	color_btn.text = (
		Loc.tr_pair("PALETTE: ALT (2P)", "ЦВЕТ: АЛЬТ (2P)")
		if use_alt
		else Loc.tr_pair("PALETTE: ORIGINAL", "ЦВЕТ: ОРИГИНАЛ")
	)
	lock_lbl.text = Loc.tr_pair("READY!", "ГОТОВ!") if locked else Loc.tr_pair("SELECTING...", "ВЫБОР...")
	lock_lbl.add_theme_color_override(
		&"font_color",
		Color(0.35, 0.95, 0.5, 1.0) if locked else Color(0.95, 0.85, 0.35, 0.9)
	)


func _update_atlas_regions() -> void:
	var x_off: float = float(_anim_frame) * CELL_WIDTH
	var region: Rect2 = Rect2(x_off, 0.0, CELL_WIDTH, CELL_HEIGHT)
	_p1_atlas.region = region
	_p2_atlas.region = region
