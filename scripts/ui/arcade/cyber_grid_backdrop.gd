class_name CyberGridBackdrop
extends Control
## Фон меню в стиле KOF 2002 UM: темно-синий (#071432) градиент, медленно плывущая неоновая сетка,
## перспективный «пол» из линий и золотые акцентные полосы сверху и снизу.
##
## Анимация — чистая косметика в _process(delta), поэтому работает и в меню паузы
## (родитель GameFlowOverlay живет с process_mode = PROCESS_MODE_ALWAYS).

const CELL: float = 16.0
const SCROLL_SPEED: Vector2 = Vector2(5.0, 3.0)
const FLOOR_SPEED: float = 0.35

## Общая непрозрачность фона (меньше 1 — сквозь сетку видна замершая арена).
var opacity: float = 0.94

var _scroll: Vector2 = Vector2.ZERO
var _floor_phase: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_scroll = (_scroll + SCROLL_SPEED * delta).posmod(CELL)
	_floor_phase = fposmod(_floor_phase + FLOOR_SPEED * delta, 1.0)
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y

	# 1. Вертикальный градиент: чуть светлее в центре, глубокий #071432 к краям.
	var top_col: Color = Color(ArcadeStyle.NAVY_DEEP.darkened(0.35), opacity)
	var mid_col: Color = Color(ArcadeStyle.NAVY_DEEP.lightened(0.06), opacity)
	draw_polygon(
		PackedVector2Array([Vector2(0.0, 0.0), Vector2(w, 0.0), Vector2(w, h * 0.55), Vector2(0.0, h * 0.55)]),
		PackedColorArray([top_col, top_col, mid_col, mid_col])
	)
	draw_polygon(
		PackedVector2Array([Vector2(0.0, h * 0.55), Vector2(w, h * 0.55), Vector2(w, h), Vector2(0.0, h)]),
		PackedColorArray([mid_col, mid_col, top_col, top_col])
	)

	# 2. Плоская неоновая сетка (width = -1 -> тонкая линия в 1 физический пиксель при любом масштабе окна).
	var grid_col: Color = Color(ArcadeStyle.GRID_LINE, ArcadeStyle.GRID_LINE.a * opacity)
	var x: float = -CELL + _scroll.x
	while x < w:
		draw_line(Vector2(x, 0.0), Vector2(x, h * 0.62), grid_col, -1.0)
		x += CELL
	var y: float = -CELL + _scroll.y
	while y < h * 0.62:
		draw_line(Vector2(0.0, y), Vector2(w, y), grid_col, -1.0)
		y += CELL

	# 3. Перспективный «пол»: лучи из точки схода + горизонтали, сгущающиеся к горизонту.
	var horizon: float = h * 0.62
	var vanish: Vector2 = Vector2(w * 0.5, horizon - 40.0)
	var floor_col: Color = Color(ArcadeStyle.NEON_CYAN, 0.2 * opacity)
	for i: int in range(-12, 13):
		var bottom_x: float = w * 0.5 + float(i) * 44.0
		var start: Vector2 = vanish.lerp(Vector2(bottom_x, h), (horizon - vanish.y) / (h - vanish.y))
		draw_line(start, Vector2(bottom_x, h), floor_col, -1.0)
	for i: int in range(8):
		var t: float = (float(i) + _floor_phase) / 8.0
		var fy: float = horizon + (h - horizon) * t * t
		draw_line(Vector2(0.0, fy), Vector2(w, fy), Color(floor_col, floor_col.a * (0.35 + t)), -1.0)
	draw_line(Vector2(0.0, horizon), Vector2(w, horizon), Color(ArcadeStyle.NEON_CYAN, 0.45 * opacity), 1.0)

	# 4. Золотые акцентные полосы (как рамка аркадного кабинета).
	draw_rect(Rect2(0.0, 0.0, w, 2.0), Color(ArcadeStyle.GOLD, 0.9 * opacity))
	draw_rect(Rect2(0.0, h - 2.0, w, 2.0), Color(ArcadeStyle.GOLD, 0.9 * opacity))
	draw_rect(Rect2(0.0, 3.0, w, 1.0), Color(ArcadeStyle.GOLD_DEEP, 0.6 * opacity))
	draw_rect(Rect2(0.0, h - 4.0, w, 1.0), Color(ArcadeStyle.GOLD_DEEP, 0.6 * opacity))
