class_name ArcadePortrait
extends Control
## Угловой портрет бойца для HUD: картинка вписана в многоугольник со срезанным под 45° углом
## (который смотрит в центр экрана) и окружена «стальной» рамкой с цветной полосой игрока.
##
## Фишка Godot: draw_polygon() принимает не только цвета, но и UV-координаты + текстуру.
## Так мы «натягиваем» квадратный портрет на произвольную фигуру без масок и доп. нод.

var texture: Texture2D = null:
	set(v):
		texture = v
		visible = (v != null)
		queue_redraw()
## true для P2 (правый верхний угол): фигура и картинка отражаются по горизонтали, лицо смотрит в центр.
var mirrored: bool = false
var accent: Color = ArcadeStyle.P1_ACCENT
var cut: float = 10.0
## Множитель цвета картинки (серый — «побежденный» портрет на экране победителя).
var tint: Color = Color.WHITE:
	set(v):
		tint = v
		queue_redraw()
## Неоновое свечение рамки (alpha = 0 — выключено).
var glow_color: Color = Color(0.0, 0.0, 0.0, 0.0):
	set(v):
		glow_color = v
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if texture == null:
		return
	var w: float = size.x
	var h: float = size.y
	var shape: PackedVector2Array
	if mirrored:
		shape = PackedVector2Array([Vector2(0.0, 0.0), Vector2(w, 0.0), Vector2(w, h), Vector2(cut, h), Vector2(0.0, h - cut)])
	else:
		shape = PackedVector2Array([Vector2(0.0, 0.0), Vector2(w, 0.0), Vector2(w, h - cut), Vector2(w - cut, h), Vector2(0.0, h)])

	ArcadeStyle.draw_metal_frame(self, shape, 1.4, glow_color)
	ArcadeStyle.fill_gradient(self, shape, ArcadeStyle.NAVY_LIGHT, ArcadeStyle.NAVY_DEEP, 0.0, h)

	# UV = нормализованные (0..1) координаты внутри текстуры для каждой вершины фигуры.
	var uvs: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in shape:
		var u: float = p.x / w
		uvs.append(Vector2(1.0 - u if mirrored else u, p.y / h))
	draw_polygon(shape, PackedColorArray([tint]), uvs, texture)

	# Цветная полоса игрока вдоль нижней кромки (синяя у P1, красная у P2).
	var stripe: PackedVector2Array = ArcadeStyle.clip_y(shape, h - 2.5, h)
	if stripe.size() >= 3:
		draw_colored_polygon(stripe, accent)
	ArcadeStyle.draw_gloss(self, shape, 0.0, h * 0.18, 0.14)
