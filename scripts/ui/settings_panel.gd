class_name SettingsPanel
extends Control
## Экран SETTINGS / НАСТРОЙКИ в стиле KOF 2002 UM (Шаг 11.1). Открывается из главного меню и из паузы.
##
## Слева — пункты настроек (громкость музыки и SFX, окно, язык, геймпады P1 / P2, сброс), справа —
## карточка управления: клавиатура P1, клавиатура P2 и геймпад (подписи Xbox или PlayStation по
## подключенному паду). Всё меняется сразу и само сохраняется в user://settings.cfg (GameSettings).
##
## Управление: W/S или ↑/↓ — пункт, A/D или ←/→ — значение, Enter/F — выбрать, Esc — назад.
## С геймпада то же самое приходит через GamepadMenuBridge, мышью — клики по стрелкам и шкалам.

signal back_requested()

enum Row { MUSIC, SFX, WINDOW, LANGUAGE, PAD_P1, PAD_P2, RESET, BACK }

const ROW_HEIGHT: float = 17.0
const NAME_WIDTH: float = 76.0
const VALUE_WIDTH: float = 96.0
const BAR_SIZE: Vector2 = Vector2(66.0, 9.0)
## Ширина колонки с названием действия в карточке управления.
const ACTION_COLUMN_WIDTH: float = 52.0

var _selected: int = Row.MUSIC

var _title_label: Label
var _back_btn: Button
var _options_title: Label
var _row_panels: Array[PanelContainer] = []
var _row_names: Array[Label] = []
var _row_values: Array[Label] = []
var _row_arrows: Array[InputGlyph] = []  # по два векторных шеврона (<, >) на строку; у RESET / BACK — null
var _music_bar: ArcadeStepBar
var _sfx_bar: ArcadeStepBar
var _pads_info_label: Label
var _controls_title: Label
var _controls_grid: GridContainer
var _controls_hint_label: Label
var _footer_label: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	_build_ui()
	CombatEvents.language_changed.connect(func(_lang: StringName) -> void: refresh())


func open_settings() -> void:
	_selected = Row.MUSIC
	visible = true
	refresh()


## Перерисовывает все значения (вызывается и снаружи: F11 меняет режим окна, пока экран открыт).
func refresh() -> void:
	if _title_label == null:
		return
	_refresh_texts()
	_refresh_values()
	_refresh_selection()
	_rebuild_controls_card()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_W, KEY_UP:
			_move_selection(-1)
		KEY_S, KEY_DOWN:
			_move_selection(1)
		KEY_A, KEY_LEFT:
			_change(_selected, -1)
		KEY_D, KEY_RIGHT:
			_change(_selected, 1)
		KEY_F, KEY_ENTER, KEY_KP_ENTER, KEY_KP_4:
			_activate(_selected)
		KEY_ESCAPE, KEY_G, KEY_KP_5, KEY_BACKSPACE:
			_go_back()
		_:
			return
	get_viewport().set_input_as_handled()


# =====================================================================
#  ДЕЙСТВИЯ
# =====================================================================

func _move_selection(step: int) -> void:
	_selected = wrapi(_selected + step, 0, Row.size())
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	_refresh_selection()


func _change(row: int, step: int) -> void:
	match row:
		Row.MUSIC:
			GameSettings.set_music_level(GameSettings.get_music_level() + step)
		Row.SFX:
			GameSettings.set_sfx_level(GameSettings.get_sfx_level() + step)
		Row.WINDOW:
			if OS.has_feature("web"):
				GameSettings.toggle_fullscreen(get_window())
			else:
				var count: int = GameSettings.WindowPreset.size()
				var next: int = wrapi(int(GameSettings.get_window_preset()) + step, 0, count)
				GameSettings.set_window_preset(next as GameSettings.WindowPreset, get_window())
		Row.LANGUAGE:
			Loc.toggle_lang()  # язык обновит экран сам через сигнал language_changed
		Row.PAD_P1:
			GameSettings.cycle_pad_slot(1, step)
		Row.PAD_P2:
			GameSettings.cycle_pad_slot(2, step)
		_:
			return
	# Щелчок интерфейса звучит уже с новой громкостью SFX — сразу слышно, что изменилось.
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	_refresh_values()
	_rebuild_controls_card()


func _activate(row: int) -> void:
	match row:
		Row.RESET:
			GameSettings.reset_to_defaults(get_window())
			CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
			refresh()
		Row.BACK:
			_go_back()
		Row.MUSIC, Row.SFX:
			pass  # у громкости нет «выбора» — только ◀ ▶
		_:
			_change(row, 1)


func _go_back() -> void:
	CombatEvents.ui_sfx_requested.emit(&"ui_back")
	back_requested.emit()


func _on_row_hovered(row: int) -> void:
	if _selected == row:
		return
	_selected = row
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	_refresh_selection()


func _on_row_gui_input(event: InputEvent, row: int) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_selected = row
			_refresh_selection()
			_activate(row)
			accept_event()


func _on_arrow_gui_input(event: InputEvent, row: int, step: int) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_selected = row
			_refresh_selection()
			_change(row, step)
			accept_event()


# =====================================================================
#  ОБНОВЛЕНИЕ ЭКРАНА
# =====================================================================

func _refresh_texts() -> void:
	_title_label.text = Loc.tr_pair("SETTINGS", "НАСТРОЙКИ")
	_back_btn.text = Loc.tr_pair("< BACK", "< НАЗАД")
	_options_title.text = Loc.tr_pair("OPTIONS", "ПАРАМЕТРЫ")
	_controls_title.text = Loc.tr_pair("CONTROLS", "УПРАВЛЕНИЕ")
	var names: Array[String] = [
		Loc.tr_pair("MUSIC VOLUME", "МУЗЫКА"),
		Loc.tr_pair("SFX VOLUME", "ЗВУКИ БОЯ"),
		Loc.tr_pair("WINDOW", "ОКНО"),
		Loc.tr_pair("LANGUAGE", "ЯЗЫК"),
		Loc.tr_pair("P1 GAMEPAD", "ГЕЙМПАД P1"),
		Loc.tr_pair("P2 GAMEPAD", "ГЕЙМПАД P2"),
		Loc.tr_pair("RESET TO DEFAULTS", "СБРОСИТЬ НАСТРОЙКИ"),
		Loc.tr_pair("BACK", "НАЗАД"),
	]
	for i: int in range(_row_names.size()):
		_row_names[i].text = names[i]
	_footer_label.text = Loc.tr_pair(
		"W/S or D-Pad: Choose   •   A/D or Arrows: Change   •   Esc / B: Back   •   Saved automatically",
		"W/S или крестовина: Пункт   •   A/D или Стрелки: Значение   •   Esc / B: Назад   •   Сохраняется само"
	)


func _refresh_values() -> void:
	_music_bar.value = GameSettings.get_music_level()
	_sfx_bar.value = GameSettings.get_sfx_level()
	_row_values[Row.MUSIC].text = "%d%%" % (GameSettings.get_music_level() * 100 / GameSettings.VOLUME_STEPS)
	_row_values[Row.SFX].text = "%d%%" % (GameSettings.get_sfx_level() * 100 / GameSettings.VOLUME_STEPS)
	_row_values[Row.WINDOW].text = _window_title(GameSettings.get_window_preset())
	_row_values[Row.LANGUAGE].text = Loc.tr_pair("ENGLISH", "РУССКИЙ")
	for player_id: int in [1, 2]:
		var value_lbl: Label = _row_values[Row.PAD_P1 if player_id == 1 else Row.PAD_P2]
		var slot: int = GameSettings.get_pad_slot(player_id)
		if slot == GameSettings.PAD_OFF:
			value_lbl.text = Loc.tr_pair("KEYBOARD ONLY", "ТОЛЬКО КЛАВИАТУРА")
			value_lbl.add_theme_color_override(&"font_color", ArcadeStyle.TEXT_DIM)
		elif GamepadBindings.device_for_slot(slot) >= 0:
			value_lbl.text = "PAD %d  [OK]" % (slot + 1)
			value_lbl.add_theme_color_override(&"font_color", ArcadeStyle.PAD_XBOX_A)
		else:
			value_lbl.text = "PAD %d  %s" % [slot + 1, Loc.tr_pair("(NOT FOUND)", "(НЕТ)")]
			value_lbl.add_theme_color_override(&"font_color", ArcadeStyle.GOLD_DEEP)
	_pads_info_label.text = _pads_info_text()


func _refresh_selection() -> void:
	for i: int in range(_row_panels.size()):
		var selected: bool = (i == _selected)
		var box: StyleBoxFlat
		if selected:
			box = ArcadeStyle.make_button_box(Color(ArcadeStyle.NAVY_LIGHT, 0.98), ArcadeStyle.GOLD, 1, Color(ArcadeStyle.GOLD, 0.3), 0.2)
		else:
			box = ArcadeStyle.make_button_box(Color(ArcadeStyle.NAVY_PANEL, 0.75), Color(ArcadeStyle.METAL_MID, 0.3), 1, Color(0.0, 0.0, 0.0, 0.0), 0.2)
		box.content_margin_left = 8.0
		box.content_margin_right = 8.0
		box.content_margin_top = 1.0
		box.content_margin_bottom = 1.0
		_row_panels[i].add_theme_stylebox_override(&"panel", box)
		_row_names[i].add_theme_color_override(&"font_color", ArcadeStyle.GOLD_LIGHT if selected else ArcadeStyle.TEXT_MAIN)
		for k: int in range(2):
			var arrow: InputGlyph = _row_arrows[i * 2 + k]
			if arrow != null:
				arrow.set_glyph_color(ArcadeStyle.GOLD if selected else Color(ArcadeStyle.METAL_MID, 0.6))
	_music_bar.highlighted = (_selected == Row.MUSIC)
	_sfx_bar.highlighted = (_selected == Row.SFX)


func _window_title(preset: GameSettings.WindowPreset) -> String:
	if OS.has_feature("web"):
		return (
			Loc.tr_pair("FULLSCREEN (F11)", "ПОЛНЫЙ ЭКРАН (F11)")
			if preset == GameSettings.WindowPreset.FULLSCREEN
			else Loc.tr_pair("BROWSER TAB", "ВКЛАДКА БРАУЗЕРА")
		)
	match preset:
		GameSettings.WindowPreset.HD_720:
			return "1280×720  (720p)"
		GameSettings.WindowPreset.HD_900:
			return "1600×900  (900p)"
		GameSettings.WindowPreset.FHD_1080:
			return "1920×1080  (1080p)"
		_:
			return Loc.tr_pair("FULLSCREEN", "ПОЛНЫЙ ЭКРАН")


## «PAD 1: XBOX SERIES CONTROLLER → P1» — какой контроллер найден и кому он отдан.
func _pads_info_text() -> String:
	var lines: PackedStringArray = PackedStringArray([Loc.tr_pair("CONNECTED GAMEPADS:", "ПОДКЛЮЧЕННЫЕ ГЕЙМПАДЫ:")])
	for slot: int in range(GameSettings.PAD_SLOT_COUNT):
		var pad_name: String = GamepadBindings.pad_name_for_slot(slot)
		if pad_name == "":
			lines.append("PAD %d:  —  %s" % [slot + 1, Loc.tr_pair("not connected", "не подключен")])
			continue
		var owners: PackedStringArray = PackedStringArray()
		for player_id: int in [1, 2]:
			if GameSettings.get_pad_slot(player_id) == slot:
				owners.append("P%d" % player_id)
		var owner_text: String = " / ".join(owners) if not owners.is_empty() else Loc.tr_pair("menus only", "только меню")
		lines.append("PAD %d:  %s  ->  %s" % [slot + 1, pad_name.to_upper(), owner_text])
	return "\n".join(lines)


# =====================================================================
#  КАРТОЧКА УПРАВЛЕНИЯ
# =====================================================================

## Таблица «действие -> клавиша P1 / клавиша P2 / кнопка геймпада». Пересобирается при смене языка
## и при подключении другого геймпада (Xbox: Y X B A, PlayStation: △ □ ○ ✕).
func _rebuild_controls_card() -> void:
	for child: Node in _controls_grid.get_children():
		_controls_grid.remove_child(child)
		child.queue_free()
	var ps: bool = GamepadBindings.primary_family() == GamepadBindings.PadFamily.PLAYSTATION

	var corner: Label = _head_cell("", ArcadeStyle.TEXT_DIM)
	corner.custom_minimum_size = Vector2(ACTION_COLUMN_WIDTH, 0.0)
	_controls_grid.add_child(corner)
	_controls_grid.add_child(_head_cell(Loc.tr_pair("P1 KEYS", "КЛАВ. P1"), ArcadeStyle.P1_ACCENT.lightened(0.2)))
	_controls_grid.add_child(_head_cell(Loc.tr_pair("P2 KEYS", "КЛАВ. P2"), ArcadeStyle.P2_ACCENT.lightened(0.2)))
	_controls_grid.add_child(_head_cell("PAD (PS)" if ps else "PAD (XBOX)", ArcadeStyle.GOLD))

	_add_control_row(Loc.tr_pair("MOVE", "ДВИЖЕНИЕ"), "WASD", "P2_ARROWS", [InputGlyph.make_dpad(11.0), _chip(Loc.tr_pair("STICK", "СТИК"), ArcadeStyle.PAD_SHOULDER)])
	_add_control_row(Loc.tr_pair("HIGH PUNCH", "РУКА ВЕРХ"), "F", "Num 4", [_pad_chip(GamepadBindings.BUTTONS["hp"], ps)])
	_add_control_row(Loc.tr_pair("LOW PUNCH", "РУКА НИЗ"), "G", "Num 5", [_pad_chip(GamepadBindings.BUTTONS["lp"], ps)])
	_add_control_row(Loc.tr_pair("HIGH KICK", "НОГА ВЕРХ"), "R", "Num 7", [_pad_chip(GamepadBindings.BUTTONS["hk"], ps)])
	_add_control_row(Loc.tr_pair("LOW KICK", "НОГА НИЗ"), "T", "Num 8", [_pad_chip(GamepadBindings.BUTTONS["lk"], ps)])
	_add_control_row(Loc.tr_pair("BLOCK", "БЛОК"), "Space", "Num 0", [_pad_chip(GamepadBindings.BUTTONS["blk"], ps), _chip("R2" if ps else "RT", ArcadeStyle.PAD_SHOULDER)])
	_add_control_row(Loc.tr_pair("OVERDRIVE", "ОВЕРДРАЙВ"), "F + G", "4 + 5", [_pad_chip(GamepadBindings.BUTTONS[GamepadBindings.SUPER_SUFFIX], ps)])
	_add_control_row(Loc.tr_pair("PAUSE", "ПАУЗА"), "Esc", "Esc", [_chip(InputGlyph.pad_caption(JOY_BUTTON_START, ps), ArcadeStyle.PAD_SHOULDER)])

	var ok_btn: String = InputGlyph.pad_caption(JOY_BUTTON_A, ps)
	var back_btn: String = InputGlyph.pad_caption(JOY_BUTTON_B, ps)
	var alt_btn: String = InputGlyph.pad_caption(JOY_BUTTON_X, ps)
	var od_btn: String = InputGlyph.pad_caption(JOY_BUTTON_LEFT_SHOULDER, ps)
	var od_pair: String = "%s + %s" % [InputGlyph.pad_caption(JOY_BUTTON_Y, ps), InputGlyph.pad_caption(JOY_BUTTON_X, ps)]
	_controls_hint_label.text = Loc.tr_pair(
		"%s = %s (both punches at once)\nMenus on a pad: %s OK • %s back • %s fighter color\n[F9] music on/off  •  [F11] / [Alt+Enter] fullscreen",
		"%s = %s (обе руки сразу)\nМеню с геймпада: %s ОК • %s назад • %s цвет бойца\n[F9] музыка вкл/выкл  •  [F11] / [Alt+Enter] полный экран"
	) % [od_btn, od_pair, ok_btn, back_btn, alt_btn]


func _add_control_row(title: String, p1_key: String, p2_key: String, pad_chips: Array) -> void:
	var title_lbl: Label = ArcadeStyle.make_label(title, 6, ArcadeStyle.TEXT_MAIN, 1)
	title_lbl.custom_minimum_size = Vector2(ACTION_COLUMN_WIDTH, 0.0)
	title_lbl.clip_text = true
	_controls_grid.add_child(title_lbl)
	_controls_grid.add_child(_key_cell(p1_key))
	_controls_grid.add_child(_key_cell(p2_key))
	var pad_cell: HBoxContainer = HBoxContainer.new()
	pad_cell.add_theme_constant_override(&"separation", 2)
	pad_cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for chip: Control in pad_chips:
		pad_cell.add_child(chip)
	_controls_grid.add_child(pad_cell)


func _head_cell(text: String, color: Color) -> Label:
	var lbl: Label = ArcadeStyle.make_label(text, 6, color, 1)
	lbl.clip_text = true
	return lbl


## Клавиша-«колпачок»: темная плашка со светлым текстом.
func _key_cell(text: String) -> HBoxContainer:
	var cell: HBoxContainer = HBoxContainer.new()
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if text == "P2_ARROWS":
		cell.add_theme_constant_override(&"separation", 1)
		for dir: Vector2i in [Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN, Vector2i.RIGHT]:
			cell.add_child(InputGlyph.make_arrow(dir, 9.5))
		return cell
	cell.add_child(_chip(text, ArcadeStyle.NAVY_LIGHT))
	return cell


func _chip(text: String, color: Color) -> Control:
	return ArcadeStyle.make_chip(text, color, 6)


func _pad_chip(button: int, ps: bool) -> Control:
	if ps and (button == JOY_BUTTON_A or button == JOY_BUTTON_B or button == JOY_BUTTON_X or button == JOY_BUTTON_Y):
		return InputGlyph.make_ps_button(button, 11.0)
	return _chip(InputGlyph.pad_caption(button, ps), ArcadeStyle.pad_button_color(button, ps))


# =====================================================================
#  ПОСТРОЕНИЕ ЭКРАНА
# =====================================================================

func _build_ui() -> void:
	var backdrop: CyberGridBackdrop = CyberGridBackdrop.new()
	backdrop.opacity = 0.92
	add_child(backdrop)

	_title_label = ArcadeStyle.make_label("", 13, Color.WHITE, 3)
	_title_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_title_label.offset_left = 80.0
	_title_label.offset_right = -80.0
	_title_label.offset_top = 4.0
	_title_label.offset_bottom = 23.0
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_title_label)
	ArcadeStyle.apply_text_gradient(_title_label)

	_back_btn = Button.new()
	ArcadeStyle.style_button(_back_btn, false, 8, 0.22)
	_back_btn.mouse_entered.connect(func() -> void: ArcadeStyle.style_button(_back_btn, true, 8, 0.22))
	_back_btn.mouse_exited.connect(func() -> void: ArcadeStyle.style_button(_back_btn, false, 8, 0.22))
	_back_btn.pressed.connect(_go_back)
	add_child(_back_btn)
	_back_btn.position = Vector2(10.0, 5.0)
	_back_btn.size = Vector2(62.0, 16.0)

	_build_options_card()
	_build_controls_card()

	_footer_label = ArcadeStyle.make_label("", 7, ArcadeStyle.TEXT_DIM, 1)
	_footer_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_footer_label.offset_top = -16.0
	_footer_label.offset_bottom = -3.0
	_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_footer_label)


func _build_options_card() -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.position = Vector2(10.0, 28.0)
	panel.size = Vector2(232.0, 222.0)
	panel.add_theme_stylebox_override(&"panel", ArcadeStyle.make_panel_box(ArcadeStyle.P1_ACCENT, 0.9))
	add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 2)
	panel.add_child(vbox)

	_options_title = ArcadeStyle.make_label("", 8, ArcadeStyle.GOLD, 1)
	vbox.add_child(_options_title)

	for row: int in range(Row.size()):
		_build_row(row, vbox)

	var divider: ColorRect = ColorRect.new()
	divider.custom_minimum_size = Vector2(0.0, 1.0)
	divider.color = Color(ArcadeStyle.P1_ACCENT, 0.35)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(divider)

	_pads_info_label = ArcadeStyle.make_label("", 6, ArcadeStyle.TEXT_DIM, 1)
	_pads_info_label.clip_text = true
	_pads_info_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vbox.add_child(_pads_info_label)


func _build_row(row: int, parent: VBoxContainer) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(0.0, ROW_HEIGHT)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_entered.connect(_on_row_hovered.bind(row))
	panel.gui_input.connect(_on_row_gui_input.bind(row))
	parent.add_child(panel)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override(&"separation", 3)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(hbox)

	var name_lbl: Label = ArcadeStyle.make_label("", 7, ArcadeStyle.TEXT_MAIN, 1)
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.clip_text = true
	hbox.add_child(name_lbl)
	_row_panels.append(panel)
	_row_names.append(name_lbl)

	if row == Row.RESET or row == Row.BACK:
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_row_values.append(null)
		_row_arrows.append_array([null, null])
		return

	name_lbl.custom_minimum_size = Vector2(NAME_WIDTH, 0.0)
	var left_arrow: InputGlyph = _make_arrow(row, -1)
	hbox.add_child(left_arrow)

	var value_box: HBoxContainer = HBoxContainer.new()
	value_box.custom_minimum_size = Vector2(VALUE_WIDTH, 0.0)
	value_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_box.alignment = BoxContainer.ALIGNMENT_CENTER
	value_box.add_theme_constant_override(&"separation", 4)
	value_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(value_box)

	var value_lbl: Label = ArcadeStyle.make_label("", 7, ArcadeStyle.NEON_CYAN, 1)
	value_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value_lbl.clip_text = true
	value_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	if row == Row.MUSIC or row == Row.SFX:
		var bar: ArcadeStepBar = ArcadeStepBar.new()
		bar.steps = GameSettings.VOLUME_STEPS
		bar.custom_minimum_size = BAR_SIZE
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.value_picked.connect(func(level: int) -> void: _on_bar_picked(row, level))
		value_box.add_child(bar)
		value_lbl.custom_minimum_size = Vector2(24.0, 0.0)
		value_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if row == Row.MUSIC:
			_music_bar = bar
		else:
			_sfx_bar = bar
	else:
		value_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value_box.add_child(value_lbl)
	_row_values.append(value_lbl)

	var right_arrow: InputGlyph = _make_arrow(row, 1)
	hbox.add_child(right_arrow)
	_row_arrows.append_array([left_arrow, right_arrow])


func _make_arrow(row: int, step: int) -> InputGlyph:
	var arrow: InputGlyph = InputGlyph.make_chevron(step, 9.0, ArcadeStyle.GOLD)
	arrow.custom_minimum_size = Vector2(10.0, 12.0)
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arrow.mouse_filter = Control.MOUSE_FILTER_STOP
	arrow.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	arrow.gui_input.connect(_on_arrow_gui_input.bind(row, step))
	return arrow


func _on_bar_picked(row: int, level: int) -> void:
	_selected = row
	_refresh_selection()
	var current: int = GameSettings.get_music_level() if row == Row.MUSIC else GameSettings.get_sfx_level()
	_change(row, level - current)


func _build_controls_card() -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.position = Vector2(248.0, 28.0)
	panel.size = Vector2(222.0, 222.0)
	panel.add_theme_stylebox_override(&"panel", ArcadeStyle.make_panel_box(ArcadeStyle.GOLD_DEEP, 0.9))
	add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 3)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)

	_controls_title = ArcadeStyle.make_label("", 8, ArcadeStyle.GOLD, 1)
	vbox.add_child(_controls_title)

	_controls_grid = GridContainer.new()
	_controls_grid.columns = 4
	_controls_grid.add_theme_constant_override(&"h_separation", 4)
	_controls_grid.add_theme_constant_override(&"v_separation", 2)
	_controls_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_controls_grid)

	var divider: ColorRect = ColorRect.new()
	divider.custom_minimum_size = Vector2(0.0, 1.0)
	divider.color = Color(ArcadeStyle.GOLD, 0.3)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(divider)

	_controls_hint_label = ArcadeStyle.make_label("", 6, ArcadeStyle.TEXT_DIM, 1)
	_controls_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_controls_hint_label)
