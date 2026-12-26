class_name MainMenuPanel
extends Control
## Главное аркадное меню Office Kombat (стиль KOF 2002 UM).
## Поддерживает навигацию с клавиатуры (W/S или ↑/↓ + Enter/F), геймпада (через GamepadMenuBridge),
## переключение языка EN / RU и клики мышью.

signal mode_selected(mode: GameSession.GameMode)
signal move_list_requested()
signal settings_requested()
signal quit_requested()

const SETTINGS_ITEM_INDEX: int = 5
const LANGUAGE_ITEM_INDEX: int = 6
const QUIT_ITEM_INDEX: int = 7
const ITEM_COUNT: int = 8

var _buttons: Array[Button] = []
var _selected_index: int = 0
var _subtitle_label: Label
var _footer_label: Label
var _lang_top_btn: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	_build_ui()
	_refresh_texts()
	_refresh_selection()
	CombatEvents.language_changed.connect(_on_language_changed)


func open_menu() -> void:
	visible = true
	_refresh_texts()
	_refresh_selection()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _buttons.is_empty():
		return
	if not (event is InputEventKey):
		return

	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo:
		return

	var nav_count: int = _buttons.size() - 1 if OS.has_feature("web") else _buttons.size()
	match key.physical_keycode:
		KEY_W, KEY_UP:
			_selected_index = (_selected_index - 1 + nav_count) % nav_count
			CombatEvents.ui_sfx_requested.emit(&"ui_move")
			_refresh_selection()
			get_viewport().set_input_as_handled()
		KEY_S, KEY_DOWN:
			_selected_index = (_selected_index + 1) % nav_count
			CombatEvents.ui_sfx_requested.emit(&"ui_move")
			_refresh_selection()
			get_viewport().set_input_as_handled()
		KEY_A, KEY_LEFT, KEY_D, KEY_RIGHT:
			if _selected_index == LANGUAGE_ITEM_INDEX:
				CombatEvents.ui_sfx_requested.emit(&"ui_move")
				Loc.toggle_lang()
				get_viewport().set_input_as_handled()
		KEY_ENTER, KEY_KP_ENTER, KEY_F, KEY_KP_4:
			_activate_index(_selected_index)
			get_viewport().set_input_as_handled()


func _build_ui() -> void:
	var backdrop: CyberGridBackdrop = CyberGridBackdrop.new()
	backdrop.opacity = 0.88
	add_child(backdrop)

	_lang_top_btn = Button.new()
	_lang_top_btn.text = Loc.lang_badge()
	ArcadeStyle.style_button(_lang_top_btn, false, 7, 0.22)
	_lang_top_btn.mouse_entered.connect(func() -> void: ArcadeStyle.style_button(_lang_top_btn, true, 7, 0.22))
	_lang_top_btn.mouse_exited.connect(func() -> void: ArcadeStyle.style_button(_lang_top_btn, false, 7, 0.22))
	_lang_top_btn.pressed.connect(func() -> void:
		CombatEvents.ui_sfx_requested.emit(&"ui_move")
		Loc.toggle_lang()
	)
	add_child(_lang_top_btn)
	_lang_top_btn.position = Vector2(412.0, 8.0)
	_lang_top_btn.size = Vector2(58.0, 16.0)

	var version_lbl: Label = ArcadeStyle.make_label("v1.0", 7, ArcadeStyle.TEXT_DIM, 1)
	version_lbl.position = Vector2(12.0, 9.0)
	version_lbl.size = Vector2(48.0, 14.0)
	add_child(version_lbl)

	var title: Label = ArcadeStyle.make_label("OFFICE KOMBAT", 30, Color.WHITE, 5)
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 12.0
	title.offset_bottom = 52.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_color_override(&"font_shadow_color", Color(0.75, 0.08, 0.14, 1.0))
	title.add_theme_constant_override(&"shadow_offset_x", 3)
	title.add_theme_constant_override(&"shadow_offset_y", 3)
	add_child(title)
	ArcadeStyle.apply_text_gradient(title)

	_subtitle_label = ArcadeStyle.make_label("", 8, ArcadeStyle.NEON_CYAN, 2)
	_subtitle_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_subtitle_label.offset_top = 52.0
	_subtitle_label.offset_bottom = 66.0
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_subtitle_label)

	var menu_box: VBoxContainer = VBoxContainer.new()
	menu_box.set_anchors_preset(Control.PRESET_CENTER)
	menu_box.offset_left = -108.0
	menu_box.offset_right = 108.0
	menu_box.offset_top = -68.0
	menu_box.offset_bottom = 90.0
	menu_box.add_theme_constant_override(&"separation", 2)
	add_child(menu_box)

	for i: int in range(ITEM_COUNT):
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(216.0, 18.0)
		var idx: int = i
		btn.mouse_entered.connect(func() -> void: _on_button_hovered(idx))
		btn.pressed.connect(func() -> void: _activate_index(idx))
		menu_box.add_child(btn)
		_buttons.append(btn)

	if OS.has_feature("web") and _buttons.size() > QUIT_ITEM_INDEX:
		_buttons[QUIT_ITEM_INDEX].visible = false

	_footer_label = ArcadeStyle.make_label("", 7, ArcadeStyle.TEXT_DIM, 1)
	_footer_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_footer_label.offset_top = -17.0
	_footer_label.offset_bottom = -4.0
	_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_footer_label)


func _on_language_changed(_lang: StringName) -> void:
	_refresh_texts()
	_refresh_selection()


func _refresh_texts() -> void:
	if _subtitle_label != null:
		_subtitle_label.text = Loc.tr_pair(
			"UNLIMITED DEADLINE   •   KOF '02 EDITION",
			"БЕСКОНЕЧНЫЙ ДЕДЛАЙН   •   KOF '02 EDITION"
		)
	if _lang_top_btn != null:
		_lang_top_btn.text = Loc.lang_badge()
	var labels: Array[String] = [
		Loc.tr_pair("1P VS CPU (ARCADE)", "1P ПРОТИВ ИИ (АРКАДА)"),
		Loc.tr_pair("2P LOCAL VERSUS", "2 ИГРОКА (ЛОКАЛЬНО)"),
		Loc.tr_pair("ONLINE VERSUS (P2P)", "ОНЛАЙН-БОЙ (P2P)"),
		Loc.tr_pair("TRAINING MODE", "ТРЕНИРОВКА"),
		Loc.tr_pair("ROSTER & MOVE LIST", "РОСТЕР И ПРИЁМЫ"),
		Loc.tr_pair("SETTINGS", "НАСТРОЙКИ"),
		Loc.lang_menu_item(),
		Loc.tr_pair("QUIT GAME", "ВЫХОД"),
	]
	for i: int in range(mini(_buttons.size(), labels.size())):
		_buttons[i].text = labels[i]
	if _footer_label != null:
		_footer_label.text = Loc.tr_pair(
			"Navigate: W/S, Arrows or D-Pad   •   Confirm: Enter / F / Pad A   •   Keys & gamepads: SETTINGS",
			"Навигация: W/S, Стрелки или крестовина   •   Выбор: Enter / F / A на геймпаде   •   Клавиши и геймпады: НАСТРОЙКИ"
		)


func _on_button_hovered(idx: int) -> void:
	if _selected_index == idx:
		return
	_selected_index = idx
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	_refresh_selection()


func _refresh_selection() -> void:
	for i: int in range(_buttons.size()):
		ArcadeStyle.style_button(_buttons[i], i == _selected_index, 9, 0.34)


func _activate_index(idx: int) -> void:
	_selected_index = idx
	_refresh_selection()
	match idx:
		0:
			CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
			mode_selected.emit(GameSession.GameMode.VERSUS_CPU)
		1:
			CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
			mode_selected.emit(GameSession.GameMode.VERSUS_LOCAL)
		2:
			CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
			mode_selected.emit(GameSession.GameMode.ONLINE_VERSUS)
		3:
			CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
			mode_selected.emit(GameSession.GameMode.TRAINING)
		4:
			CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
			move_list_requested.emit()
		SETTINGS_ITEM_INDEX:
			CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
			settings_requested.emit()
		LANGUAGE_ITEM_INDEX:
			CombatEvents.ui_sfx_requested.emit(&"ui_move")
			Loc.toggle_lang()
		QUIT_ITEM_INDEX:
			CombatEvents.ui_sfx_requested.emit(&"ui_back")
			quit_requested.emit()
