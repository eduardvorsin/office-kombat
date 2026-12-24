class_name ArcadeGauge
extends Control
## Скошенная под 45° (трапециевидная) аркадная шкала со «стальной» рамкой — HP-бар и шкала OVERDRIVE.
##
## Почему не встроенный ProgressBar? Он умеет рисовать только прямоугольники из StyleBox, а нам нужны
## торец под 45°, градиентная заливка с глянцевым бликом, сегменты, неоновое свечение и шлейф урона
## в одной фигуре. Всё это рисуется в _draw() несколькими полигонами (см. ArcadeStyle).
##
## Значения — проценты 0..100 (float), чтобы шлейф мог плавно «догонять» в _process() BattleHUD.
## Шкала — чистая косметика: она ничего не знает о бое и только рисует то, что ей присвоили.

## Текущее значение (основная заливка).
var value: float = 100.0:
	set(v):
		var clamped: float = clampf(v, 0.0, 100.0)
		if not is_equal_approx(clamped, value):
			value = clamped
			queue_redraw()
## Значение «шлейфа» (красная полоса за основной заливкой, показывает только что потерянный урон).
var trail_value: float = 0.0:
	set(v):
		var clamped: float = clampf(v, 0.0, 100.0)
		if not is_equal_approx(clamped, trail_value):
			trail_value = clamped
			queue_redraw()

## С какой стороны «прибита» заливка: true — к правому краю (уменьшается вправо).
var fill_from_right: bool = false
## Какой торец срезан под 45° (тот, что смотрит в центр экрана).
var slant_right: bool = true
## Верхняя кромка длиннее нижней (для шкал вверху экрана) или наоборот (для шкал внизу).
var top_long: bool = true
## Количество сегментов-делений (0 = без делений).
var segments: int = 0
var frame_thickness: float = 1.4

var fill_top: Color = ArcadeStyle.HP_TOP
var fill_bottom: Color = ArcadeStyle.HP_BOTTOM
var trail_top: Color = ArcadeStyle.TRAIL_TOP
var trail_bottom: Color = ArcadeStyle.TRAIL_BOTTOM
## Неоновое свечение вокруг рамки (alpha = 0 — выключено). Используется для MAX-шкалы.
var glow_color: Color = Color(0.0, 0.0, 0.0, 0.0)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Задает геометрию шкалы одной строкой (вызывается сразу после создания).
func configure(p_fill_from_right: bool, p_slant_right: bool, p_top_long: bool, p_segments: int = 0) -> void:
	fill_from_right = p_fill_from_right
	slant_right = p_slant_right
	top_long = p_top_long
	segments = p_segments
	queue_redraw()


func set_fill_colors(top: Color, bottom: Color) -> void:
	if top == fill_top and bottom == fill_bottom:
		return
	fill_top = top
	fill_bottom = bottom
	queue_redraw()


func set_glow(color: Color) -> void:
	if color == glow_color:
		return
	glow_color = color
	queue_redraw()


func _draw() -> void:
	var h: float = size.y
	var shape: PackedVector2Array = ArcadeStyle.trapezoid(size, h, slant_right, top_long)

	ArcadeStyle.draw_metal_frame(self, shape, frame_thickness, glow_color)
	ArcadeStyle.fill_gradient(self, shape, ArcadeStyle.GAUGE_BACK_TOP, ArcadeStyle.GAUGE_BACK_BOTTOM, 0.0, h)

	# Шлейф рисуем только там, где он длиннее основной заливки.
	if trail_value > value:
		var trail_poly: PackedVector2Array = _portion(shape, trail_value)
		ArcadeStyle.fill_gradient(self, trail_poly, trail_top, trail_bottom, 0.0, h)

	var fill_poly: PackedVector2Array = _portion(shape, value)
	ArcadeStyle.fill_gradient(self, fill_poly, fill_top, fill_bottom, 0.0, h)
	ArcadeStyle.draw_gloss(self, fill_poly, 0.0, h * 0.42)

	_draw_segments(shape)


## Часть фигуры, залитая на `pct` процентов, с учетом стороны «прибивки».
func _portion(shape: PackedVector2Array, pct: float) -> PackedVector2Array:
	var w: float = size.x * pct / 100.0
	if fill_from_right:
		return ArcadeStyle.clip_x(shape, size.x - w, size.x)
	return ArcadeStyle.clip_x(shape, 0.0, w)


func _draw_segments(shape: PackedVector2Array) -> void:
	if segments <= 1:
		return
	var tick_color: Color = Color(ArcadeStyle.INK, 0.7)
	for i: int in range(1, segments):
		var x: float = size.x * float(i) / float(segments)
		var tick: PackedVector2Array = ArcadeStyle.clip_x(shape, x - 0.5, x + 0.5)
		if tick.size() >= 3:
			draw_colored_polygon(tick, tick_color)
