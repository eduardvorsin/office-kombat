class_name ArcadePlate
extends Control
## Универсальная аркадная «плашка» со стальной рамкой: подложка таймера, ромбы выигранных раундов,
## подложки заголовков. Дети (Label и т.п.) рисуются поверх неё.

enum Shape {
	SHIELD,   # прямоугольник со срезанными нижними углами (таймер)
	CUT_BOX,  # прямоугольник со срезанными всеми углами
	DIAMOND,  # ромб (маркер раунда)
}

var shape: Shape = Shape.CUT_BOX:
	set(v):
		shape = v
		queue_redraw()
var cut: float = 6.0
var fill_top: Color = ArcadeStyle.NAVY_LIGHT
var fill_bottom: Color = ArcadeStyle.NAVY_DEEP
var frame_thickness: float = 1.2
var glow_color: Color = Color(0.0, 0.0, 0.0, 0.0)
var gloss: bool = true


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Перекрашивает плашку (например, ромб раунда «загорается» золотом после победы).
func set_fill(top: Color, bottom: Color, glow: Color = Color(0.0, 0.0, 0.0, 0.0)) -> void:
	fill_top = top
	fill_bottom = bottom
	glow_color = glow
	queue_redraw()


func _draw() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	var poly: PackedVector2Array
	match shape:
		Shape.SHIELD:
			poly = ArcadeStyle.cut_box(rect, cut, false, true)
		Shape.DIAMOND:
			poly = ArcadeStyle.diamond(rect)
		_:
			poly = ArcadeStyle.cut_box(rect, cut, true, true)

	ArcadeStyle.draw_metal_frame(self, poly, frame_thickness, glow_color)
	ArcadeStyle.fill_gradient(self, poly, fill_top, fill_bottom, 0.0, size.y)
	if gloss:
		ArcadeStyle.draw_gloss(self, poly, 0.0, size.y * 0.45, 0.16)
