class_name StageSelectPanel
extends Control
## Экран выбора арены STAGE SELECT (Шаг 10.2): идет после выбора бойцов, перед VS-заставкой.
##
## Большое превью выбранной арены + ряд карточек всех арен и «? RANDOM».
## Управление: A/D или ←/→ — выбор, F / Enter / Num4 — подтвердить, Esc / G — назад к выбору бойцов.

signal stage_confirmed(stage: StageData)
signal back_requested()

const CARD_SIZE: Vector2 = Vector2(58.0, 44.0)
const RANDOM_SLIDE_SEC: float = 0.22

var _stages: Array[StageData] = []
var _index: int = 0
var _subtitle_text: String = ""
var _random_slide_time: float = 0.0
var _random_slide_index: int = 0

var _back_btn: Button
var _title_label: Label
var _preview_rect: TextureRect
var _name_label: Label
var _location_label: Label
var _cards_row: HBoxContainer
var _cards: Array[PanelContainer] = []
var _card_labels: Array[Label] = []
var _footer_label: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	_build_ui()
	CombatEvents.language_changed.connect(_on_language_changed)


func open_select(stages: Array[StageData], subtitle: String) -> void:
	_stages = stages
	_subtitle_text = subtitle
	_index = clampi(_index, 0, _stages.size())
	_rebuild_cards()
	_refresh()
	visible = true


func _process(delta: float) -> void:
	if not visible or not _is_random_selected() or _stages.is_empty():
		return
	_random_slide_time += delta
	if _random_slide_time >= RANDOM_SLIDE_SEC:
		_random_slide_time = 0.0
		_random_slide_index = (_random_slide_index + 1) % _stages.size()
		_preview_rect.texture = _stages[_random_slide_index].get_preview()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_A, KEY_LEFT:
			_move(-1)
		KEY_D, KEY_RIGHT:
			_move(1)
		KEY_F, KEY_ENTER, KEY_KP_ENTER, KEY_KP_4:
			_confirm()
		KEY_ESCAPE, KEY_G, KEY_KP_5:
			CombatEvents.ui_sfx_requested.emit(&"ui_back")
			back_requested.emit()
		_:
			return
	get_viewport().set_input_as_handled()


func _move(step: int) -> void:
	var count: int = _stages.size() + 1
	_index = (_index + step + count) % count
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	_refresh()


func _confirm() -> void:
	if _stages.is_empty():
		return
	var chosen: StageData
	if _is_random_selected():
		chosen = _stages[randi() % _stages.size()]
	else:
		chosen = _stages[_index]
	CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
	stage_confirmed.emit(chosen)


func _is_random_selected() -> bool:
	return _index >= _stages.size()


func _on_language_changed(_lang: StringName) -> void:
	_refresh_static_texts()
	for i: int in range(_card_labels.size()):
		if i < _stages.size():
			_card_labels[i].text = Loc.stage_name(_stages[i])
		else:
			_card_labels[i].text = Loc.tr_pair("RANDOM", "СЛУЧАЙНО")
	_refresh()


func _refresh_static_texts() -> void:
	if _back_btn != null:
		_back_btn.text = Loc.tr_pair("< BACK", "< НАЗАД")
	if _footer_label != null:
		_footer_label.text = Loc.tr_pair(
			"A / D or Arrows: Select     F / Enter / Click: Confirm     Esc: Back to Fighters",
			"A / D или Стрелки: Выбор     F / Enter / Клик: Подтвердить     Esc: К бойцам"
		)


func _refresh() -> void:
	_refresh_static_texts()
	_title_label.text = "%s   •   %s" % [Loc.tr_pair("SELECT STAGE", "ВЫБОР АРЕНЫ"), _subtitle_text]
	if _is_random_selected():
		_name_label.text = Loc.tr_pair("?  RANDOM  ?", "?  СЛУЧАЙНО  ?")
		_location_label.text = Loc.tr_pair("LET THE OFFICE GODS DECIDE", "ПУСТЬ РЕШАТ БОГИ ОФИСА")
		_random_slide_time = 0.0
		if not _stages.is_empty():
			_preview_rect.texture = _stages[_random_slide_index % _stages.size()].get_preview()
	elif not _stages.is_empty():
		var stage: StageData = _stages[_index]
		_name_label.text = Loc.stage_name(stage)
		_location_label.text = Loc.stage_location(stage)
		_preview_rect.texture = stage.get_preview()
	for i: int in range(_cards.size()):
		var selected: bool = (i == _index)
		var st: StyleBoxFlat = ArcadeStyle.make_panel_box(ArcadeStyle.GOLD if selected else Color(ArcadeStyle.METAL_MID, 0.7), 0.95, selected)
		st.set_content_margin_all(2.0)
		if selected:
			st.set_border_width_all(2)
		_cards[i].add_theme_stylebox_override(&"panel", st)


# =====================================================================
#  ПОСТРОЕНИЕ
# =====================================================================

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

	_title_label = ArcadeStyle.make_label("", 12, Color.WHITE, 3)
	_title_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_title_label.offset_left = 76.0
	_title_label.offset_right = -76.0
	_title_label.offset_top = 4.0
	_title_label.offset_bottom = 22.0
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_title_label)
	ArcadeStyle.apply_text_gradient(_title_label)

	var frame: PanelContainer = PanelContainer.new()
	var frame_style: StyleBoxFlat = ArcadeStyle.make_panel_box(ArcadeStyle.GOLD, 1.0)
	frame_style.set_content_margin_all(2.0)
	frame_style.set_border_width_all(2)
	frame.add_theme_stylebox_override(&"panel", frame_style)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	frame.position = Vector2(86.0, 27.0)
	frame.size = Vector2(308.0, 175.0)

	var preview_box: Control = Control.new()
	preview_box.custom_minimum_size = Vector2(304.0, 171.0)
	preview_box.clip_contents = true
	preview_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(preview_box)

	_preview_rect = TextureRect.new()
	_preview_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_preview_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_preview_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_box.add_child(_preview_rect)

	var caption: Panel = Panel.new()
	caption.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	caption.offset_top = -38.0
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var caption_style: StyleBoxFlat = StyleBoxFlat.new()
	caption_style.bg_color = Color(ArcadeStyle.NAVY_DEEP, 0.72)
	caption_style.border_color = Color(ArcadeStyle.GOLD, 0.8)
	caption_style.border_width_top = 1
	caption.add_theme_stylebox_override(&"panel", caption_style)
	preview_box.add_child(caption)

	_name_label = ArcadeStyle.make_label("", 17, Color.WHITE, 4)
	_name_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_name_label.offset_top = 1.0
	_name_label.offset_bottom = 24.0
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.add_child(_name_label)
	ArcadeStyle.apply_text_gradient(_name_label)

	_location_label = ArcadeStyle.make_label("", 7, ArcadeStyle.NEON_CYAN, 2)
	_location_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_location_label.offset_top = -14.0
	_location_label.offset_bottom = -2.0
	_location_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_child(_location_label)

	_cards_row = HBoxContainer.new()
	_cards_row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_cards_row.offset_top = -64.0
	_cards_row.offset_bottom = -18.0
	_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_row.add_theme_constant_override(&"separation", 5)
	add_child(_cards_row)

	_footer_label = ArcadeStyle.make_label("", 7, ArcadeStyle.TEXT_DIM, 1)
	_footer_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_footer_label.offset_top = -15.0
	_footer_label.offset_bottom = -3.0
	_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_footer_label)
	_refresh_static_texts()


func _rebuild_cards() -> void:
	for child: Node in _cards_row.get_children():
		_cards_row.remove_child(child)
		child.queue_free()
	_cards.clear()
	_card_labels.clear()
	for i: int in range(_stages.size() + 1):
		var is_random: bool = (i == _stages.size())
		var card: PanelContainer = PanelContainer.new()
		card.custom_minimum_size = CARD_SIZE
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		var idx: int = i
		card.mouse_entered.connect(func() -> void:
			if _index != idx:
				_index = idx
				CombatEvents.ui_sfx_requested.emit(&"ui_move")
				_refresh()
		)
		card.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton:
				var mb: InputEventMouseButton = ev as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
					_index = idx
					_refresh()
					_confirm()
		)

		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.add_theme_constant_override(&"separation", 1)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(vbox)

		if is_random:
			var q: Label = ArcadeStyle.make_label("?", 20, Color.WHITE, 3)
			q.custom_minimum_size = Vector2(54.0, 30.0)
			q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			vbox.add_child(q)
			ArcadeStyle.apply_text_gradient(q)
		else:
			var thumb: TextureRect = TextureRect.new()
			thumb.texture = _stages[i].get_preview()
			thumb.custom_minimum_size = Vector2(54.0, 30.0)
			thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vbox.add_child(thumb)

		var card_title_str: String = Loc.tr_pair("RANDOM", "СЛУЧАЙНО") if is_random else Loc.stage_name(_stages[i])
		var title: Label = ArcadeStyle.make_label(card_title_str, 5, ArcadeStyle.TEXT_MAIN, 1)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.clip_text = true
		vbox.add_child(title)

		_cards_row.add_child(card)
		_cards.append(card)
		_card_labels.append(title)
