class_name PauseMenuPanel
extends Control
## Меню паузы (Esc во время боя) и визуальный справочник приемов (Move List) в стиле KOF 2002 UM.
##
## Шаг 9.1: вместо сплошного текста — иконки ввода (InputGlyph: стрелки + цветные аркадные кнопки),
## цветные бейджи уровней удара и урон. В правом верхнем углу — переключатель языка EN / RU.
## Шаг 11.1: кнопка SETTINGS, выбор кнопок с клавиатуры / геймпада (A/D + Enter) и иконки кнопок
## геймпада в Move List, если игрок сейчас играет на паде.

signal resume_requested()
signal rematch_requested()
signal character_select_requested()
signal settings_requested()
signal main_menu_requested()

const GLYPH_SIZE: float = 10.0
const NAME_WIDTH_MIN: float = 60.0
const GLYPH_COLUMN_WIDTH: float = 68.0
const BADGE_WIDTH: float = 38.0
const DAMAGE_WIDTH: float = 28.0
const ACTION_BTN_WIDTH: float = 88.0

var _in_match_mode: bool = true
var _roster: Array[FighterData] = []
var _browse_index: int = 0
var _last_p1_data: FighterData = null
var _last_p2_data: FighterData = null
## Выбранная кнопка паузы (Resume / Rematch / ...), которую нажмет Enter, F или A на геймпаде.
var _selected_btn: int = 0

var _title_label: Label
var _lang_btn: Button
var _match_buttons_row: HBoxContainer
var _standalone_buttons_row: HBoxContainer
var _match_btns: Array[Button] = []
var _standalone_btns: Array[Button] = []
var _legend_label: Label

var _left_portrait: ArcadePortrait
var _left_title: Label
var _left_sub: Label
var _left_rows: VBoxContainer
var _right_portrait: ArcadePortrait
var _right_title: Label
var _right_sub: Label
var _right_rows: VBoxContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	_build_ui()
	CombatEvents.language_changed.connect(_on_language_changed)


## Открывает паузу поверх активного боя с карточками приемов текущих P1 и P2.
func open_pause(p1_data: FighterData, p2_data: FighterData) -> void:
	_in_match_mode = true
	_last_p1_data = p1_data
	_last_p2_data = p2_data
	_title_label.text = "%s   •   %s" % [Loc.tr_pair("PAUSED", "ПАУЗА"), Loc.tr_pair("MOVE LIST", "СПИСОК ПРИЁМОВ")]
	_match_buttons_row.visible = true
	_standalone_buttons_row.visible = false
	_selected_btn = 0
	_refresh_action_buttons()
	_populate_player_cards(p1_data, p2_data)
	visible = true


## Открывает справочник всего ростера из Главного меню (листается стрелками A/D).
func open_standalone_roster(roster: Array[FighterData]) -> void:
	_in_match_mode = false
	_roster = roster
	_browse_index = clampi(_browse_index, 0, maxi(_roster.size() - 1, 0))
	_match_buttons_row.visible = false
	_standalone_buttons_row.visible = true
	_refresh_action_buttons()
	_refresh_standalone_cards()
	visible = true


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return

	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo:
		return

	if key.physical_keycode == KEY_ESCAPE:
		if _in_match_mode:
			CombatEvents.ui_sfx_requested.emit(&"ui_back")
			resume_requested.emit()
		else:
			CombatEvents.ui_sfx_requested.emit(&"ui_back")
			main_menu_requested.emit()
		get_viewport().set_input_as_handled()
		return

	if _in_match_mode and not _match_btns.is_empty():
		match key.physical_keycode:
			KEY_A, KEY_LEFT, KEY_W, KEY_UP:
				_move_selected_btn(-1)
			KEY_D, KEY_RIGHT, KEY_S, KEY_DOWN:
				_move_selected_btn(1)
			KEY_F, KEY_ENTER, KEY_KP_ENTER, KEY_KP_4:
				_match_btns[_selected_btn].pressed.emit()
			_:
				return
		get_viewport().set_input_as_handled()
		return

	if not _in_match_mode and not _roster.is_empty():
		if key.physical_keycode == KEY_A or key.physical_keycode == KEY_LEFT:
			_cycle_browse(-1)
			get_viewport().set_input_as_handled()
		elif key.physical_keycode == KEY_D or key.physical_keycode == KEY_RIGHT:
			_cycle_browse(1)
			get_viewport().set_input_as_handled()


func _move_selected_btn(step: int) -> void:
	_selected_btn = wrapi(_selected_btn + step, 0, _match_btns.size())
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	_refresh_action_buttons()


## Карточки приемов P1 и P2: клавиши раскладки или кнопки геймпада, если игрок сейчас на паде.
func _populate_player_cards(p1_data: FighterData, p2_data: FighterData) -> void:
	var p1_set: InputGlyph.KeySet = InputGlyph.key_set_for(1, InputGlyph.KeySet.P1)
	var p2_set: InputGlyph.KeySet = InputGlyph.key_set_for(2, InputGlyph.KeySet.P2)
	_populate_fighter_card(true, _card_tag(1, p1_set), p1_data, p1_set)
	_populate_fighter_card(false, _card_tag(2, p2_set), p2_data, p2_set)


func _card_tag(player_id: int, key_set: InputGlyph.KeySet) -> String:
	if InputGlyph.is_pad_set(key_set):
		return Loc.tr_pair("P%d GAMEPAD", "ГЕЙМПАД P%d") % player_id
	return Loc.tr_pair("P%d KEYS", "КЛАВИШИ P%d") % player_id


func _cycle_browse(delta_idx: int) -> void:
	if _roster.is_empty():
		return
	_browse_index = (_browse_index + delta_idx + _roster.size()) % _roster.size()
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	_refresh_standalone_cards()


func _refresh_standalone_cards() -> void:
	if _roster.is_empty():
		return
	var current: FighterData = _roster[_browse_index]
	_title_label.text = "%s   %d / %d" % [Loc.tr_pair("ROSTER MOVE LIST", "ПРИЁМЫ РОСТЕРА"), _browse_index + 1, _roster.size()]
	_populate_player_cards(current, current)


func _on_language_changed(_lang: StringName) -> void:
	_refresh_action_buttons()
	if not visible:
		return
	if _in_match_mode:
		open_pause(_last_p1_data, _last_p2_data)
	else:
		_refresh_standalone_cards()


# =====================================================================
#  НАПОЛНЕНИЕ КАРТОЧКИ ИЗ FighterData
# =====================================================================

func _populate_fighter_card(is_left: bool, tag: String, data: FighterData, key_set: InputGlyph.KeySet) -> void:
	var portrait: ArcadePortrait = _left_portrait if is_left else _right_portrait
	var title_lbl: Label = _left_title if is_left else _right_title
	var sub_lbl: Label = _left_sub if is_left else _right_sub
	var rows: VBoxContainer = _left_rows if is_left else _right_rows

	for child: Node in rows.get_children():
		rows.remove_child(child)
		child.queue_free()

	if data == null:
		portrait.texture = null
		title_lbl.text = "-"
		sub_lbl.text = tag + "  •  " + Loc.tr_pair("No FighterData", "Нет данных")
		return

	portrait.texture = data.portrait
	title_lbl.text = Loc.fighter_name(data)
	sub_lbl.text = "%s   •   %s %d   •   %s %d" % [
		tag,
		Loc.tr_pair("HP", "ХП"),
		data.max_hp,
		Loc.tr_pair("SPD", "СКР"),
		int(data.walk_forward_speed),
	]

	_add_section(rows, Loc.tr_pair("BASIC ATTACKS", "БАЗОВЫЕ УДАРЫ"))
	var basics: HFlowContainer = HFlowContainer.new()
	basics.add_theme_constant_override(&"h_separation", 6)
	basics.add_theme_constant_override(&"v_separation", 2)
	basics.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(basics)
	for move: MoveData in data.normal_moves:
		if move != null and move.category == MoveData.MoveCategory.NORMAL:
			basics.add_child(_make_basic_cell(InputGlyph.build_for_move(move, key_set, 1, GLYPH_SIZE), Loc.move_short_name(move)))
	basics.add_child(_make_basic_cell(_single_button(MoveData.InputToken.BLK, key_set), Loc.tr_pair("Block", "Блок")))

	_add_section(rows, Loc.tr_pair("COMMAND ATTACKS", "КОМАНДНЫЕ УДАРЫ"))
	for move: MoveData in data.normal_moves:
		if move == null or move.category == MoveData.MoveCategory.NORMAL:
			continue
		_add_move_row(rows, Loc.move_name(move), InputGlyph.build_for_move(move, key_set, 1, GLYPH_SIZE), move, ArcadeStyle.TEXT_MAIN)

	if not data.special_moves.is_empty():
		_add_section(rows, Loc.tr_pair("SPECIAL MOVES", "СПЕЦПРИЁМЫ"))
		for move: MoveData in data.special_moves:
			if move != null:
				_add_move_row(rows, Loc.move_name(move), InputGlyph.build_for_move(move, key_set, 1, GLYPH_SIZE), move, ArcadeStyle.NEON_CYAN)

	if not data.super_moves.is_empty():
		_add_section(rows, Loc.tr_pair("OVERDRIVE  •  100% METER", "ОВЕРДРАЙВ  •  100% ШКАЛЫ"))
		for move: MoveData in data.super_moves:
			if move != null:
				_add_move_row(rows, ">> " + Loc.move_name(move), InputGlyph.build_for_move(move, key_set, 1, GLYPH_SIZE), move, ArcadeStyle.GOLD)

	if not data.fatalities.is_empty():
		_add_section(rows, Loc.tr_pair("FATALITY  •  FINISH HIM!", "ФАТАЛИТИ  •  ДОБИВАНИЕ"))
		for fat: FatalityData in data.fatalities:
			if fat == null:
				continue
			var range_chip: PanelContainer = ArcadeStyle.make_chip(
				Loc.fatality_range_title(fat.max_distance),
				fat.theme_color.darkened(0.35)
			)
			_add_row(
				rows,
				">> " + Loc.fatality_name(fat),
				Color(1.0, 0.45, 0.42, 1.0),
				InputGlyph.build_sequence(fat.input_sequence, key_set, 1, GLYPH_SIZE),
				range_chip,
				""
			)


func _add_section(rows: VBoxContainer, title: String) -> void:
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override(&"separation", 4)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl: Label = ArcadeStyle.make_label(title, 7, ArcadeStyle.GOLD, 1)
	header.add_child(lbl)
	var line: ColorRect = ColorRect.new()
	line.color = Color(ArcadeStyle.GOLD, 0.35)
	line.custom_minimum_size = Vector2(0.0, 1.0)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(line)
	rows.add_child(header)


func _make_basic_cell(glyphs: Control, title: String) -> HBoxContainer:
	var cell: HBoxContainer = HBoxContainer.new()
	cell.add_theme_constant_override(&"separation", 2)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(glyphs)
	cell.add_child(ArcadeStyle.make_label(title.to_upper(), 6, ArcadeStyle.TEXT_MAIN, 1))
	return cell


func _single_button(token: MoveData.InputToken, key_set: InputGlyph.KeySet) -> Control:
	var tokens: Array[MoveData.InputToken] = [token]
	return InputGlyph.build_sequence(tokens, key_set, 1, GLYPH_SIZE)


func _add_move_row(rows: VBoxContainer, title: String, glyphs: Control, move: MoveData, name_color: Color) -> void:
	var dmg: String = "%d" % move.damage
	if move.knockdown or move.is_super_move:
		dmg += Loc.tr_pair(" KD", " НОК")
	_add_row(rows, title, name_color, glyphs, ArcadeStyle.make_level_badge(move.hit_level), dmg)


func _add_row(rows: VBoxContainer, title: String, name_color: Color, glyphs: Control, badge: Control, dmg_text: String) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var name_lbl: Label = ArcadeStyle.make_label(title, 7, name_color, 1)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.custom_minimum_size = Vector2(NAME_WIDTH_MIN, 0.0)
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.clip_text = true
	row.add_child(name_lbl)

	var glyph_col: HBoxContainer = HBoxContainer.new()
	glyph_col.custom_minimum_size = Vector2(GLYPH_COLUMN_WIDTH, 0.0)
	glyph_col.alignment = BoxContainer.ALIGNMENT_END
	glyph_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph_col.add_child(glyphs)
	row.add_child(glyph_col)

	badge.custom_minimum_size = Vector2(BADGE_WIDTH, 0.0)
	row.add_child(badge)

	if dmg_text != "":
		var dmg_lbl: Label = ArcadeStyle.make_label(dmg_text, 7, ArcadeStyle.GOLD_LIGHT, 1)
		dmg_lbl.custom_minimum_size = Vector2(DAMAGE_WIDTH, 0.0)
		dmg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(dmg_lbl)
	rows.add_child(row)


# =====================================================================
#  ПОСТРОЕНИЕ ЭКРАНА
# =====================================================================

func _build_ui() -> void:
	var backdrop: CyberGridBackdrop = CyberGridBackdrop.new()
	backdrop.opacity = 0.9
	add_child(backdrop)

	_title_label = ArcadeStyle.make_label("", 13, Color.WHITE, 3)
	_title_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_title_label.offset_left = 68.0
	_title_label.offset_right = -68.0
	_title_label.offset_top = 5.0
	_title_label.offset_bottom = 23.0
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_title_label)
	ArcadeStyle.apply_text_gradient(_title_label)

	_lang_btn = Button.new()
	_lang_btn.text = Loc.lang_badge()
	ArcadeStyle.style_button(_lang_btn, false, 7, 0.22)
	_lang_btn.mouse_entered.connect(func() -> void: ArcadeStyle.style_button(_lang_btn, true, 7, 0.22))
	_lang_btn.mouse_exited.connect(func() -> void: ArcadeStyle.style_button(_lang_btn, false, 7, 0.22))
	_lang_btn.pressed.connect(func() -> void:
		CombatEvents.ui_sfx_requested.emit(&"ui_move")
		Loc.toggle_lang()
	)
	add_child(_lang_btn)
	_lang_btn.position = Vector2(414.0, 5.0)
	_lang_btn.size = Vector2(58.0, 17.0)

	# Кнопки в режиме паузы матча.
	_match_buttons_row = _make_buttons_row(4)
	_match_btns.append(_add_action_btn(_match_buttons_row, "", func() -> void:
		CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
		resume_requested.emit()
	))
	_match_btns.append(_add_action_btn(_match_buttons_row, "", func() -> void:
		CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
		rematch_requested.emit()
	))
	_match_btns.append(_add_action_btn(_match_buttons_row, "", func() -> void:
		CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
		character_select_requested.emit()
	))
	_match_btns.append(_add_action_btn(_match_buttons_row, "", func() -> void:
		CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
		settings_requested.emit()
	))
	_match_btns.append(_add_action_btn(_match_buttons_row, "", func() -> void:
		CombatEvents.ui_sfx_requested.emit(&"ui_back")
		main_menu_requested.emit()
	))

	# Кнопки в режиме просмотра ростера из Главного меню.
	_standalone_buttons_row = _make_buttons_row(8)
	_standalone_buttons_row.visible = false
	_standalone_btns.append(_add_action_btn(_standalone_buttons_row, "", func() -> void: _cycle_browse(-1)))
	_standalone_btns.append(_add_action_btn(_standalone_buttons_row, "", func() -> void: _cycle_browse(1)))
	_standalone_btns.append(_add_action_btn(_standalone_buttons_row, "", func() -> void:
		CombatEvents.ui_sfx_requested.emit(&"ui_back")
		main_menu_requested.emit()
	))

	var cols: HBoxContainer = HBoxContainer.new()
	cols.position = Vector2(8.0, 50.0)
	cols.size = Vector2(464.0, 207.0)
	cols.add_theme_constant_override(&"separation", 8)
	add_child(cols)
	cols.add_child(_build_move_card(true))
	cols.add_child(_build_move_card(false))

	_legend_label = ArcadeStyle.make_label("", 6, ArcadeStyle.TEXT_DIM, 1)
	_legend_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_legend_label.offset_top = -12.0
	_legend_label.offset_bottom = -2.0
	_legend_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_legend_label)

	_refresh_action_buttons()


func _refresh_action_buttons() -> void:
	if _lang_btn != null:
		_lang_btn.text = Loc.lang_badge()
	var btn_fs: int = 7 if Loc.is_ru() else 8
	if _match_btns.size() >= 5:
		var match_titles: Array[String] = [
			Loc.tr_pair("RESUME (Esc)", "ПРОДОЛЖИТЬ (Esc)"),
			Loc.tr_pair("REMATCH", "РЕВАНШ"),
			Loc.tr_pair("FIGHTER SELECT", "ВЫБОР БОЙЦА"),
			Loc.tr_pair("SETTINGS", "НАСТРОЙКИ"),
			Loc.tr_pair("MAIN MENU", "ГЛАВНОЕ МЕНЮ"),
		]
		for i: int in range(match_titles.size()):
			_match_btns[i].text = match_titles[i]
			ArcadeStyle.style_button(_match_btns[i], i == _selected_btn, btn_fs, 0.28)
	if _standalone_btns.size() >= 3:
		var stand_titles: Array[String] = [
			Loc.tr_pair("< PREV (A)", "< ПРЕД (A)"),
			Loc.tr_pair("NEXT (D) >", "СЛЕД (D) >"),
			Loc.tr_pair("BACK TO MENU (Esc)", "В МЕНЮ (Esc)"),
		]
		for i: int in range(3):
			_standalone_btns[i].text = stand_titles[i]
			ArcadeStyle.style_button(_standalone_btns[i], false, btn_fs, 0.28)
	if _legend_label != null:
		_legend_label.text = Loc.tr_pair(
			"> = TOWARD OPPONENT     KD = KNOCKDOWN     HIGH: duck it   •   LOW: block crouching   •   OVERHEAD: block standing",
			"> = К СОПЕРНИКУ   •   НОК = НОКДАУН   •   ВЕРХ: пригнуться   •   НИЗ: блок сидя   •   СВЕРХУ: блок стоя"
		)


func _build_move_card(is_left: bool) -> PanelContainer:
	var accent: Color = ArcadeStyle.P1_ACCENT if is_left else ArcadeStyle.P2_ACCENT
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override(&"panel", ArcadeStyle.make_panel_box(accent, 0.9))

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 2)
	panel.add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override(&"separation", 6)
	vbox.add_child(header)

	var portrait: ArcadePortrait = ArcadePortrait.new()
	portrait.custom_minimum_size = Vector2(24.0, 24.0)
	portrait.cut = 7.0
	portrait.accent = accent
	header.add_child(portrait)

	var name_box: VBoxContainer = VBoxContainer.new()
	name_box.add_theme_constant_override(&"separation", 0)
	name_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(name_box)

	var title_lbl: Label = ArcadeStyle.make_label("", 11, Color.WHITE, 3)
	name_box.add_child(title_lbl)
	ArcadeStyle.apply_text_gradient(title_lbl)

	var sub_lbl: Label = ArcadeStyle.make_label("", 6, accent.lightened(0.35), 1)
	name_box.add_child(sub_lbl)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	var rows: VBoxContainer = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override(&"separation", 1)
	scroll.add_child(rows)

	if is_left:
		_left_portrait = portrait
		_left_title = title_lbl
		_left_sub = sub_lbl
		_left_rows = rows
	else:
		_right_portrait = portrait
		_right_title = title_lbl
		_right_sub = sub_lbl
		_right_rows = rows

	return panel


func _make_buttons_row(separation: int) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_TOP_WIDE)
	row.offset_top = 26.0
	row.offset_bottom = 45.0
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", separation)
	add_child(row)
	return row


func _add_action_btn(parent_row: HBoxContainer, text_str: String, cb: Callable) -> Button:
	var btn: Button = Button.new()
	btn.text = text_str
	btn.custom_minimum_size = Vector2(ACTION_BTN_WIDTH, 19.0)
	ArcadeStyle.style_button(btn, false, 8, 0.28)
	btn.mouse_entered.connect(func() -> void: _on_action_btn_hovered(btn, true))
	btn.mouse_exited.connect(func() -> void: _on_action_btn_hovered(btn, false))
	btn.pressed.connect(cb)
	parent_row.add_child(btn)
	return btn


## Кнопки паузы матча: мышь двигает тот же «курсор», что и клавиатура (одна выбранная кнопка).
## Кнопки просмотра ростера просто подсвечиваются под мышью.
func _on_action_btn_hovered(btn: Button, entered: bool) -> void:
	var idx: int = _match_btns.find(btn)
	if idx >= 0:
		if entered and idx != _selected_btn:
			_selected_btn = idx
			_refresh_action_buttons()
		return
	ArcadeStyle.style_button(btn, entered, 7 if Loc.is_ru() else 8, 0.28)
