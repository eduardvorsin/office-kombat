class_name FatalityVfxRenderer
extends RefCounted
## Процедурный режиссер пиксельной визуализации для:
## 1) 5 уникальных сцен Фаталити (зарядка + кульминация) под характер каждого коллеги;
## 2) Персональных фишек победителя во время WON POSE (например, коты Асанали!).
##
## На 100% косметический класс: рисует через CanvasItem в _draw() и управляется из VfxManager.

class RainBit:
	var pos: Vector2
	var speed: float
	var glyph: String
	var color: Color
	var alpha: float = 1.0


class CrossSlash:
	var pos: Vector2
	var angle: float
	var length: float
	var thickness: float
	var color: Color
	var age: float = 0.0
	var lifetime: float = 0.9


const TIGER_CATS_PATH: String = "res://assets/sprites/vfx/tiger_cats.png"
const WIN_PROPS_PATH: String = "res://assets/sprites/vfx/win_pose_props.png"
const CAT_CELL_PX: float = 64.0
const PROP_CELL_PX: float = 64.0


class StrayCat:
	var base_pos: Vector2
	var vel: Vector2
	var facing: float = 1.0
	var scale_val: float = 1.0
	var color: Color
	var phase: float = 0.0
	var sitting: bool = false
	var sprite_variant: int = 0


class WinFloater:
	var pos: Vector2
	var base_x: float
	var min_y: float
	var max_y: float
	var speed: float
	var phase: float
	var scale_val: float = 0.42
	var cell_idx: int = 0
	var color: Color = Color.WHITE


class OrbitStar:
	var angle: float
	var radius: float
	var speed: float
	var size: float
	var color: Color
	var cell_idx: int = 6


var _fatality_active: bool = false
var _fatality_style: StringName = &""
var _fatality_color: Color = Color(1.0, 0.25, 0.2, 1.0)
var _fatality_age: float = 0.0
var _impact_triggered: bool = false
var _impact_age: float = 0.0
var _attacker_pos: Vector2 = Vector2.ZERO
var _victim_pos: Vector2 = Vector2(240.0, CombatConstants.FLOOR_Y)
var _slash_spawn_accum: float = 0.0

var _win_active: bool = false
var _win_fighter_id: StringName = &""
var _win_pos: Vector2 = Vector2(240.0, CombatConstants.FLOOR_Y)
var _win_age: float = 0.0

var _rain_bits: Array[RainBit] = []
var _slashes: Array[CrossSlash] = []
var _cats: Array[StrayCat] = []
var _stars: Array[OrbitStar] = []
var _win_cats: Array[StrayCat] = []
var _win_rain: Array[RainBit] = []
var _win_stars: Array[OrbitStar] = []
var _win_floaters: Array[WinFloater] = []
var _tiger_cats_tex: Texture2D = null
var _tiger_cats_checked: bool = false
var _win_props_tex: Texture2D = null
var _win_props_checked: bool = false


func clear() -> void:
	_fatality_active = false
	_fatality_style = &""
	_fatality_age = 0.0
	_impact_triggered = false
	_impact_age = 0.0
	_slash_spawn_accum = 0.0
	_win_active = false
	_win_fighter_id = &""
	_win_age = 0.0
	_rain_bits.clear()
	_slashes.clear()
	_cats.clear()
	_stars.clear()
	_win_cats.clear()
	_win_rain.clear()
	_win_stars.clear()
	_win_floaters.clear()


func start_fatality(fatality_data: FatalityData, attacker_pos: Vector2, victim_pos: Vector2) -> void:
	clear()
	_fatality_active = true
	_fatality_style = fatality_data.visual_style if fatality_data != null else &"office_explosion"
	_fatality_color = fatality_data.theme_color if fatality_data != null else Color(1.0, 0.25, 0.2, 1.0)
	_attacker_pos = attacker_pos
	_victim_pos = victim_pos

	match _fatality_style:
		&"coder_bsod":
			for i: int in range(28):
				var rb: RainBit = RainBit.new()
				rb.pos = Vector2(_victim_pos.x + randf_range(-95.0, 95.0), randf_range(0.0, _victim_pos.y - 20.0))
				rb.speed = randf_range(95.0, 200.0)
				rb.glyph = "1" if (i % 2 == 0) else "0"
				rb.color = Color(0.18, 0.98, 0.65, 1.0) if (i % 4 != 0) else Color(0.85, 1.0, 0.95, 1.0)
				rb.alpha = randf_range(0.55, 1.0)
				_rain_bits.append(rb)
		&"tiger_cats":
			var palette: Array[Color] = [
				Color.WHITE,
				Color(1.0, 0.94, 0.88, 1.0),
				Color(0.92, 0.95, 1.0, 1.0),
				Color(1.0, 0.9, 0.82, 1.0),
				Color(0.96, 0.92, 1.0, 1.0),
			]
			for i: int in range(5):
				var dir_x: float = 1.0 if (i % 2 == 0) else -1.0
				var cat: StrayCat = StrayCat.new()
				cat.base_pos = Vector2(_victim_pos.x - dir_x * (72.0 + float(i) * 14.0), CombatConstants.FLOOR_Y)
				cat.vel = Vector2(dir_x * randf_range(160.0, 225.0), -randf_range(120.0, 175.0))
				cat.facing = dir_x
				cat.scale_val = randf_range(0.56, 0.68)
				cat.color = palette[i % palette.size()]
				cat.phase = float(i) * 1.15
				cat.sprite_variant = 2 if (i % 2 == 0) else 3
				_cats.append(cat)
		&"nova_starry":
			for i: int in range(7):
				var st: OrbitStar = OrbitStar.new()
				st.angle = float(i) * (TAU / 7.0)
				st.radius = 66.0
				st.speed = 4.2 + float(i % 2) * 1.4
				st.size = 6.0 if (i % 2 == 0) else 4.5
				st.color = Color(1.0, 0.9, 0.3, 1.0) if (i % 2 == 0) else Color(0.45, 0.85, 1.0, 1.0)
				_stars.append(st)


func trigger_impact(fatality_data: FatalityData, impact_pos: Vector2) -> void:
	if not _fatality_active:
		_fatality_active = true
		_fatality_style = fatality_data.visual_style if fatality_data != null else &"office_explosion"
		_fatality_color = fatality_data.theme_color if fatality_data != null else Color(1.0, 0.25, 0.2, 1.0)
	_impact_triggered = true
	_impact_age = 0.0
	_victim_pos = Vector2(impact_pos.x, CombatConstants.FLOOR_Y)

	if _fatality_style == &"phantom_slashes":
		for angle_deg: float in [-35.0, 35.0]:
			var s: CrossSlash = CrossSlash.new()
			s.pos = Vector2(_victim_pos.x, CombatConstants.FLOOR_Y - 40.0)
			s.angle = deg_to_rad(angle_deg)
			s.length = 86.0
			s.thickness = 4.0
			s.color = Color(1.0, 0.55, 0.98, 1.0)
			s.lifetime = 1.15
			_slashes.append(s)


func start_win_pose(fighter_data: FighterData, winner_pos: Vector2) -> void:
	_fatality_active = false
	_win_active = true
	_win_fighter_id = fighter_data.fighter_id if fighter_data != null else &""
	_win_pos = winner_pos
	_win_age = 0.0
	_win_cats.clear()
	_win_rain.clear()
	_win_stars.clear()
	_win_floaters.clear()

	var min_fx: float = CombatConstants.ARENA_LEFT + 22.0
	var max_fx: float = CombatConstants.ARENA_RIGHT - 22.0

	match _win_fighter_id:
		&"tiger":
			# Два настоящих пиксельных полосатых кота Асанали с референса KOF 2002 (сидящий + идущий с поднятым хвостом)!
			var min_x: float = CombatConstants.ARENA_LEFT + 20.0
			var max_x: float = CombatConstants.ARENA_RIGHT - 20.0
			var left_cat_x: float = winner_pos.x - 27.0
			var right_cat_x: float = winner_pos.x + 28.0
			if left_cat_x < min_x:
				left_cat_x = winner_pos.x + 26.0
				right_cat_x = minf(winner_pos.x + 50.0, max_x)
			elif right_cat_x > max_x:
				right_cat_x = winner_pos.x - 26.0
				left_cat_x = maxf(winner_pos.x - 50.0, min_x)

			var sit_cat: StrayCat = StrayCat.new()
			sit_cat.base_pos = Vector2(left_cat_x, CombatConstants.FLOOR_Y)
			sit_cat.facing = 1.0
			sit_cat.scale_val = 0.56
			sit_cat.color = Color.WHITE
			sit_cat.phase = 0.0
			sit_cat.sitting = true
			sit_cat.sprite_variant = 0
			_win_cats.append(sit_cat)

			var walk_cat: StrayCat = StrayCat.new()
			walk_cat.base_pos = Vector2(right_cat_x, CombatConstants.FLOOR_Y)
			walk_cat.facing = -1.0 if (right_cat_x > winner_pos.x) else 1.0
			walk_cat.scale_val = 0.56
			walk_cat.color = Color.WHITE
			walk_cat.phase = 1.4
			walk_cat.sitting = true
			walk_cat.sprite_variant = 1
			_win_cats.append(walk_cat)
		&"coder":
			# Два боковых коридора матричных искр (не лезут поверх лица бойца!).
			for i: int in range(8):
				var side: float = -1.0 if (i % 2 == 0) else 1.0
				var bx: float = clampf(winner_pos.x + side * randf_range(23.0, 38.0), min_fx, max_fx)
				var rb: RainBit = RainBit.new()
				rb.pos = Vector2(bx, CombatConstants.FLOOR_Y - randf_range(10.0, 86.0))
				rb.speed = randf_range(20.0, 34.0)
				rb.glyph = "1" if (i % 2 == 0) else "0"
				rb.color = Color(0.20, 0.96, 0.72, 1.0) if (i % 3 != 0) else Color(0.45, 0.94, 1.0, 1.0)
				rb.alpha = randf_range(0.60, 0.95)
				_win_rain.append(rb)
		&"bass":
			# Поднимающиеся над сабвуферами золотые и неоновые пиксель-ноты.
			var spk_pair: PackedFloat32Array = _compute_flank_xs(winner_pos.x, 31.0, 52.0, min_fx, max_fx)
			for i: int in range(4):
				var sx: float = spk_pair[i % 2] + (-4.0 if i < 2 else 4.0)
				var nf: WinFloater = WinFloater.new()
				nf.base_x = sx
				nf.min_y = CombatConstants.FLOOR_Y - 94.0
				nf.max_y = CombatConstants.FLOOR_Y - 38.0
				nf.pos = Vector2(sx, lerpf(nf.max_y, nf.min_y, float(i) / 4.0))
				nf.speed = 20.0 + float(i % 2) * 5.0
				nf.phase = float(i) * 1.55
				nf.scale_val = 0.36 if (i % 2 == 0) else 0.42
				nf.cell_idx = 3
				_win_floaters.append(nf)
		&"phantom":
			# Фантомные ромбовидные искры по боковым флангам от фиолетовых волн.
			for i: int in range(6):
				var side: float = -1.0 if (i % 2 == 0) else 1.0
				var bx: float = clampf(winner_pos.x + side * (25.0 + float(i >> 1) * 6.5), min_fx, max_fx)
				var sf: WinFloater = WinFloater.new()
				sf.base_x = bx
				sf.min_y = CombatConstants.FLOOR_Y - 90.0
				sf.max_y = CombatConstants.FLOOR_Y - 14.0
				sf.pos = Vector2(bx, lerpf(sf.max_y, sf.min_y, float(i) / 6.0))
				sf.speed = 24.0 + float(i % 3) * 4.0
				sf.phase = float(i) * 1.05
				sf.scale_val = 0.30 + float(i % 2) * 0.09
				sf.cell_idx = 5
				_win_floaters.append(sf)
		&"nova":
			# Высокое космическое кольцо из звёзд и астральных вихрей над плечами и вокруг силуэта.
			for i: int in range(6):
				var st: OrbitStar = OrbitStar.new()
				st.angle = float(i) * (TAU / 6.0)
				st.radius = 33.0
				st.speed = 1.65
				st.size = 0.44 if (i % 2 == 0) else 0.39
				st.color = Color(1.0, 0.94, 0.55, 1.0) if (i % 2 == 0) else Color(0.70, 0.92, 1.0, 1.0)
				st.cell_idx = 6 if (i % 2 == 0) else 7
				_win_stars.append(st)


func process(delta: float) -> bool:
	var dirty: bool = false

	if _fatality_active:
		dirty = true
		_fatality_age += delta
		if _impact_triggered:
			_impact_age += delta

		if _fatality_style == &"coder_bsod":
			for rb: RainBit in _rain_bits:
				rb.pos.y += rb.speed * delta
				if rb.pos.y > CombatConstants.FLOOR_Y + 6.0:
					rb.pos.y = randf_range(18.0, 60.0)
					rb.pos.x = _victim_pos.x + randf_range(-95.0, 95.0)
		elif _fatality_style == &"phantom_slashes":
			if not _impact_triggered:
				_slash_spawn_accum += delta
				if _slash_spawn_accum >= 0.085:
					_slash_spawn_accum = 0.0
					var sl: CrossSlash = CrossSlash.new()
					sl.pos = Vector2(
						_victim_pos.x + randf_range(-16.0, 16.0),
						CombatConstants.FLOOR_Y - randf_range(14.0, 64.0)
					)
					sl.angle = randf_range(-1.2, 1.2)
					sl.length = randf_range(34.0, 56.0)
					sl.thickness = 2.0
					sl.color = Color(0.84, 0.34, 1.0, 1.0)
					sl.lifetime = 0.95
					_slashes.append(sl)
			for i: int in range(_slashes.size() - 1, -1, -1):
				_slashes[i].age += delta
				if _slashes[i].age >= _slashes[i].lifetime:
					_slashes.remove_at(i)
		elif _fatality_style == &"tiger_cats":
			for cat: StrayCat in _cats:
				cat.vel.y += 420.0 * delta
				cat.base_pos += cat.vel * delta
				if cat.base_pos.y >= CombatConstants.FLOOR_Y:
					cat.base_pos.y = CombatConstants.FLOOR_Y
					var to_victim: float = signf(_victim_pos.x - cat.base_pos.x)
					if absf(_victim_pos.x - cat.base_pos.x) > 56.0 and to_victim != 0.0:
						cat.facing = to_victim
					elif _impact_triggered:
						cat.facing = signf(cat.base_pos.x - _victim_pos.x)
						if cat.facing == 0.0:
							cat.facing = 1.0
					cat.vel = Vector2(cat.facing * randf_range(145.0, 210.0), -randf_range(115.0, 165.0))
		elif _fatality_style == &"nova_starry":
			for st: OrbitStar in _stars:
				st.angle += st.speed * delta
				if not _impact_triggered:
					st.radius = maxf(st.radius - 52.0 * delta, 14.0)
				else:
					st.radius = minf(st.radius + 90.0 * delta, 84.0)

	if _win_active:
		dirty = true
		_win_age += delta
		for rb: RainBit in _win_rain:
			rb.pos.y -= rb.speed * delta
			if rb.pos.y < CombatConstants.FLOOR_Y - 92.0:
				rb.pos.y = CombatConstants.FLOOR_Y - 10.0
		for fl: WinFloater in _win_floaters:
			fl.pos.y -= fl.speed * delta
			if fl.pos.y < fl.min_y:
				fl.pos.y = fl.max_y
			fl.pos.x = fl.base_x + sin(_win_age * 3.6 + fl.phase) * 2.5
		for st: OrbitStar in _win_stars:
			st.angle += st.speed * delta

	return dirty


func draw(canvas: CanvasItem) -> void:
	if _fatality_active:
		_draw_fatality(canvas)
	if _win_active:
		_draw_win_props(canvas)


func _draw_fatality(canvas: CanvasItem) -> void:
	var center: Vector2 = Vector2(_victim_pos.x, CombatConstants.FLOOR_Y - 42.0)
	match _fatality_style:
		&"coder_bsod":
			_draw_coder_bsod(canvas, center)
		&"bass_sonic":
			_draw_bass_sonic(canvas, center)
		&"phantom_slashes":
			_draw_phantom_slashes(canvas, center)
		&"tiger_cats":
			_draw_tiger_cats(canvas, center)
		&"nova_starry":
			_draw_nova_starry(canvas, center)


func _draw_coder_bsod(canvas: CanvasItem, center: Vector2) -> void:
	var font: Font = ThemeDB.fallback_font
	if font != null:
		for rb: RainBit in _rain_bits:
			canvas.draw_string(
				font,
				rb.pos,
				rb.glyph,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1.0,
				9,
				Color(rb.color.r, rb.color.g, rb.color.b, rb.alpha * 0.9)
			)

	if not _impact_triggered:
		var pulse: float = 0.5 + 0.5 * sin(_fatality_age * 16.0)
		var rect_size: Vector2 = Vector2(50.0, 88.0)
		var tl: Vector2 = Vector2(_victim_pos.x - rect_size.x * 0.5, CombatConstants.FLOOR_Y - rect_size.y)
		var col: Color = Color(0.18, 0.98, 0.68, 0.65 + 0.35 * pulse)
		canvas.draw_rect(Rect2(tl, rect_size), col, false, 1.5)
		if font != null:
			canvas.draw_string(font, tl + Vector2(-8.0, -4.0), "[KILL -9 PROD]", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 7, col)
		return

	# Модалка BSOD с глючными сканлайнами на месте цели!
	var box_pos: Vector2 = Vector2(clampf(center.x - 76.0, 12.0, 316.0), clampf(center.y - 44.0, 50.0, 152.0))
	var box_size: Vector2 = Vector2(152.0, 68.0)
	var fade: float = clampf(1.0 - maxf(_impact_age - 1.2, 0.0) * 1.5, 0.0, 1.0)
	var jitter_x: float = sin(_impact_age * 52.0) * (3.5 if _impact_age < 0.25 else 0.7)
	var rect: Rect2 = Rect2(box_pos + Vector2(jitter_x, 0.0), box_size)

	canvas.draw_rect(rect, Color(0.06, 0.30, 0.78, 0.94 * fade), true)
	canvas.draw_rect(rect, Color(0.45, 0.94, 1.0, 0.95 * fade), false, 1.5)
	canvas.draw_rect(Rect2(rect.position, Vector2(box_size.x, 11.0)), Color(0.12, 0.92, 0.68, 0.9 * fade), true)

	if font != null:
		var title_col: Color = Color(0.02, 0.08, 0.16, fade)
		var white_col: Color = Color(0.95, 0.98, 1.0, fade)
		var err_col: Color = Color(0.68, 0.94, 1.0, fade)
		canvas.draw_string(font, rect.position + Vector2(5.0, 9.0), "BLUE SCREEN OF DEATH", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 7, title_col)
		canvas.draw_string(font, rect.position + Vector2(8.0, 27.0), ":(", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, white_col)
		canvas.draw_string(font, rect.position + Vector2(28.0, 24.0), "CRITICAL FATAL EXCEPTION", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 7, white_col)
		canvas.draw_string(font, rect.position + Vector2(28.0, 35.0), "ERR: 0xDEAD_0404_KOF", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 7, err_col)
		canvas.draw_string(font, rect.position + Vector2(8.0, 52.0), "DUMPING MEMORY... 100% OK", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 7, Color(0.32, 1.0, 0.72, fade))
		canvas.draw_string(font, rect.position + Vector2(8.0, 62.0), "REBOOT COLLEAGUE? [Y/N]", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 7, white_col)


func _draw_bass_sonic(canvas: CanvasItem, center: Vector2) -> void:
	var thump: float = absf(sin((_impact_age if _impact_triggered else _fatality_age) * 34.0))
	var fade: float = clampf(1.0 - maxf(_impact_age - 1.2, 0.0) * 1.5, 0.0, 1.0) if _impact_triggered else 1.0

	# Две огромные студийные колонки слева и справа от цели.
	for side: float in [-1.0, 1.0]:
		var spk_x: float = _victim_pos.x + side * 46.0 - 13.0
		var spk_y: float = CombatConstants.FLOOR_Y - 56.0 - (thump * 2.5 if _impact_triggered else thump * 1.2)
		var cabinet: Rect2 = Rect2(spk_x, spk_y, 26.0, 56.0)
		canvas.draw_rect(cabinet, Color(0.10, 0.12, 0.18, 0.96 * fade), true)
		canvas.draw_rect(cabinet, Color(0.28, 0.85, 1.0, 0.9 * fade), false, 1.2)

		var woofer_pos: Vector2 = Vector2(spk_x + 13.0, spk_y + 37.0)
		var woofer_r: float = 9.0 + thump * (3.5 if _impact_triggered else 1.8)
		canvas.draw_circle(woofer_pos, woofer_r, Color(0.18, 0.24, 0.34, fade))
		canvas.draw_arc(woofer_pos, woofer_r, 0.0, TAU, 18, Color(0.32, 0.88, 1.0, fade), 1.6)
		canvas.draw_circle(woofer_pos, 3.5 + thump * 1.5, Color(0.85, 0.98, 1.0, fade))

		var tweeter_pos: Vector2 = Vector2(spk_x + 13.0, spk_y + 14.0)
		canvas.draw_arc(tweeter_pos, 5.0 + thump, 0.0, TAU, 14, Color(1.0, 0.85, 0.32, fade), 1.4)

	# 10-полосный неон-эквалайзер за спиной.
	var eq_count: int = 10
	for i: int in range(eq_count):
		var bx: float = _victim_pos.x - 30.0 + float(i) * 6.2
		var wave: float = 0.35 + 0.65 * absf(sin((_fatality_age * 14.0) + float(i) * 0.7))
		var max_h: float = 98.0 if _impact_triggered else (18.0 + _fatality_age * 42.0)
		var bar_h: float = max_h * wave
		var bar_col: Color = Color(0.22, 0.84, 1.0, 0.75 * fade) if (i % 2 == 0) else Color(1.0, 0.84, 0.26, 0.75 * fade)
		canvas.draw_rect(Rect2(bx, CombatConstants.FLOOR_Y - bar_h, 4.5, bar_h), bar_col, true)

	if _impact_triggered:
		for ring_i: int in range(3):
			var r: float = fmod(_impact_age * 210.0 + float(ring_i) * 28.0, 96.0)
			var a: float = clampf((1.0 - r / 96.0) * fade, 0.0, 1.0)
			canvas.draw_arc(center, r, 0.0, TAU, 28, Color(0.5, 0.96, 1.0, a), 2.5)


func _draw_phantom_slashes(canvas: CanvasItem, center: Vector2) -> void:
	for sl: CrossSlash in _slashes:
		var fade: float = 1.0 - clampf(sl.age / sl.lifetime, 0.0, 1.0)
		var dir: Vector2 = Vector2(cos(sl.angle), sin(sl.angle)) * (sl.length * 0.5)
		var p1: Vector2 = sl.pos - dir
		var p2: Vector2 = sl.pos + dir
		canvas.draw_line(p1, p2, Color(sl.color.r, sl.color.g, sl.color.b, 0.85 * fade), sl.thickness + 2.5)
		canvas.draw_line(p1, p2, Color(1.0, 0.95, 1.0, fade), maxf(1.0, sl.thickness * 0.5))

	if _impact_triggered:
		var flash_a: float = clampf(1.0 - _impact_age * 2.2, 0.0, 1.0)
		if flash_a > 0.01:
			canvas.draw_circle(center, 22.0 + _impact_age * 60.0, Color(0.95, 0.4, 1.0, 0.35 * flash_a))


func _draw_tiger_cats(canvas: CanvasItem, center: Vector2) -> void:
	for cat: StrayCat in _cats:
		var air_variant: int = 2 if cat.base_pos.y >= CombatConstants.FLOOR_Y - 5.0 else 3
		_draw_pixel_cat(
			canvas,
			cat.base_pos,
			cat.facing,
			cat.scale_val,
			cat.color,
			1.0,
			false,
			cat.phase,
			air_variant
		)

	if not _impact_triggered:
		# Комичные кошачьи царапины во время схватки.
		for k: int in range(3):
			var off: Vector2 = Vector2(sin(_fatality_age * 18.0 + float(k) * 2.0) * 14.0, -32.0 - float(k) * 10.0)
			canvas.draw_line(
				center + off + Vector2(-10.0, -6.0),
				center + off + Vector2(10.0, 6.0),
				Color(1.0, 0.88, 0.32, 0.85),
				1.6
			)
	else:
		# Тройной когтистый росчерк на весь экран!
		var fade: float = clampf(1.0 - _impact_age * 1.4, 0.0, 1.0)
		if fade > 0.01:
			for c_idx: int in range(-1, 2):
				var shift: Vector2 = Vector2(float(c_idx) * 10.0, float(c_idx) * -7.0)
				var a: Vector2 = center + shift + Vector2(-42.0, -28.0)
				var b: Vector2 = center + shift + Vector2(42.0, 28.0)
				canvas.draw_line(a, b, Color(1.0, 0.72, 0.16, 0.9 * fade), 4.0)
				canvas.draw_line(a, b, Color(1.0, 0.98, 0.85, fade), 1.6)


func _draw_nova_starry(canvas: CanvasItem, center: Vector2) -> void:
	var fade: float = clampf(1.0 - maxf(_impact_age - 1.15, 0.0) * 1.6, 0.0, 1.0) if _impact_triggered else 1.0
	var prev_pt: Vector2 = Vector2.ZERO
	for i: int in range(_stars.size()):
		var st: OrbitStar = _stars[i]
		var pt: Vector2 = center + Vector2(cos(st.angle) * st.radius, sin(st.angle) * st.radius * 0.65)
		if i > 0:
			canvas.draw_line(prev_pt, pt, Color(0.45, 0.86, 1.0, 0.35 * fade), 1.0)
		_draw_four_point_star(canvas, pt, st.size, Color(st.color.r, st.color.g, st.color.b, fade))
		prev_pt = pt

	if _impact_triggered:
		var beam_w: float = (18.0 + sin(_impact_age * 24.0) * 4.0) * fade
		if beam_w > 0.5:
			canvas.draw_rect(
				Rect2(center.x - beam_w * 0.5, 0.0, beam_w, CombatConstants.FLOOR_Y),
				Color(0.35, 0.82, 1.0, 0.35 * fade),
				true
			)
			canvas.draw_rect(
				Rect2(center.x - beam_w * 0.22, 0.0, beam_w * 0.44, CombatConstants.FLOOR_Y),
				Color(1.0, 0.96, 0.72, 0.85 * fade),
				true
			)
		_draw_four_point_star(canvas, center, 44.0 * fade, Color(1.0, 0.92, 0.4, fade))
		_draw_four_point_star(canvas, center, 28.0 * fade, Color(1.0, 1.0, 1.0, fade))


func _draw_win_props(canvas: CanvasItem) -> void:
	var min_fx: float = CombatConstants.ARENA_LEFT + 22.0
	var max_fx: float = CombatConstants.ARENA_RIGHT - 22.0
	var props_tex: Texture2D = _get_win_props_tex()

	match _win_fighter_id:
		&"tiger":
			for cat: StrayCat in _win_cats:
				var bob: float = 1.0 if sin(_win_age * 4.5 + cat.phase) > 0.35 else 0.0
				_draw_pixel_cat(
					canvas,
					cat.base_pos - Vector2(0.0, bob),
					cat.facing,
					cat.scale_val,
					cat.color,
					1.0,
					true,
					_win_age + cat.phase,
					cat.sprite_variant
				)
		&"coder":
			var open_dir: float = -1.0 if _win_pos.x > 255.0 else 1.0
			var laptop_x: float = clampf(_win_pos.x + open_dir * 30.0, min_fx, max_fx)
			var badge_x: float = _win_pos.x - open_dir * 27.0
			var badge_y: float = CombatConstants.FLOOR_Y - 58.0
			if badge_x < min_fx or badge_x > max_fx:
				badge_x = clampf(_win_pos.x + open_dir * 32.0, min_fx, max_fx)
				badge_y = CombatConstants.FLOOR_Y - 64.0
			var badge_bob: float = 2.0 * sin(_win_age * 4.2)

			if props_tex != null:
				_draw_win_prop(canvas, Vector2(laptop_x, CombatConstants.FLOOR_Y), 0, -open_dir, Vector2(0.56, 0.56), 1.0, true)
				_draw_win_prop(canvas, Vector2(badge_x, badge_y + badge_bob), 1, 1.0, Vector2(0.46, 0.46), 0.94, false)
			# Чёткие 2x2 пиксельные искры кода по бокам (без размытия текста поверх лица).
			for rb: RainBit in _win_rain:
				var px: float = roundf(rb.pos.x)
				var py: float = roundf(rb.pos.y)
				var h_ratio: float = clampf((CombatConstants.FLOOR_Y - py) / 90.0, 0.0, 1.0)
				var fade_edge: float = sin(h_ratio * PI)
				var col: Color = Color(rb.color.r, rb.color.g, rb.color.b, rb.alpha * fade_edge)
				canvas.draw_rect(Rect2(px - 1.0, py - 1.0, 4.0, 4.0), Color(0.02, 0.08, 0.12, 0.65 * col.a), true)
				canvas.draw_rect(Rect2(px, py, 2.0, 2.0), col, true)
				if rb.glyph == "1":
					canvas.draw_rect(Rect2(px, py - 3.0, 2.0, 2.0), Color(col.r, col.g, col.b, col.a * 0.55), true)

		&"bass":
			var beat: float = pow(0.5 + 0.5 * sin(_win_age * 11.0), 2.0)
			var spk_xs: PackedFloat32Array = _compute_flank_xs(_win_pos.x, 31.0, 52.0, min_fx, max_fx)
			for i: int in range(spk_xs.size()):
				var sx: float = spk_xs[i]
				var s_dir: float = -1.0 if sx > _win_pos.x else 1.0
				var ripple_r: float = 9.0 + beat * 9.0
				var ripple_pts: PackedVector2Array = _build_floor_ellipse(Vector2(sx, CombatConstants.FLOOR_Y + 1.0), ripple_r, 3.2)
				canvas.draw_polyline(ripple_pts, Color(0.28, 0.88, 1.0, 0.50 * (1.0 - beat * 0.65)), 1.4)
				if props_tex != null:
					var spk_scale: Vector2 = Vector2(0.58 - 0.02 * beat, 0.58 + 0.038 * beat)
					_draw_win_prop(canvas, Vector2(sx, CombatConstants.FLOOR_Y), 2, s_dir, spk_scale, 1.0, true)
				else:
					var h: float = 10.0 + 16.0 * beat
					canvas.draw_rect(Rect2(sx - 6.0, CombatConstants.FLOOR_Y - h, 12.0, h), Color(0.25, 0.86, 1.0, 0.8), true)
			if props_tex != null:
				for fl: WinFloater in _win_floaters:
					var t: float = clampf((fl.max_y - fl.pos.y) / maxf(fl.max_y - fl.min_y, 1.0), 0.0, 1.0)
					var env: float = sin(t * PI)
					_draw_win_prop(canvas, fl.pos, fl.cell_idx, 1.0, Vector2(fl.scale_val, fl.scale_val), env * 0.95, false)

		&"phantom":
			var flank_xs: PackedFloat32Array = _compute_flank_xs(_win_pos.x, 27.0, 48.0, min_fx, max_fx)
			var breathe: float = 0.5 + 0.5 * sin(_win_age * 5.0)
			if props_tex != null:
				for i: int in range(flank_xs.size()):
					var wx: float = flank_xs[i]
					var dir_w: float = -1.0 if wx < _win_pos.x else 1.0
					var sc: Vector2 = Vector2(0.52 + 0.03 * breathe, 0.56 + 0.04 * breathe)
					_draw_win_prop(canvas, Vector2(wx, CombatConstants.FLOOR_Y - 3.0), 4, dir_w, sc, 0.84 + 0.16 * breathe, true)
				for fl: WinFloater in _win_floaters:
					var t: float = clampf((fl.max_y - fl.pos.y) / maxf(fl.max_y - fl.min_y, 1.0), 0.0, 1.0)
					var env: float = sin(t * PI)
					_draw_win_prop(canvas, fl.pos, fl.cell_idx, 1.0, Vector2(fl.scale_val, fl.scale_val), env * 0.92, false)
			else:
				for i: int in range(3):
					var ang: float = _win_age * 2.4 + float(i) * (TAU / 3.0)
					var pt: Vector2 = _win_pos + Vector2(cos(ang) * 24.0, -44.0 + sin(ang * 1.3) * 12.0)
					canvas.draw_line(pt - Vector2(7.0, 4.0), pt + Vector2(7.0, -4.0), Color(0.84, 0.34, 1.0, 0.85), 1.8)

		&"nova":
			var halo_center: Vector2 = Vector2(_win_pos.x, CombatConstants.FLOOR_Y - 64.0)
			# Сначала задняя дуга (приглушена за плечами/головой), затем передняя дуга орбиты.
			for pass_front: int in range(2):
				var want_front: bool = (pass_front == 1)
				for i: int in range(_win_stars.size()):
					var st: OrbitStar = _win_stars[i]
					var s_sin: float = sin(st.angle)
					var is_front: bool = (s_sin >= 0.0)
					if is_front != want_front:
						continue
					var dx: float = cos(st.angle) * st.radius
					var dy: float = s_sin * 10.5
					var pt: Vector2 = halo_center + Vector2(dx, dy)
					pt.x = clampf(pt.x, CombatConstants.ARENA_LEFT + 14.0, CombatConstants.ARENA_RIGHT - 14.0)
					var behind_head: bool = (not is_front and absf(dx) < 19.0)
					var depth_alpha: float = 0.24 if behind_head else (0.72 + 0.28 * clampf(s_sin * 0.5 + 0.5, 0.0, 1.0))
					var twinkle: float = 0.92 + 0.14 * sin(_win_age * 7.0 + float(i) * 1.3)
					var sc_val: float = st.size * twinkle * (0.74 if behind_head else 1.0)
					if props_tex != null:
						_draw_win_prop(canvas, pt, st.cell_idx, 1.0, Vector2(sc_val, sc_val), depth_alpha, false)
					else:
						_draw_four_point_star(canvas, pt, sc_val * 10.0, Color(st.color.r, st.color.g, st.color.b, depth_alpha))


func _compute_flank_xs(center_x: float, offset_a: float, offset_b: float, min_x: float, max_x: float) -> PackedFloat32Array:
	var left_x: float = center_x - offset_a
	var right_x: float = center_x + offset_a
	if left_x < min_x:
		return PackedFloat32Array([center_x + offset_a, minf(center_x + offset_b, max_x)])
	if right_x > max_x:
		return PackedFloat32Array([maxf(center_x - offset_b, min_x), center_x - offset_a])
	return PackedFloat32Array([left_x, right_x])


func _build_floor_ellipse(center: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	const SEGMENTS: int = 16
	for i: int in range(SEGMENTS + 1):
		var a: float = float(i % SEGMENTS) * TAU / float(SEGMENTS)
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


func _get_win_props_tex() -> Texture2D:
	if not _win_props_checked:
		_win_props_checked = true
		if ResourceLoader.exists(WIN_PROPS_PATH):
			_win_props_tex = load(WIN_PROPS_PATH) as Texture2D
	return _win_props_tex


func _draw_win_prop(
	canvas: CanvasItem,
	pos: Vector2,
	cell_idx: int,
	facing: float,
	scale_vec: Vector2,
	alpha: float,
	grounded: bool
) -> void:
	var tex: Texture2D = _get_win_props_tex()
	if tex == null:
		return
	var idx: int = clampi(cell_idx, 0, 7)
	var top_y: float = (-PROP_CELL_PX + 2.0) if grounded else (-PROP_CELL_PX * 0.5)
	var dst_rect: Rect2 = Rect2(-PROP_CELL_PX * 0.5, top_y, PROP_CELL_PX, PROP_CELL_PX)
	var src_rect: Rect2 = Rect2(float(idx) * PROP_CELL_PX, 0.0, PROP_CELL_PX, PROP_CELL_PX)
	var mod_col: Color = Color(1.0, 1.0, 1.0, clampf(alpha, 0.0, 1.0))
	canvas.draw_set_transform(Vector2(roundf(pos.x), roundf(pos.y)), 0.0, Vector2(facing * scale_vec.x, scale_vec.y))
	canvas.draw_texture_rect_region(tex, dst_rect, src_rect, mod_col)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _get_tiger_cats_tex() -> Texture2D:
	if not _tiger_cats_checked:
		_tiger_cats_checked = true
		if ResourceLoader.exists(TIGER_CATS_PATH):
			_tiger_cats_tex = load(TIGER_CATS_PATH) as Texture2D
	return _tiger_cats_tex


func _draw_pixel_cat(
	canvas: CanvasItem,
	foot_pos: Vector2,
	facing: float,
	scale_val: float,
	coat_color: Color,
	alpha: float,
	sitting: bool,
	anim_t: float,
	sprite_variant: int = 0
) -> void:
	var tex: Texture2D = _get_tiger_cats_tex()
	if tex != null:
		var v: int = clampi(sprite_variant, 0, 3)
		var dst_rect: Rect2 = Rect2(-CAT_CELL_PX * 0.5, -CAT_CELL_PX + 2.0, CAT_CELL_PX, CAT_CELL_PX)
		var src_rect: Rect2 = Rect2(float(v) * CAT_CELL_PX, 0.0, CAT_CELL_PX, CAT_CELL_PX)
		var mod_col: Color = Color(coat_color.r, coat_color.g, coat_color.b, alpha)
		canvas.draw_set_transform(Vector2(roundf(foot_pos.x), roundf(foot_pos.y)), 0.0, Vector2(facing * scale_val, scale_val))
		canvas.draw_texture_rect_region(tex, dst_rect, src_rect, mod_col)
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return

	var col: Color = Color(coat_color.r, coat_color.g, coat_color.b, alpha)
	var dark_stripe: Color = col.darkened(0.45)
	var eye_col: Color = Color(1.0, 0.96, 0.55, alpha)
	var nose_col: Color = Color(1.0, 0.62, 0.68, alpha)
	var s: float = scale_val

	canvas.draw_set_transform(foot_pos, 0.0, Vector2(facing * s, s))
	# Тело кота (сидя или в прыжке).
	if sitting:
		canvas.draw_rect(Rect2(-6.0, -14.0, 12.0, 14.0), col, true)
		canvas.draw_rect(Rect2(-6.0, -14.0, 12.0, 14.0), dark_stripe, false, 1.0)
		canvas.draw_rect(Rect2(-4.0, -9.0, 3.0, 2.0), dark_stripe, true)
		canvas.draw_rect(Rect2(-4.0, -5.0, 3.0, 2.0), dark_stripe, true)
		# Голова
		canvas.draw_rect(Rect2(-4.0, -23.0, 10.0, 9.0), col, true)
		canvas.draw_rect(Rect2(-4.0, -23.0, 10.0, 9.0), dark_stripe, false, 1.0)
		# Острые уши
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(-4.0, -23.0), Vector2(-1.0, -28.0), Vector2(1.0, -23.0)]), col)
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(2.0, -23.0), Vector2(5.0, -28.0), Vector2(6.0, -23.0)]), col)
		# Глаза и розовый носик
		canvas.draw_rect(Rect2(-1.0, -20.0, 2.0, 2.0), eye_col, true)
		canvas.draw_rect(Rect2(3.0, -20.0, 2.0, 2.0), eye_col, true)
		canvas.draw_rect(Rect2(1.5, -17.0, 2.0, 1.5), nose_col, true)
		# Виляющий полосатый хвост
		var wag: float = sin(anim_t * 6.0) * 3.0
		canvas.draw_line(Vector2(-5.0, -3.0), Vector2(-10.0, -10.0 + wag), col, 2.5)
		canvas.draw_line(Vector2(-8.0, -7.0 + wag * 0.5), Vector2(-11.0, -13.0 + wag), dark_stripe, 2.0)
	else:
		# Прыгающий боевой кот!
		canvas.draw_rect(Rect2(-9.0, -11.0, 16.0, 9.0), col, true)
		canvas.draw_rect(Rect2(-9.0, -11.0, 16.0, 9.0), dark_stripe, false, 1.0)
		canvas.draw_rect(Rect2(-5.0, -10.0, 2.0, 5.0), dark_stripe, true)
		canvas.draw_rect(Rect2(0.0, -10.0, 2.0, 5.0), dark_stripe, true)
		canvas.draw_rect(Rect2(3.0, -17.0, 9.0, 8.0), col, true)
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(4.0, -17.0), Vector2(6.0, -21.0), Vector2(8.0, -17.0)]), col)
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(8.0, -17.0), Vector2(10.0, -21.0), Vector2(12.0, -17.0)]), col)
		canvas.draw_rect(Rect2(8.0, -14.0, 2.0, 2.0), eye_col, true)
		canvas.draw_line(Vector2(-9.0, -7.0), Vector2(-14.0, -13.0), col, 2.2)

	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_four_point_star(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	if radius <= 0.5:
		return
	var inner: float = radius * 0.28
	var pts: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(inner, -inner),
		center + Vector2(radius, 0.0),
		center + Vector2(inner, inner),
		center + Vector2(0.0, radius),
		center + Vector2(-inner, inner),
		center + Vector2(-radius, 0.0),
		center + Vector2(-inner, -inner),
	])
	canvas.draw_colored_polygon(pts, color)
