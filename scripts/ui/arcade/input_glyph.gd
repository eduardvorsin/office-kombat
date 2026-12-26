class_name InputGlyph
extends Control
## Иконка одного элемента ввода для Move List и подсказки Фаталити (Шаг 9.1):
##   • стрелка направления (8 сторон: ↓ ↘ → ...),
##   • круглая аркадная кнопка с цветом как на Neo Geo (G — красная LP, T — желтая LK, F — зеленая HP, R — синяя HK),
##   • «пилюля» SPACE для блока, знак «+» и текстовая метка (AIR).
##
## Всё рисуется кодом в _draw() — не нужны PNG-иконки, и они остаются четкими в любом разрешении окна.
## Статические фабрики build_sequence() / build_for_move() собирают из данных MoveData готовую строку иконок.

enum Kind { ARROW, BUTTON, PILL, PLUS, TAG, CHEVRON, DPAD }

## Чьи клавиши подписывать на кнопках: клавиатура P1 / P2 или геймпад (Шаг 11.1) в подписях Xbox / PlayStation.
enum KeySet { P1, P2, PAD_XBOX, PAD_PS }

const DEFAULT_SIZE: float = 11.0

var kind: Kind = Kind.ARROW
## Экранное направление стрелки (Vector2i.RIGHT, Vector2i(1, 1) = ↘ и т.д.; ось Y смотрит вниз).
var direction: Vector2i = Vector2i.RIGHT
var caption: String = ""
var color: Color = ArcadeStyle.GOLD
var glyph_size: float = DEFAULT_SIZE
var ps_button: int = JOY_BUTTON_INVALID


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# =====================================================================
#  ФАБРИКИ
# =====================================================================

static func make_arrow(dir: Vector2i, p_size: float = DEFAULT_SIZE) -> InputGlyph:
	var g: InputGlyph = InputGlyph.new()
	g.kind = Kind.ARROW
	g.direction = dir
	g.glyph_size = p_size
	g.custom_minimum_size = Vector2(p_size, p_size)
	return g


static func make_button(token: MoveData.InputToken, key_set: KeySet, p_size: float = DEFAULT_SIZE) -> InputGlyph:
	var g: InputGlyph = InputGlyph.new()
	if key_set == KeySet.PAD_PS:
		var pad_btn: int = token_pad_button(token)
		if pad_btn == JOY_BUTTON_A or pad_btn == JOY_BUTTON_B or pad_btn == JOY_BUTTON_X or pad_btn == JOY_BUTTON_Y:
			g.kind = Kind.BUTTON
			g.ps_button = pad_btn
			g.caption = ""
			g.color = button_color(token, key_set)
			g.glyph_size = p_size
			g.custom_minimum_size = Vector2(p_size, p_size)
			return g
	g.caption = key_caption(token, key_set)
	g.color = button_color(token, key_set)
	g.glyph_size = p_size
	if g.caption.length() > 2:
		g.kind = Kind.PILL
		g.custom_minimum_size = Vector2(p_size * 2.6, p_size)
	else:
		g.kind = Kind.BUTTON
		g.custom_minimum_size = Vector2(p_size, p_size)
	return g


static func make_ps_button(button: int, p_size: float = DEFAULT_SIZE) -> InputGlyph:
	var g: InputGlyph = InputGlyph.new()
	g.kind = Kind.BUTTON
	g.ps_button = button
	g.color = ArcadeStyle.pad_button_color(button, true)
	g.glyph_size = p_size
	g.custom_minimum_size = Vector2(p_size, p_size)
	return g


static func make_chevron(dir_x: int, p_size: float = 9.0, p_color: Color = ArcadeStyle.GOLD) -> InputGlyph:
	var g: InputGlyph = InputGlyph.new()
	g.kind = Kind.CHEVRON
	g.direction = Vector2i(1 if dir_x >= 0 else -1, 0)
	g.color = p_color
	g.glyph_size = p_size
	g.custom_minimum_size = Vector2(p_size, p_size)
	return g


static func make_dpad(p_size: float = DEFAULT_SIZE) -> InputGlyph:
	var g: InputGlyph = InputGlyph.new()
	g.kind = Kind.DPAD
	g.glyph_size = p_size
	g.custom_minimum_size = Vector2(p_size, p_size)
	return g


func set_glyph_color(new_color: Color) -> void:
	if color == new_color:
		return
	color = new_color
	queue_redraw()


static func make_plus(p_size: float = DEFAULT_SIZE) -> InputGlyph:
	var g: InputGlyph = InputGlyph.new()
	g.kind = Kind.PLUS
	g.glyph_size = p_size
	g.custom_minimum_size = Vector2(p_size * 0.7, p_size)
	return g


static func make_tag(text: String, tag_color: Color, p_size: float = DEFAULT_SIZE) -> InputGlyph:
	var g: InputGlyph = InputGlyph.new()
	g.kind = Kind.TAG
	g.caption = text
	g.color = tag_color
	g.glyph_size = p_size
	g.custom_minimum_size = Vector2(p_size * (0.55 * float(text.length()) + 0.6), p_size)
	return g


## Строит строку иконок из последовательности токенов: [DOWN, FORWARD, LP] -> ↓ → + G.
## facing_dir: 1 — боец смотрит вправо (FORWARD = →), -1 — влево (FORWARD = ←).
static func build_sequence(tokens: Array[MoveData.InputToken], key_set: KeySet, facing_dir: int = 1, p_size: float = DEFAULT_SIZE) -> HBoxContainer:
	var row: HBoxContainer = _make_row()
	var prev_was_direction: bool = false
	var prev_was_button: bool = false
	for tok: MoveData.InputToken in tokens:
		if is_direction_token(tok):
			row.add_child(make_arrow(token_to_screen_dir(tok, facing_dir), p_size))
			prev_was_direction = true
			prev_was_button = false
		elif tok != MoveData.InputToken.NEUTRAL:
			# «+» между направлением и кнопкой и между кнопками одного аккорда (классическая нотация).
			if prev_was_direction or prev_was_button:
				row.add_child(make_plus(p_size))
			row.add_child(make_button(tok, key_set, p_size))
			prev_was_direction = false
			prev_was_button = true
	return row


## Строка иконок для любого MoveData: спецприем (последовательность), супер (аккорд кнопок)
## или нормал (стойка/направление + кнопка-триггер).
static func build_for_move(move: MoveData, key_set: KeySet, facing_dir: int = 1, p_size: float = DEFAULT_SIZE) -> HBoxContainer:
	if move.has_motion_sequence():
		return build_sequence(move.input_sequence, key_set, facing_dir, p_size)

	var tokens: Array[MoveData.InputToken] = []
	if move.has_chord_input():
		for flag: int in [InputFrame.ButtonFlag.HP, InputFrame.ButtonFlag.LP, InputFrame.ButtonFlag.HK, InputFrame.ButtonFlag.LK, InputFrame.ButtonFlag.BLK]:
			if move.chord_buttons_mask & flag:
				tokens.append(button_flag_to_token(flag))
		return build_sequence(tokens, key_set, facing_dir, p_size)

	var prefix_tag: String = ""
	match move.required_stance:
		MoveData.RequiredStance.CROUCHING:
			tokens.append(MoveData.InputToken.DOWN)
		MoveData.RequiredStance.AIRBORNE:
			prefix_tag = Loc.tr_pair("AIR", "ПРЫЖ")
	if move.required_relative_dir > 0:
		tokens.append(MoveData.InputToken.FORWARD)
	elif move.required_relative_dir < 0:
		tokens.append(MoveData.InputToken.BACK)
	tokens.append(button_flag_to_token(move.trigger_button))

	var row: HBoxContainer = build_sequence(tokens, key_set, facing_dir, p_size)
	if prefix_tag != "":
		var tag: InputGlyph = make_tag(prefix_tag, ArcadeStyle.NEON_CYAN, p_size)
		row.add_child(tag)
		row.move_child(tag, 0)
		var plus: InputGlyph = make_plus(p_size)
		row.add_child(plus)
		row.move_child(plus, 1)
	return row


# =====================================================================
#  СЛОВАРИ ТОКЕНОВ
# =====================================================================

static func is_direction_token(tok: MoveData.InputToken) -> bool:
	return tok >= MoveData.InputToken.FORWARD and tok <= MoveData.InputToken.UP_BACK


## Относительный токен (FORWARD/BACK) -> экранное направление с учетом того, куда смотрит боец.
static func token_to_screen_dir(tok: MoveData.InputToken, facing_dir: int) -> Vector2i:
	var f: int = 1 if facing_dir >= 0 else -1
	match tok:
		MoveData.InputToken.FORWARD:
			return Vector2i(f, 0)
		MoveData.InputToken.BACK:
			return Vector2i(-f, 0)
		MoveData.InputToken.UP:
			return Vector2i(0, -1)
		MoveData.InputToken.DOWN:
			return Vector2i(0, 1)
		MoveData.InputToken.DOWN_FORWARD:
			return Vector2i(f, 1)
		MoveData.InputToken.DOWN_BACK:
			return Vector2i(-f, 1)
		MoveData.InputToken.UP_FORWARD:
			return Vector2i(f, -1)
		MoveData.InputToken.UP_BACK:
			return Vector2i(-f, -1)
		_:
			return Vector2i.ZERO


static func button_flag_to_token(flag: int) -> MoveData.InputToken:
	match flag:
		InputFrame.ButtonFlag.HP:
			return MoveData.InputToken.HP
		InputFrame.ButtonFlag.LP:
			return MoveData.InputToken.LP
		InputFrame.ButtonFlag.HK:
			return MoveData.InputToken.HK
		InputFrame.ButtonFlag.LK:
			return MoveData.InputToken.LK
		InputFrame.ButtonFlag.BLK:
			return MoveData.InputToken.BLK
		_:
			return MoveData.InputToken.NEUTRAL


## Какие иконки показать игроку: клавиши его раскладки или кнопки геймпада, если он сейчас играет на паде.
## player_id = 0 — локальный игрок онлайна (играет любой раскладкой и любым своим геймпадом).
static func key_set_for(player_id: int, keyboard_set: KeySet) -> KeySet:
	var pad_player: int = player_id
	if player_id == 0:
		pad_player = 1 if GamepadBindings.is_using_pad(1) else 2
	if not GamepadBindings.is_using_pad(pad_player):
		return keyboard_set
	var device: int = GamepadBindings.device_for_player(pad_player)
	if GamepadBindings.pad_family(device) == GamepadBindings.PadFamily.PLAYSTATION:
		return KeySet.PAD_PS
	return KeySet.PAD_XBOX


static func is_pad_set(key_set: KeySet) -> bool:
	return key_set == KeySet.PAD_XBOX or key_set == KeySet.PAD_PS


## Подпись на кнопке: клавиша P1 (F G R T SPACE), P2 (Numpad 4 5 7 8 0) или кнопка геймпада (Y X B A RB).
static func key_caption(tok: MoveData.InputToken, key_set: KeySet) -> String:
	if is_pad_set(key_set):
		return pad_caption(token_pad_button(tok), key_set == KeySet.PAD_PS)
	var p2: bool = (key_set == KeySet.P2)
	match tok:
		MoveData.InputToken.HP:
			return "4" if p2 else "F"
		MoveData.InputToken.LP:
			return "5" if p2 else "G"
		MoveData.InputToken.HK:
			return "7" if p2 else "R"
		MoveData.InputToken.LK:
			return "8" if p2 else "T"
		MoveData.InputToken.BLK:
			return "0" if p2 else "SPACE"
		_:
			return "?"


## Кнопка геймпада, на которой висит удар (раскладка из GamepadBindings.BUTTONS).
static func token_pad_button(tok: MoveData.InputToken) -> int:
	match tok:
		MoveData.InputToken.HP:
			return GamepadBindings.BUTTONS["hp"]
		MoveData.InputToken.LP:
			return GamepadBindings.BUTTONS["lp"]
		MoveData.InputToken.HK:
			return GamepadBindings.BUTTONS["hk"]
		MoveData.InputToken.LK:
			return GamepadBindings.BUTTONS["lk"]
		MoveData.InputToken.BLK:
			return GamepadBindings.BUTTONS["blk"]
		_:
			return JOY_BUTTON_INVALID


## Подпись кнопки геймпада (без редких Unicode-символов, которые отсутствуют в Web-шрифте).
## Для круглой кнопки DualSense векторные фигуры рисует _draw_ps_symbol().
static func pad_caption(button: int, playstation: bool) -> String:
	match button:
		JOY_BUTTON_A:
			return "X" if playstation else "A"
		JOY_BUTTON_B:
			return "O" if playstation else "B"
		JOY_BUTTON_X:
			return "SQ" if playstation else "X"
		JOY_BUTTON_Y:
			return "TR" if playstation else "Y"
		JOY_BUTTON_LEFT_SHOULDER:
			return "L1" if playstation else "LB"
		JOY_BUTTON_RIGHT_SHOULDER:
			return "R1" if playstation else "RB"
		JOY_BUTTON_START:
			return "OPTIONS" if playstation else "START"
		_:
			return "?"


## Цвет кнопки: на клавиатуре — цвета Neo Geo по удару, на геймпаде — цвет той кнопки, что у игрока в руках.
static func button_color(tok: MoveData.InputToken, key_set: KeySet) -> Color:
	if is_pad_set(key_set):
		return ArcadeStyle.pad_button_color(token_pad_button(tok), key_set == KeySet.PAD_PS)
	return token_color(tok)


static func token_color(tok: MoveData.InputToken) -> Color:
	match tok:
		MoveData.InputToken.LP:
			return ArcadeStyle.BTN_LP
		MoveData.InputToken.LK:
			return ArcadeStyle.BTN_LK
		MoveData.InputToken.HP:
			return ArcadeStyle.BTN_HP
		MoveData.InputToken.HK:
			return ArcadeStyle.BTN_HK
		_:
			return ArcadeStyle.BTN_BLK


static func _make_row() -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 1)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return row


# =====================================================================
#  РИСОВАНИЕ
# =====================================================================

func _draw() -> void:
	match kind:
		Kind.ARROW:
			_draw_arrow()
		Kind.BUTTON:
			_draw_round_button()
		Kind.PILL:
			_draw_pill()
		Kind.PLUS:
			_draw_plus()
		Kind.TAG:
			_draw_tag()
		Kind.CHEVRON:
			_draw_chevron()
		Kind.DPAD:
			_draw_dpad()


func _draw_arrow() -> void:
	var c: Vector2 = size * 0.5
	var s: float = glyph_size
	# Темная квадратная «клавиша» под стрелкой.
	var key_rect: Rect2 = Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s))
	var key_box: StyleBoxFlat = StyleBoxFlat.new()
	key_box.bg_color = ArcadeStyle.NAVY_PANEL
	key_box.border_color = Color(ArcadeStyle.NEON_CYAN, 0.55)
	key_box.set_border_width_all(1)
	key_box.set_corner_radius_all(2)
	draw_style_box(key_box, key_rect)

	if direction == Vector2i.ZERO:
		return
	# Стрелка «вправо» вокруг (0, 0), затем поворачиваем её на угол направления.
	var base: PackedVector2Array = PackedVector2Array([
		Vector2(0.36, 0.0), Vector2(0.0, -0.32), Vector2(0.0, -0.13), Vector2(-0.34, -0.13),
		Vector2(-0.34, 0.13), Vector2(0.0, 0.13), Vector2(0.0, 0.32),
	])
	var angle: float = Vector2(direction).angle()
	var pts: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in base:
		pts.append(c + (p * s).rotated(angle))
	var outline: PackedVector2Array = ArcadeStyle.inflate(pts, 0.6)
	if outline.size() >= 3:
		draw_colored_polygon(outline, ArcadeStyle.INK)
	ArcadeStyle.fill_gradient(self, pts, ArcadeStyle.GOLD_LIGHT, ArcadeStyle.GOLD, c.y - s * 0.4, c.y + s * 0.4)


func _draw_round_button() -> void:
	var c: Vector2 = size * 0.5
	var r: float = glyph_size * 0.5
	draw_circle(c, r, ArcadeStyle.INK)
	draw_circle(c, r - 0.6, color.darkened(0.4))
	draw_circle(c - Vector2(0.0, r * 0.1), r * 0.78, color)
	draw_circle(c + Vector2(-r * 0.3, -r * 0.38), r * 0.22, Color(1.0, 1.0, 1.0, 0.5))
	if ps_button != JOY_BUTTON_INVALID:
		_draw_ps_symbol(c, r * 0.44, ArcadeStyle.readable_text_on(color))
	else:
		_draw_caption(c, glyph_size * 0.62, ArcadeStyle.readable_text_on(color))


func _draw_ps_symbol(c: Vector2, rad: float, sym_col: Color) -> void:
	var stroke: float = maxf(rad * 0.45, 1.2)
	match ps_button:
		JOY_BUTTON_A:
			draw_line(c + Vector2(-rad, -rad), c + Vector2(rad, rad), sym_col, stroke)
			draw_line(c + Vector2(-rad, rad), c + Vector2(rad, -rad), sym_col, stroke)
		JOY_BUTTON_B:
			draw_arc(c, rad, 0.0, TAU, 16, sym_col, stroke, true)
		JOY_BUTTON_X:
			draw_rect(Rect2(c - Vector2(rad, rad), Vector2(rad * 2.0, rad * 2.0)), sym_col, false, stroke)
		JOY_BUTTON_Y:
			var pts: PackedVector2Array = PackedVector2Array([
				c + Vector2(0.0, -rad),
				c + Vector2(rad, rad * 0.85),
				c + Vector2(-rad, rad * 0.85),
				c + Vector2(0.0, -rad),
			])
			draw_polyline(pts, sym_col, stroke, true)


func _draw_chevron() -> void:
	var c: Vector2 = size * 0.5
	var s: float = minf(glyph_size, minf(size.x, size.y))
	var base: PackedVector2Array = PackedVector2Array([
		Vector2(0.38, 0.0),
		Vector2(-0.30, -0.40),
		Vector2(-0.30, 0.40),
	])
	var angle: float = 0.0 if direction.x >= 0 else PI
	var pts: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in base:
		pts.append(c + (p * s).rotated(angle))
	var outline: PackedVector2Array = ArcadeStyle.inflate(pts, 0.7)
	if outline.size() >= 3:
		draw_colored_polygon(outline, ArcadeStyle.INK)
	if pts.size() >= 3:
		draw_colored_polygon(pts, color)


func _draw_dpad() -> void:
	var s: float = minf(glyph_size, minf(size.x, size.y))
	var c: Vector2 = size * 0.5
	var box_rect: Rect2 = Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s))
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = ArcadeStyle.NAVY_PANEL
	sb.border_color = ArcadeStyle.PAD_SHOULDER.lightened(0.35)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	draw_style_box(sb, box_rect)
	var arm: float = s * 0.30
	var thick: float = maxf(s * 0.22, 2.0)
	draw_rect(Rect2(c.x - arm - 0.5, c.y - thick * 0.5 - 0.5, arm * 2.0 + 1.0, thick + 1.0), ArcadeStyle.INK, true)
	draw_rect(Rect2(c.x - thick * 0.5 - 0.5, c.y - arm - 0.5, thick + 1.0, arm * 2.0 + 1.0), ArcadeStyle.INK, true)
	draw_rect(Rect2(c.x - arm, c.y - thick * 0.5, arm * 2.0, thick), ArcadeStyle.TEXT_MAIN, true)
	draw_rect(Rect2(c.x - thick * 0.5, c.y - arm, thick, arm * 2.0), ArcadeStyle.TEXT_MAIN, true)


func _draw_pill() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, size).grow(-0.3)
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = ArcadeStyle.INK
	box.set_border_width_all(1)
	box.set_corner_radius_all(int(ceilf(glyph_size * 0.5)))
	box.anti_aliasing = true
	draw_style_box(box, rect)
	_draw_caption(size * 0.5, glyph_size * 0.5, ArcadeStyle.readable_text_on(color))


func _draw_plus() -> void:
	var c: Vector2 = size * 0.5
	var arm: float = glyph_size * 0.26
	var t: float = maxf(glyph_size * 0.1, 0.9)
	draw_rect(Rect2(c.x - arm - 0.5, c.y - t * 0.5 - 0.5, arm * 2.0 + 1.0, t + 1.0), ArcadeStyle.INK)
	draw_rect(Rect2(c.x - t * 0.5 - 0.5, c.y - arm - 0.5, t + 1.0, arm * 2.0 + 1.0), ArcadeStyle.INK)
	draw_rect(Rect2(c.x - arm, c.y - t * 0.5, arm * 2.0, t), ArcadeStyle.GOLD)
	draw_rect(Rect2(c.x - t * 0.5, c.y - arm, t, arm * 2.0), ArcadeStyle.GOLD)


func _draw_tag() -> void:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color(color, 0.18)
	box.border_color = color
	box.set_border_width_all(1)
	box.skew = Vector2(0.3, 0.0)
	draw_style_box(box, Rect2(Vector2.ZERO, size).grow(-0.5))
	_draw_caption(size * 0.5, glyph_size * 0.52, color.lightened(0.4))


func _draw_caption(center: Vector2, font_size_f: float, text_color: Color) -> void:
	var font: Font = ArcadeStyle.get_font()
	if font == null:
		font = get_theme_default_font()
	var fs: int = maxi(int(round(font_size_f)), 4)
	# Базовая линия ниже центра примерно на половину высоты заглавной буквы.
	var baseline: Vector2 = Vector2(0.0, center.y + float(fs) * 0.36)
	draw_string_outline(font, baseline, caption, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, 2, Color(ArcadeStyle.INK, 0.7))
	draw_string(font, baseline, caption, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, text_color)
