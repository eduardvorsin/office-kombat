class_name ArcadeStyle
extends RefCounted
## Дизайн-система аркадного UI в стиле KOF 2002 UM (Шаг 9.1): палитра, фабрики стилей и рисование фигур.
##
## Аналогия с фронтендом: это наш `tailwind.config` / design tokens + набор утилит. Экраны (BattleHUD,
## меню, Move List) не придумывают цвета сами, а берут их отсюда — поэтому весь UI выглядит единым,
## а перекрасить игру можно правкой одного файла.
##
## Нижняя часть файла — статические функции рисования (трапеции, ромбы, «стальные» рамки, градиенты),
## которые кастомные контролы (ArcadeGauge, ArcadePortrait, ArcadePlate) вызывают из своего _draw().

const TEXT_SHADER_PATH: String = "res://resources/shaders/arcade_text.gdshader"
const CUSTOM_FONT_PATH: String = "res://assets/fonts/arcade_font.ttf"

# --- База: темно-синяя «кибер-сетка» ---
const NAVY_DEEP: Color = Color("#071432")
const NAVY_PANEL: Color = Color("#0b1c44")
const NAVY_LIGHT: Color = Color("#1a3a7c")
const GRID_LINE: Color = Color(0.28, 0.62, 1.0, 0.16)
const NEON_CYAN: Color = Color("#3fd8ff")
const INK: Color = Color("#02050d")

# --- Неоновое золото (заголовки, таймер, выделение) ---
const GOLD: Color = Color("#ffcc33")
const GOLD_LIGHT: Color = Color("#fff6c2")
const GOLD_DEEP: Color = Color("#e8661a")

# --- Металл рамок ---
const METAL_LIGHT: Color = Color("#f2f5fb")
const METAL_MID: Color = Color("#98a3b8")
const METAL_DARK: Color = Color("#323a4e")

# --- Текст и стороны ---
const TEXT_MAIN: Color = Color("#e8eefc")
const TEXT_DIM: Color = Color(0.7, 0.77, 0.9, 0.82)
const P1_ACCENT: Color = Color("#4ab8ff")
const P2_ACCENT: Color = Color("#ff4f6e")

# --- Шкалы ---
const HP_TOP: Color = Color("#fff47e")
const HP_BOTTOM: Color = Color("#f19a12")
const HP_DANGER_TOP: Color = Color("#ffb08a")
const HP_DANGER_BOTTOM: Color = Color("#e3261c")
const TRAIL_TOP: Color = Color("#ff6a4a")
const TRAIL_BOTTOM: Color = Color("#b3140f")
const GAUGE_BACK_TOP: Color = Color("#10224d")
const GAUGE_BACK_BOTTOM: Color = Color("#040b1f")
const METER_TOP: Color = Color("#9af2ff")
const METER_BOTTOM: Color = Color("#1670e8")
const METER_MAX_TOP: Color = Color("#fffbd0")
const METER_MAX_BOTTOM: Color = Color("#ff9a12")

# --- Аркадные кнопки: цвета как на джойстике Neo Geo (A красная, B желтая, C зеленая, D синяя) ---
const BTN_LP: Color = Color("#ff3d3d")
const BTN_LK: Color = Color("#ffd21f")
const BTN_HP: Color = Color("#2fd35a")
const BTN_HK: Color = Color("#2f86ff")
const BTN_BLK: Color = Color("#c9d2e3")

# --- Кнопки геймпадов (Шаг 11.1): цвет совпадает с кнопкой в руках игрока ---
const PAD_XBOX_A: Color = Color("#4cc94f")
const PAD_XBOX_B: Color = Color("#ef4136")
const PAD_XBOX_X: Color = Color("#3a8ef6")
const PAD_XBOX_Y: Color = Color("#f6c31c")
const PAD_PS_CROSS: Color = Color("#7f9cf5")
const PAD_PS_CIRCLE: Color = Color("#f05c64")
const PAD_PS_SQUARE: Color = Color("#e27ad0")
const PAD_PS_TRIANGLE: Color = Color("#3fd0a4")
const PAD_SHOULDER: Color = Color("#5d6880")

# --- Уровни попадания ---
const LEVEL_HIGH: Color = Color("#ff9d2e")
const LEVEL_MID: Color = Color("#2fc76f")
const LEVEL_LOW: Color = Color("#2f9dff")
const LEVEL_OVERHEAD: Color = Color("#b963ff")
const LEVEL_UNBLOCKABLE: Color = Color("#ff3355")

# Шейдер и шрифт грузим один раз на всю игру (static var живет на уровне класса, как static-поле в TS).
static var _text_shader: Shader = null
static var _ui_font: Font = null


# =====================================================================
#  ШРИФТ И ТЕКСТ
# =====================================================================

## Возвращает единый аркадный шрифт с полной поддержкой кириллицы (ThemeDB.fallback_font / Open Sans
## в сжатом жирном начертании FontVariation, либо drop-in TTF из assets/fonts/arcade_font.ttf).
static func get_font() -> Font:
	if _ui_font != null:
		return _ui_font
	if ResourceLoader.exists(CUSTOM_FONT_PATH):
		var custom_font: Font = load(CUSTOM_FONT_PATH) as Font
		if custom_font != null:
			_ui_font = custom_font
			return _ui_font
	var base_font: Font = ThemeDB.fallback_font
	if base_font != null:
		var fv: FontVariation = FontVariation.new()
		fv.base_font = base_font
		fv.variation_embolden = 0.06
		fv.variation_transform = Transform2D(Vector2(0.95, 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
		_ui_font = fv
	return _ui_font


## Базовый аркадный текст: размер, цвет, темная обводка (читаемость поверх пестрого фона арены) и тень.
static func style_label(label: Label, font_size: int, color: Color, outline: int = 0, shadow: bool = true) -> void:
	var font: Font = get_font()
	if font != null:
		label.add_theme_font_override(&"font", font)
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	if outline > 0:
		label.add_theme_constant_override(&"outline_size", outline)
		label.add_theme_color_override(&"font_outline_color", INK)
	if shadow:
		label.add_theme_color_override(&"font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
		label.add_theme_constant_override(&"shadow_offset_x", 1)
		label.add_theme_constant_override(&"shadow_offset_y", 1)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Создает новый Label в аркадном стиле.
static func make_label(text: String, font_size: int, color: Color = TEXT_MAIN, outline: int = 0) -> Label:
	var label: Label = Label.new()
	label.text = text
	style_label(label, font_size, color, outline)
	return label


## Включает «неоново-золотой» вертикальный градиент букв (шейдер arcade_text.gdshader).
## Подходит для однострочных заголовков: ROUND 1, FIGHT!, таймер, названия экранов.
static func apply_text_gradient(label: Label, top: Color = GOLD_LIGHT, mid: Color = GOLD, bottom: Color = GOLD_DEEP) -> void:
	if _text_shader == null and ResourceLoader.exists(TEXT_SHADER_PATH):
		_text_shader = load(TEXT_SHADER_PATH) as Shader
	if _text_shader == null:
		label.add_theme_color_override(&"font_color", mid)
		return
	var mat: ShaderMaterial = label.material as ShaderMaterial
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = _text_shader
		label.material = mat
		# Шейдер красит только белую заливку букв, а темная обводка остается нетронутой.
		label.add_theme_color_override(&"font_color", Color.WHITE)
		label.resized.connect(func() -> void: ArcadeStyle.sync_text_gradient(label))
	mat.set_shader_parameter(&"top_color", top)
	mat.set_shader_parameter(&"mid_color", mid)
	mat.set_shader_parameter(&"bottom_color", bottom)
	sync_text_gradient(label)


## Градиент «от одного цвета»: светлая верхушка -> сам цвет -> темный низ.
static func apply_text_gradient_from(label: Label, base: Color) -> void:
	apply_text_gradient(label, base.lightened(0.62), base, base.darkened(0.42))


## Пересчитывает, где по вертикали внутри Label находятся буквы (зависит от шрифта и выравнивания).
static func sync_text_gradient(label: Label) -> void:
	var mat: ShaderMaterial = label.material as ShaderMaterial
	if mat == null:
		return
	var font: Font = label.get_theme_font(&"font")
	var font_size: int = label.get_theme_font_size(&"font_size")
	var line_height: float = font.get_height(font_size)
	var block_top: float = 0.0
	if label.vertical_alignment == VERTICAL_ALIGNMENT_CENTER:
		block_top = (label.size.y - line_height) * 0.5
	elif label.vertical_alignment == VERTICAL_ALIGNMENT_BOTTOM:
		block_top = label.size.y - line_height
	var baseline: float = block_top + font.get_ascent(font_size)
	mat.set_shader_parameter(&"gradient_top", baseline - float(font_size) * 0.74)
	mat.set_shader_parameter(&"gradient_bottom", baseline + float(font_size) * 0.04)


# =====================================================================
#  ПАНЕЛИ, КНОПКИ, ЧИПЫ (StyleBoxFlat)
# =====================================================================

## Панель-карточка: полупрозрачный темно-синий фон, цветная рамка и неоновое свечение (через shadow).
static func make_panel_box(accent: Color, bg_alpha: float = 0.94, glow: bool = true) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(NAVY_PANEL, bg_alpha)
	sb.border_color = accent
	sb.set_border_width_all(1)
	sb.set_content_margin_all(5.0)
	if glow:
		sb.shadow_color = Color(accent, 0.3)
		sb.shadow_size = 4
	return sb


## Скошенная аркадная кнопка (StyleBoxFlat.skew дает «футуристичный» параллелограмм без картинок).
static func make_button_box(bg: Color, border: Color, border_width: int, glow: Color = Color(0.0, 0.0, 0.0, 0.0), skew_x: float = 0.45) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.skew = Vector2(skew_x, 0.0)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	if glow.a > 0.0:
		sb.shadow_color = glow
		sb.shadow_size = 5
	return sb


## Применяет к кнопке аркадный стиль. selected = золотая рамка, свечение и яркий текст (как курсор в KOF).
static func style_button(btn: Button, selected: bool, font_size: int = 9, skew_x: float = 0.45) -> void:
	var sb: StyleBoxFlat
	if selected:
		sb = make_button_box(Color(NAVY_LIGHT, 0.98), GOLD, 2, Color(GOLD, 0.35), skew_x)
	else:
		sb = make_button_box(Color(NAVY_PANEL, 0.92), Color(METAL_MID, 0.75), 1, Color(0.0, 0.0, 0.0, 0.0), skew_x)
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"hover_pressed"]:
		btn.add_theme_stylebox_override(state, sb)
	var font: Font = get_font()
	if font != null:
		btn.add_theme_font_override(&"font", font)
	btn.add_theme_font_size_override(&"font_size", font_size)
	var text_color: Color = GOLD_LIGHT if selected else Color(TEXT_MAIN, 0.9)
	btn.add_theme_color_override(&"font_color", text_color)
	btn.add_theme_color_override(&"font_hover_color", GOLD_LIGHT)
	btn.add_theme_color_override(&"font_pressed_color", GOLD)
	btn.add_theme_color_override(&"font_outline_color", INK)
	btn.add_theme_constant_override(&"outline_size", 2)
	btn.focus_mode = Control.FOCUS_NONE


static func style_line_edit(edit: LineEdit, font_size: int = 8) -> void:
	var font: Font = get_font()
	if font != null:
		edit.add_theme_font_override(&"font", font)
	edit.add_theme_font_size_override(&"font_size", font_size)
	edit.add_theme_constant_override(&"minimum_character_width", 4)
	edit.add_theme_color_override(&"font_color", TEXT_MAIN)
	edit.add_theme_color_override(&"font_uneditable_color", TEXT_DIM)
	edit.add_theme_color_override(&"font_placeholder_color", Color(TEXT_DIM, 0.55))
	edit.add_theme_color_override(&"caret_color", GOLD)
	for pair: Array in [
		[&"normal", Color(INK, 0.85), Color(METAL_MID, 0.65)],
		[&"focus", Color(NAVY_DEEP, 0.96), GOLD],
		[&"read_only", Color(INK, 0.45), Color(METAL_DARK, 0.6)],
	]:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = pair[1]
		sb.border_color = pair[2]
		sb.set_border_width_all(1)
		sb.content_margin_left = 5.0
		sb.content_margin_right = 5.0
		sb.content_margin_top = 1.0
		sb.content_margin_bottom = 1.0
		edit.add_theme_stylebox_override(pair[0], sb)


## Маленькая цветная плашка с текстом («1P», «CPU», «HIGH», «KD»).
static func make_chip(text: String, bg: Color, font_size: int = 6) -> PanelContainer:
	var chip: PanelContainer = PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = bg.lightened(0.45)
	sb.set_border_width_all(1)
	sb.skew = Vector2(0.3, 0.0)
	sb.content_margin_left = 4.0
	sb.content_margin_right = 4.0
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 0.0
	chip.add_theme_stylebox_override(&"panel", sb)
	var lbl: Label = make_label(text, font_size, readable_text_on(bg))
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.remove_theme_color_override(&"font_shadow_color")
	chip.add_child(lbl)
	return chip


## Цветной бейдж уровня удара (HIGH / MID / LOW / OVERHEAD / UNBLOCK) — читается быстрее, чем текст «[HI]».
static func make_level_badge(level: MoveData.HitLevel) -> PanelContainer:
	return make_chip(hit_level_title(level), hit_level_color(level))


## Цвет кнопки геймпада по ее позиции на ромбе (JoyButton) и семейству пада.
static func pad_button_color(button: int, playstation: bool) -> Color:
	match button:
		JOY_BUTTON_A:
			return PAD_PS_CROSS if playstation else PAD_XBOX_A
		JOY_BUTTON_B:
			return PAD_PS_CIRCLE if playstation else PAD_XBOX_B
		JOY_BUTTON_X:
			return PAD_PS_SQUARE if playstation else PAD_XBOX_X
		JOY_BUTTON_Y:
			return PAD_PS_TRIANGLE if playstation else PAD_XBOX_Y
		_:
			return PAD_SHOULDER


static func hit_level_color(level: MoveData.HitLevel) -> Color:
	match level:
		MoveData.HitLevel.HIGH:
			return LEVEL_HIGH
		MoveData.HitLevel.MID:
			return LEVEL_MID
		MoveData.HitLevel.LOW:
			return LEVEL_LOW
		MoveData.HitLevel.OVERHEAD:
			return LEVEL_OVERHEAD
		_:
			return LEVEL_UNBLOCKABLE


static func hit_level_title(level: MoveData.HitLevel) -> String:
	return Loc.hit_level_title(level)


## Черный или белый текст — в зависимости от яркости фона (желтая кнопка -> черная буква).
static func readable_text_on(bg: Color) -> Color:
	return INK if bg.get_luminance() > 0.55 else Color.WHITE


# =====================================================================
#  ГЕОМЕТРИЯ ФИГУР (локальные координаты контрола)
# =====================================================================

## Трапеция шкалы: один торец срезан на `slant` px (slant == высоте -> ровно 45°).
## top_long = true: верхняя кромка длиннее нижней (HP-бары сверху экрана «смотрят» вниз к таймеру).
static func trapezoid(size: Vector2, slant: float, slant_right: bool, top_long: bool) -> PackedVector2Array:
	var w: float = size.x
	var h: float = size.y
	if slant_right:
		if top_long:
			return PackedVector2Array([Vector2(0.0, 0.0), Vector2(w, 0.0), Vector2(w - slant, h), Vector2(0.0, h)])
		return PackedVector2Array([Vector2(0.0, 0.0), Vector2(w - slant, 0.0), Vector2(w, h), Vector2(0.0, h)])
	if top_long:
		return PackedVector2Array([Vector2(0.0, 0.0), Vector2(w, 0.0), Vector2(w, h), Vector2(slant, h)])
	return PackedVector2Array([Vector2(slant, 0.0), Vector2(w, 0.0), Vector2(w, h), Vector2(0.0, h)])


## Прямоугольник со срезанными на `cut` px углами (плашка таймера, рамки).
static func cut_box(rect: Rect2, cut: float, cut_top: bool, cut_bottom: bool) -> PackedVector2Array:
	var l: float = rect.position.x
	var t: float = rect.position.y
	var r: float = rect.end.x
	var b: float = rect.end.y
	var pts: PackedVector2Array = PackedVector2Array()
	if cut_top:
		pts.append_array([Vector2(l + cut, t), Vector2(r - cut, t), Vector2(r, t + cut)])
	else:
		pts.append_array([Vector2(l, t), Vector2(r, t)])
	if cut_bottom:
		pts.append_array([Vector2(r, b - cut), Vector2(r - cut, b), Vector2(l + cut, b), Vector2(l, b - cut)])
	else:
		pts.append_array([Vector2(r, b), Vector2(l, b)])
	if cut_top:
		pts.append(Vector2(l, t + cut))
	return pts


static func diamond(rect: Rect2) -> PackedVector2Array:
	var c: Vector2 = rect.get_center()
	return PackedVector2Array([
		Vector2(c.x, rect.position.y), Vector2(rect.end.x, c.y),
		Vector2(c.x, rect.end.y), Vector2(rect.position.x, c.y),
	])


## Обрезает полигон вертикальной полосой [x_from, x_to] (часть шкалы, залитая значением).
static func clip_x(poly: PackedVector2Array, x_from: float, x_to: float) -> PackedVector2Array:
	if x_to - x_from <= 0.01:
		return PackedVector2Array()
	var band: PackedVector2Array = PackedVector2Array([
		Vector2(x_from, -1000.0), Vector2(x_to, -1000.0), Vector2(x_to, 1000.0), Vector2(x_from, 1000.0),
	])
	return _first_or_empty(Geometry2D.intersect_polygons(poly, band))


## Обрезает полигон горизонтальной полосой [y_from, y_to] (глянцевый блик в верхней части шкалы).
static func clip_y(poly: PackedVector2Array, y_from: float, y_to: float) -> PackedVector2Array:
	if y_to - y_from <= 0.01:
		return PackedVector2Array()
	var band: PackedVector2Array = PackedVector2Array([
		Vector2(-10000.0, y_from), Vector2(10000.0, y_from), Vector2(10000.0, y_to), Vector2(-10000.0, y_to),
	])
	return _first_or_empty(Geometry2D.intersect_polygons(poly, band))


## Раздувает (delta > 0) или сжимает (delta < 0) полигон с острыми углами (JOIN_MITER).
static func inflate(poly: PackedVector2Array, delta: float) -> PackedVector2Array:
	return _first_or_empty(Geometry2D.offset_polygon(poly, delta, Geometry2D.JOIN_MITER))


# =====================================================================
#  РИСОВАНИЕ (вызывается из _draw() кастомных контролов)
# =====================================================================

## Заливка полигона вертикальным градиентом: цвет каждой вершины зависит от её Y внутри [y_from, y_to].
static func fill_gradient(ci: CanvasItem, poly: PackedVector2Array, top: Color, bottom: Color, y_from: float, y_to: float) -> void:
	if poly.size() < 3:
		return
	var span: float = maxf(y_to - y_from, 0.001)
	var colors: PackedColorArray = PackedColorArray()
	for p: Vector2 in poly:
		colors.append(top.lerp(bottom, clampf((p.y - y_from) / span, 0.0, 1.0)))
	ci.draw_polygon(poly, colors)


## «Стальная» рамка вокруг фигуры: черный контур -> металл с бликом сверху -> (опционально) неоновое свечение.
## Саму фигуру (внутренность) caller рисует после вызова этой функции.
static func draw_metal_frame(ci: CanvasItem, poly: PackedVector2Array, thickness: float, glow: Color = Color(0.0, 0.0, 0.0, 0.0)) -> void:
	if poly.size() < 3:
		return
	var bounds: Rect2 = _bounds(poly)
	if glow.a > 0.0:
		_draw_poly(ci, inflate(poly, thickness + 3.0), Color(glow, glow.a * 0.45))
		_draw_poly(ci, inflate(poly, thickness + 1.8), glow)
	_draw_poly(ci, inflate(poly, thickness + 0.8), INK)
	var metal: PackedVector2Array = inflate(poly, thickness)
	fill_gradient(ci, metal, METAL_LIGHT, METAL_DARK, bounds.position.y - thickness, bounds.end.y + thickness)
	_draw_poly(ci, inflate(poly, 0.45), Color(INK, 0.85))


## Глянцевый блик: полупрозрачная светлая полоса в верхней части уже залитой фигуры.
static func draw_gloss(ci: CanvasItem, poly: PackedVector2Array, y_from: float, y_to: float, strength: float = 0.32) -> void:
	_draw_poly(ci, clip_y(poly, y_from, y_to), Color(1.0, 1.0, 1.0, strength))


## Безопасная заливка: draw_colored_polygon ругается в консоль на полигоны меньше чем из 3 точек.
static func _draw_poly(ci: CanvasItem, poly: PackedVector2Array, color: Color) -> void:
	if poly.size() >= 3:
		ci.draw_colored_polygon(poly, color)


static func _first_or_empty(polys: Array[PackedVector2Array]) -> PackedVector2Array:
	return polys[0] if not polys.is_empty() else PackedVector2Array()


static func _bounds(poly: PackedVector2Array) -> Rect2:
	if poly.is_empty():
		return Rect2()
	var r: Rect2 = Rect2(poly[0], Vector2.ZERO)
	for p: Vector2 in poly:
		r = r.expand(p)
	return r
