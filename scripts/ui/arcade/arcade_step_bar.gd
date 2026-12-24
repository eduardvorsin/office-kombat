class_name ArcadeStepBar
extends Control
## Сегментная шкала регулятора, как в меню OPTIONS аркадных автоматов (Шаг 11.1): ряд скошенных «кирпичиков».
## Используется для громкости музыки и SFX в SettingsPanel.
##
## Почему не встроенный HSlider? Слайдеру нужен фокус и он плавный, а аркадный регулятор ступенчатый
## (0..10), меняется стрелками/крестовиной и одинаково выглядит в стиле остального HUD.
## Мышь тоже работает: клик по шкале выбирает ближайшее деление.

## Клик мышью по шкале — новое значение 0..steps.
signal value_picked(new_value: int)

var steps: int = 10:
	set(v):
		steps = maxi(v, 1)
		queue_redraw()
var value: int = 10:
	set(v):
		var clamped: int = clampi(v, 0, steps)
		if clamped != value:
			value = clamped
			queue_redraw()
## Выбранная строка меню: деления светятся ярче (как курсор в KOF).
var highlighted: bool = false:
	set(v):
		if v != highlighted:
			highlighted = v
			queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and size.x > 0.0:
			# Левая четверть первого деления = 0 (выключить звук одним кликом в самый край).
			var picked: int = clampi(int(ceilf(mb.position.x / size.x * float(steps) - 0.25)), 0, steps)
			value_picked.emit(picked)
			accept_event()


func _draw() -> void:
	var gap: float = 1.0
	var skew: float = size.y * 0.45
	var seg_w: float = (size.x - skew - gap * float(steps - 1)) / float(steps)
	var top: Color = ArcadeStyle.METER_TOP if highlighted else ArcadeStyle.METER_TOP.darkened(0.15)
	var bottom: Color = ArcadeStyle.METER_BOTTOM if highlighted else ArcadeStyle.METER_BOTTOM.darkened(0.25)
	for i: int in range(steps):
		var x: float = float(i) * (seg_w + gap)
		# Параллелограмм: верх сдвинут вправо на skew — тот же наклон, что у скошенных кнопок ArcadeStyle.
		var poly: PackedVector2Array = PackedVector2Array([
			Vector2(x + skew, 0.0), Vector2(x + skew + seg_w, 0.0),
			Vector2(x + seg_w, size.y), Vector2(x, size.y),
		])
		var outline: PackedVector2Array = ArcadeStyle.inflate(poly, 0.6)
		if outline.size() >= 3:
			draw_colored_polygon(outline, ArcadeStyle.INK)
		if i < value:
			# Последние деления «горячие» — громкость 100 % выглядит как полная шкала OVERDRIVE.
			var hot: bool = i >= steps - 2
			ArcadeStyle.fill_gradient(
				self, poly,
				ArcadeStyle.METER_MAX_TOP if hot else top,
				ArcadeStyle.METER_MAX_BOTTOM if hot else bottom,
				0.0, size.y
			)
			ArcadeStyle.draw_gloss(self, poly, 0.0, size.y * 0.4, 0.28)
		else:
			ArcadeStyle.fill_gradient(self, poly, ArcadeStyle.GAUGE_BACK_TOP, ArcadeStyle.GAUGE_BACK_BOTTOM, 0.0, size.y)
