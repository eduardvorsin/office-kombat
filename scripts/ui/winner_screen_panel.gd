class_name WinnerScreenPanel
extends Control
## Экран победителя матча в духе KOF (Шаг 9.2): крупный портрет победителя, его реплика,
## адресованная КОНКРЕТНОМУ сопернику (FighterData.rival_taunts), коронная цитата, счет и кнопки.

const INTRO_TIME: float = 0.35

var _buttons: Array[Button] = []
var _selected_index: int = 0
var _time: float = -1.0

var _last_winner_id: int = 1
var _last_p1_data: FighterData = null
var _last_p2_data: FighterData = null
var _last_tags: PackedStringArray = PackedStringArray(["1P", "2P"])
var _last_score: Vector2i = Vector2i.ZERO
var _last_is_fatality: bool = false
var _last_is_flawless: bool = false
var _last_is_online: bool = false

var _content: Control
var _title_label: Label
var _portrait: ArcadePortrait
var _name_label: Label
var _tag_holder: HBoxContainer
var _chips_row: HBoxContainer
var _to_label: Label
var _loser_portrait: ArcadePortrait
var _taunt_label: Label
var _quote_label: Label
var _footer_label: Label
var _rematch_button: Button
var _char_select_button: Button
var _main_menu_button: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	_build_ui()
	CombatEvents.status_toast_requested.connect(_on_status_toast_requested)
	CombatEvents.language_changed.connect(_on_language_changed)


## winner_id: 1 / 2 (0 — ничья). tags: подписи сторон ["1P", "CPU"], score: x = победы P1, y = победы P2.
func open_winner(
	winner_id: int,
	p1_data: FighterData,
	p2_data: FighterData,
	tags: PackedStringArray,
	score: Vector2i,
	is_fatality: bool,
	is_flawless: bool,
	is_online: bool
) -> void:
	_last_winner_id = winner_id
	_last_p1_data = p1_data
	_last_p2_data = p2_data
	_last_tags = tags
	_last_score = score
	_last_is_fatality = is_fatality
	_last_is_flawless = is_flawless
	_last_is_online = is_online

	_populate_winner_ui()
	_selected_index = 0
	_refresh_selection()
	_time = 0.0
	visible = true
	_apply_intro()
	CombatEvents.ui_sfx_requested.emit(&"ui_confirm")


func _populate_winner_ui() -> void:
	var is_draw: bool = (_last_winner_id != 1 and _last_winner_id != 2)
	var winner: FighterData = _last_p2_data if _last_winner_id == 2 else _last_p1_data
	var loser: FighterData = _last_p1_data if _last_winner_id == 2 else _last_p2_data
	var winner_tag: String = _last_tags[1] if _last_winner_id == 2 else _last_tags[0]
	var accent: Color = ArcadeStyle.P2_ACCENT if _last_winner_id == 2 else ArcadeStyle.P1_ACCENT

	_title_label.text = Loc.tr_pair("DRAW GAME", "НИЧЬЯ") if is_draw else Loc.tr_pair("WINNER!", "ПОБЕДИТЕЛЬ!")
	ArcadeStyle.sync_text_gradient(_title_label)
	_portrait.texture = winner.portrait if winner != null else null
	_portrait.accent = accent
	_name_label.text = Loc.fighter_name(winner)
	ArcadeStyle.sync_text_gradient(_name_label)
	_set_chip(_tag_holder, Loc.role_tag(winner_tag), accent.darkened(0.25), 8)

	_clear(_chips_row)
	if _last_is_fatality:
		_chips_row.add_child(ArcadeStyle.make_chip(Loc.tr_pair("FATALITY", "ФАТАЛИТИ"), Color("#c3101a"), 7))
	if _last_is_flawless:
		_chips_row.add_child(ArcadeStyle.make_chip(Loc.tr_pair("FLAWLESS VICTORY", "ЧИСТАЯ ПОБЕДА"), ArcadeStyle.GOLD_DEEP, 7))
	_chips_row.add_child(
		ArcadeStyle.make_chip(
			Loc.tr_pair("SCORE  %d : %d", "СЧЁТ  %d : %d") % [_last_score.x, _last_score.y],
			ArcadeStyle.NAVY_LIGHT,
			7
		)
	)

	if is_draw or winner == null or loser == null:
		_to_label.text = Loc.tr_pair("TO EVERYONE:", "ВСЕМ:")
		_loser_portrait.texture = null
		_taunt_label.text = Loc.tr_pair(
			"\"Nobody wins today. Back to work, both of you!\"",
			"\"Сегодня победителей нет. А ну оба обратно за работу!\""
		)
		_quote_label.text = ""
	else:
		_to_label.text = Loc.tr_pair("TO %s:", "ДЛЯ %s:") % Loc.fighter_name(loser)
		var loser_accent: Color = ArcadeStyle.P1_ACCENT if _last_winner_id == 2 else ArcadeStyle.P2_ACCENT
		_to_label.add_theme_color_override(&"font_color", loser_accent.lightened(0.3))
		_loser_portrait.texture = loser.get_portrait_for_stage(2)
		_loser_portrait.accent = loser_accent
		_loser_portrait.mirrored = true
		var taunt_text: String = Loc.fighter_taunt(winner, loser.fighter_id)
		var win_quote_text: String = Loc.fighter_win_quote(winner)
		_taunt_label.text = "\"%s\"" % taunt_text
		var taunt_is_signature: bool = (taunt_text == win_quote_text)
		_quote_label.text = "" if (taunt_is_signature or win_quote_text == "") else "•  \"%s\"" % win_quote_text

	_rematch_button.text = Loc.tr_pair("REMATCH", "РЕВАНШ")
	_char_select_button.text = (
		Loc.tr_pair("ONLINE LOBBY", "ОНЛАЙН-ЛОББИ")
		if _last_is_online
		else Loc.tr_pair("FIGHTER SELECT", "ВЫБОР БОЙЦА")
	)
	_main_menu_button.text = Loc.tr_pair("MAIN MENU", "ГЛАВНОЕ МЕНЮ")
	_footer_label.text = Loc.tr_pair(
		"A / D or Arrows: Select     F / Enter: Confirm",
		"A / D или Стрелки: Выбор     F / Enter: Подтвердить"
	)


func _on_language_changed(_lang: StringName) -> void:
	if _last_p1_data != null or _last_p2_data != null:
		_populate_winner_ui()
		_refresh_selection()


func _process(delta: float) -> void:
	if not visible or _time < 0.0 or _time >= INTRO_TIME:
		return
	_time = minf(_time + delta, INTRO_TIME)
	_apply_intro()


func _apply_intro() -> void:
	var t: float = clampf(_time / INTRO_TIME, 0.0, 1.0)
	var e: float = 1.0 - pow(1.0 - t, 3.0)
	_content.position = Vector2(lerpf(-60.0, 0.0, e), 0.0)
	_content.modulate.a = e


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var key: InputEventKey = event as InputEventKey
	if key.pressed and not key.echo:
		match key.physical_keycode:
			KEY_A, KEY_LEFT, KEY_W, KEY_UP:
				_move_selection(-1)
			KEY_D, KEY_RIGHT, KEY_S, KEY_DOWN:
				_move_selection(1)
			KEY_F, KEY_ENTER, KEY_KP_ENTER, KEY_KP_4:
				_activate(_selected_index)
	get_viewport().set_input_as_handled()


func _move_selection(step: int) -> void:
	_selected_index = (_selected_index + step + _buttons.size()) % _buttons.size()
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	_refresh_selection()


func _activate(idx: int) -> void:
	_selected_index = idx
	_refresh_selection()
	match idx:
		0:
			CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
			CombatEvents.rematch_requested.emit()
		1:
			CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
			CombatEvents.character_select_requested.emit()
		_:
			CombatEvents.ui_sfx_requested.emit(&"ui_back")
			CombatEvents.main_menu_requested.emit()


func _refresh_selection() -> void:
	for i: int in range(_buttons.size()):
		ArcadeStyle.style_button(_buttons[i], i == _selected_index, 9, 0.32)


func _on_status_toast_requested(message: String, _p2_role_tag: String) -> void:
	if visible and message != "":
		_footer_label.text = message


# =====================================================================
#  ПОСТРОЕНИЕ
# =====================================================================

func _build_ui() -> void:
	var backdrop: CyberGridBackdrop = CyberGridBackdrop.new()
	backdrop.opacity = 0.86
	add_child(backdrop)

	_content = Control.new()
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)

	# --- Левая колонка: портрет и имя победителя ---
	_portrait = ArcadePortrait.new()
	_portrait.position = Vector2(18.0, 24.0)
	_portrait.size = Vector2(146.0, 146.0)
	_portrait.cut = 24.0
	_portrait.glow_color = Color(ArcadeStyle.GOLD, 0.5)
	_content.add_child(_portrait)

	var name_row: HBoxContainer = HBoxContainer.new()
	name_row.position = Vector2(10.0, 174.0)
	name_row.size = Vector2(162.0, 26.0)
	name_row.alignment = BoxContainer.ALIGNMENT_CENTER
	name_row.add_theme_constant_override(&"separation", 5)
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(name_row)
	_tag_holder = HBoxContainer.new()
	_tag_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.add_child(_tag_holder)
	_name_label = ArcadeStyle.make_label("", 18, Color.WHITE, 4)
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_row.add_child(_name_label)
	ArcadeStyle.apply_text_gradient(_name_label)

	# --- Правая колонка: заголовок, чипы, реплика ---
	_title_label = ArcadeStyle.make_label("", 28, Color.WHITE, 5)
	_title_label.position = Vector2(182.0, 18.0)
	_title_label.size = Vector2(284.0, 40.0)
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_label.add_theme_color_override(&"font_shadow_color", Color(0.75, 0.08, 0.14, 1.0))
	_title_label.add_theme_constant_override(&"shadow_offset_x", 3)
	_title_label.add_theme_constant_override(&"shadow_offset_y", 3)
	_content.add_child(_title_label)
	ArcadeStyle.apply_text_gradient(_title_label)

	_chips_row = HBoxContainer.new()
	_chips_row.position = Vector2(184.0, 60.0)
	_chips_row.size = Vector2(280.0, 12.0)
	_chips_row.add_theme_constant_override(&"separation", 5)
	_chips_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_chips_row)

	var bubble: PanelContainer = PanelContainer.new()
	bubble.position = Vector2(182.0, 80.0)
	bubble.size = Vector2(284.0, 92.0)
	var bubble_style: StyleBoxFlat = ArcadeStyle.make_panel_box(ArcadeStyle.GOLD, 0.92)
	bubble_style.set_content_margin_all(7.0)
	bubble_style.set_corner_radius_all(3)
	bubble.add_theme_stylebox_override(&"panel", bubble_style)
	_content.add_child(bubble)

	var bubble_box: VBoxContainer = VBoxContainer.new()
	bubble_box.add_theme_constant_override(&"separation", 4)
	bubble.add_child(bubble_box)

	var to_row: HBoxContainer = HBoxContainer.new()
	to_row.add_theme_constant_override(&"separation", 5)
	bubble_box.add_child(to_row)
	_loser_portrait = ArcadePortrait.new()
	_loser_portrait.custom_minimum_size = Vector2(22.0, 22.0)
	_loser_portrait.cut = 6.0
	_loser_portrait.tint = Color(0.4, 0.42, 0.52, 1.0)
	to_row.add_child(_loser_portrait)
	_to_label = ArcadeStyle.make_label("", 8, ArcadeStyle.P2_ACCENT.lightened(0.3), 2)
	_to_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	to_row.add_child(_to_label)

	_taunt_label = ArcadeStyle.make_label("", 10, ArcadeStyle.TEXT_MAIN, 2)
	_taunt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_taunt_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_taunt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bubble_box.add_child(_taunt_label)

	_quote_label = ArcadeStyle.make_label("", 8, ArcadeStyle.GOLD, 2)
	_quote_label.position = Vector2(186.0, 176.0)
	_quote_label.size = Vector2(280.0, 14.0)
	_content.add_child(_quote_label)

	# --- Кнопки ---
	var buttons_row: HBoxContainer = HBoxContainer.new()
	buttons_row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	buttons_row.offset_top = -56.0
	buttons_row.offset_bottom = -34.0
	buttons_row.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons_row.add_theme_constant_override(&"separation", 10)
	add_child(buttons_row)
	for i: int in range(3):
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(134.0, 21.0)
		var idx: int = i
		btn.mouse_entered.connect(func() -> void:
			if _selected_index != idx:
				_selected_index = idx
				CombatEvents.ui_sfx_requested.emit(&"ui_move")
				_refresh_selection()
		)
		btn.pressed.connect(func() -> void: _activate(idx))
		buttons_row.add_child(btn)
		_buttons.append(btn)
	_rematch_button = _buttons[0]
	_char_select_button = _buttons[1]
	_main_menu_button = _buttons[2]
	_refresh_selection()

	_footer_label = ArcadeStyle.make_label("", 7, ArcadeStyle.TEXT_DIM, 1)
	_footer_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_footer_label.offset_top = -26.0
	_footer_label.offset_bottom = -12.0
	_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_footer_label)


func _set_chip(holder: HBoxContainer, text: String, bg: Color, font_size: int) -> void:
	_clear(holder)
	holder.add_child(ArcadeStyle.make_chip(text, bg, font_size))


func _clear(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()
