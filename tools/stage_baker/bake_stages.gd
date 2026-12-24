extends SceneTree
## «Оцифровка» фотографий в фоны арен (Шаг 10.2) — как Mortal Kombat 90-х превращал фото в игровую графику.
##
## Запуск из папки проекта (окно не открывается):
##   Godot_v4.8-stable_win64_console.exe --headless --path . -s res://tools/stage_baker/bake_stages.gd
##   ... -- --debug <папка>   — дополнительно сохранит превью с линией пола и силуэтами бойцов (для подбора кадра)
## Затем открой редактор Godot — он импортирует новые PNG.
##
## Конвейер для каждой арены:
##   1. вырезать из фото кадр 16:9 (crop) — в нижней части кадра должен быть пол;
##   2. уменьшить до логических 480×270 (Lanczos — мягкое усреднение соседних пикселей);
##   3. цветокоррекция: яркость, контраст, насыщенность — фон чуть приглушен, чтобы бойцы «читались»;
##   4. (опционально) дорисовать перспективный пол, если на фото его нет на нужной высоте;
##   5. палитра из N цветов (k-means) + упорядоченный дизеринг Байера — «16-битный» оцифрованный вид;
##   6. увеличить ×2 «пиксель в пиксель» (nearest) до 960×540 и сохранить PNG.
## Исходники лежат в source_photos/ рядом с .gdignore — Godot их не импортирует и не кладет в сборку.

const SRC_DIR: String = "res://assets/sprites/stages/source_photos/"
const OUT_DIR: String = "res://assets/sprites/stages/"
const W: int = 480
const H: int = 270
const FEET_Y: int = 230  # линия ступней бойцов (CombatConstants.FLOOR_Y)

# Порог-матрица Байера 4×4: «шахматный» узор, которым дизеринг имитирует промежуточные цвета.
const BAYER_4X4: Array[int] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]


## Рецепт одной арены: откуда брать кадр и как его обработать.
class Recipe:
	var id: String = ""
	var photo: String = ""
	var crop: Rect2i = Rect2i()
	var brightness: float = -0.03
	var contrast: float = 1.0
	var saturation: float = 0.92
	var colors: int = 48
	var dither: float = 0.05
	var vignette: float = 0.22
	## >= 0 — нарисовать пол от этой строки (логические px) до низа кадра.
	var floor_top: int = -1
	var floor_color: Color = Color(0.7, 0.7, 0.72)
	## 0..1: насколько глянцевый пол отражает то, что стоит над ним (полки супермаркета на плитке).
	var reflection: float = 0.0

	func _init(p_id: String, p_photo: String, p_crop: Rect2i) -> void:
		id = p_id
		photo = p_photo
		crop = p_crop


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var debug_dir: String = args[1] if args.size() > 1 and args[0] == "--debug" else ""

	var recipes: Array[Recipe] = []

	var corridor: Recipe = Recipe.new("stage_bc_corridor", "bc_corridor.jpg", Rect2i(0, 300, 720, 405))
	recipes.append(corridor)

	var open_space: Recipe = Recipe.new("stage_open_space", "open_space.jpg", Rect2i(0, 0, 1280, 720))
	recipes.append(open_space)

	var porch: Recipe = Recipe.new("stage_bc_porch", "bc_porch.jpg", Rect2i(0, 168, 408, 230))
	recipes.append(porch)

	# Кадр поднят, чтобы водяной знак в правом нижнем углу фото не попал в арену.
	var lobby: Recipe = Recipe.new("stage_bc_lobby", "bc_lobby.jpg", Rect2i(0, 150, 960, 540))
	lobby.brightness = 0.02
	recipes.append(lobby)

	var market: Recipe = Recipe.new("stage_supermarket", "supermarket_tea.jpg", Rect2i(0, 120, 1440, 810))
	# Пестрые полки спорят с бойцами за внимание — приглушаем их сильнее, чем другие арены.
	market.saturation = 0.78
	market.contrast = 0.9
	market.brightness = -0.05
	market.floor_top = 212
	market.floor_color = Color(0.56, 0.58, 0.62)
	market.reflection = 0.28
	recipes.append(market)

	var started: int = Time.get_ticks_msec()
	for r: Recipe in recipes:
		_bake(r, debug_dir)
	print("STAGES: done in %.1f s" % (float(Time.get_ticks_msec() - started) / 1000.0))
	quit()


func _bake(r: Recipe, debug_dir: String) -> void:
	var img: Image = Image.load_from_file(ProjectSettings.globalize_path(SRC_DIR + r.photo))
	if img == null or img.is_empty():
		push_error("STAGES: не удалось открыть " + r.photo)
		return
	img.convert(Image.FORMAT_RGB8)
	var crop: Rect2i = r.crop
	if crop.size.x <= 0:
		crop = Rect2i(0, 0, img.get_width(), img.get_height())
	img = img.get_region(crop)
	img.resize(W, H, Image.INTERPOLATE_LANCZOS)

	# Работаем с «сырыми» байтами RGB8 — в разы быстрее, чем get_pixel()/set_pixel() на каждый пиксель.
	var src: PackedByteArray = img.get_data()
	var rgb: PackedFloat32Array = PackedFloat32Array()
	rgb.resize(W * H * 3)
	for i: int in range(W * H * 3):
		rgb[i] = float(src[i]) / 255.0

	_grade(rgb, r)
	if r.floor_top >= 0:
		_paint_floor(rgb, r)
	_vignette(rgb, r.vignette)
	var palette: PackedFloat32Array = _kmeans_palette(rgb, r.colors)
	var out: PackedByteArray = _quantize(rgb, palette, r.dither)

	var small: Image = Image.create_from_data(W, H, false, Image.FORMAT_RGB8, out)
	if debug_dir != "":
		_save_debug(small, debug_dir.path_join(r.id + "_debug.png"))
	small.resize(W * 2, H * 2, Image.INTERPOLATE_NEAREST)
	var path: String = OUT_DIR + r.id + ".png"
	var err: Error = small.save_png(path)
	print("STAGES: %s  <- %s %s  palette=%d  err=%d" % [path, r.photo, r.crop, r.colors, err])


## Яркость / контраст (вокруг серого 0.5) / насыщенность (смешивание с яркостью пикселя).
func _grade(rgb: PackedFloat32Array, r: Recipe) -> void:
	for p: int in range(W * H):
		var i: int = p * 3
		var cr: float = (rgb[i] - 0.5) * r.contrast + 0.5 + r.brightness
		var cg: float = (rgb[i + 1] - 0.5) * r.contrast + 0.5 + r.brightness
		var cb: float = (rgb[i + 2] - 0.5) * r.contrast + 0.5 + r.brightness
		var luma: float = 0.299 * cr + 0.587 * cg + 0.114 * cb
		rgb[i] = clampf(luma + (cr - luma) * r.saturation, 0.0, 1.0)
		rgb[i + 1] = clampf(luma + (cg - luma) * r.saturation, 0.0, 1.0)
		rgb[i + 2] = clampf(luma + (cb - luma) * r.saturation, 0.0, 1.0)


## Перспективный плиточный пол: швы — линии с одинаковым шагом «в глубину», сходящиеся к центру.
## Толщина шва считается через производную координаты, поэтому линии везде ровно ~1 px.
func _paint_floor(rgb: PackedFloat32Array, r: Recipe) -> void:
	var horizon: float = float(r.floor_top) - 90.0
	var span: float = float(H) - horizon
	for y: int in range(r.floor_top, H):
		var dy: float = float(y) - horizon
		var depth: float = span / dy                      # 1 у нижнего края, больше — вдали
		var d_depth: float = span / (dy * dy)              # насколько меняется глубина за 1 px
		var row_t: float = float(y - r.floor_top) / float(H - r.floor_top)
		var shade: float = lerpf(0.78, 1.04, row_t)        # дальняя часть пола темнее
		var blend: float = clampf(float(y - r.floor_top) / 4.0, 0.0, 1.0)
		for x: int in range(W):
			var u: float = (float(x) - float(W) * 0.5) / dy * 6.0
			var du: float = 6.0 / dy
			var seam: bool = fposmod(depth * 3.0, 1.0) < 3.0 * d_depth or fposmod(u, 1.0) < du
			var k: float = shade * (0.82 if seam else 1.0)
			var fr: float = r.floor_color.r * k
			var fg: float = r.floor_color.g * k
			var fb: float = r.floor_color.b * k
			# Отражение: берем пиксель, зеркальный относительно линии пола, и подмешиваем, затухая вглубь.
			var mirror_y: int = 2 * r.floor_top - y - 1
			if r.reflection > 0.0 and mirror_y >= 0:
				var m: int = (mirror_y * W + x) * 3
				var refl: float = r.reflection * (1.0 - row_t * 0.7)
				fr = lerpf(fr, rgb[m], refl)
				fg = lerpf(fg, rgb[m + 1], refl)
				fb = lerpf(fb, rgb[m + 2], refl)
			var i: int = (y * W + x) * 3
			rgb[i] = lerpf(rgb[i], fr, blend)
			rgb[i + 1] = lerpf(rgb[i + 1], fg, blend)
			rgb[i + 2] = lerpf(rgb[i + 2], fb, blend)
	# Темный плинтус по линии стыка стены и пола.
	for x: int in range(W):
		for y: int in range(r.floor_top - 2, r.floor_top):
			var j: int = (y * W + x) * 3
			rgb[j] *= 0.45
			rgb[j + 1] *= 0.45
			rgb[j + 2] *= 0.45


## Виньетка: края и низ кадра чуть темнее — взгляд сам собирается в центре, где дерутся бойцы.
func _vignette(rgb: PackedFloat32Array, strength: float) -> void:
	for y: int in range(H):
		var ny: float = (float(y) / float(H) - 0.45) * 1.6
		for x: int in range(W):
			var nx: float = (float(x) / float(W) - 0.5) * 2.0
			var k: float = 1.0 - strength * clampf(nx * nx * 0.7 + ny * ny, 0.0, 1.0)
			var i: int = (y * W + x) * 3
			rgb[i] *= k
			rgb[i + 1] *= k
			rgb[i + 2] *= k


## Палитра из k цветов методом k-means: центры кластеров «переезжают» к среднему своих пикселей.
func _kmeans_palette(rgb: PackedFloat32Array, k: int) -> PackedFloat32Array:
	# Берем каждый 5-й пиксель — для палитры этого достаточно, а считается в 5 раз быстрее.
	var samples: PackedFloat32Array = PackedFloat32Array()
	for p: int in range(0, W * H, 5):
		samples.append_array([rgb[p * 3], rgb[p * 3 + 1], rgb[p * 3 + 2]])
	var n: int = samples.size() / 3

	# Детерминированный старт: k образцов, равномерно взятых из отсортированных по яркости.
	var order: Array[int] = []
	for s: int in range(n):
		order.append(s)
	order.sort_custom(func(a: int, b: int) -> bool:
		return _luma(samples, a) < _luma(samples, b)
	)
	var centers: PackedFloat32Array = PackedFloat32Array()
	for c: int in range(k):
		var s: int = order[int((float(c) + 0.5) / float(k) * float(n))]
		centers.append_array([samples[s * 3], samples[s * 3 + 1], samples[s * 3 + 2]])

	for _iter: int in range(8):
		var sums: PackedFloat32Array = PackedFloat32Array()
		sums.resize(k * 3)
		sums.fill(0.0)
		var counts: PackedInt32Array = PackedInt32Array()
		counts.resize(k)
		counts.fill(0)
		for s: int in range(n):
			var best: int = _nearest(centers, samples[s * 3], samples[s * 3 + 1], samples[s * 3 + 2])
			sums[best * 3] += samples[s * 3]
			sums[best * 3 + 1] += samples[s * 3 + 1]
			sums[best * 3 + 2] += samples[s * 3 + 2]
			counts[best] += 1
		for c: int in range(k):
			if counts[c] > 0:
				centers[c * 3] = sums[c * 3] / float(counts[c])
				centers[c * 3 + 1] = sums[c * 3 + 1] / float(counts[c])
				centers[c * 3 + 2] = sums[c * 3 + 2] / float(counts[c])
	return centers


## Каждый пиксель -> ближайший цвет палитры, с порогом Байера (упорядоченный дизеринг).
## Кэш по огрубленному цвету: соседние пиксели фото почти одинаковы, поиск по палитре почти не нужен.
func _quantize(rgb: PackedFloat32Array, palette: PackedFloat32Array, dither: float) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(W * H * 3)
	var cache: Dictionary[int, int] = {}
	for y: int in range(H):
		for x: int in range(W):
			var i: int = (y * W + x) * 3
			var off: float = (float(BAYER_4X4[(y % 4) * 4 + (x % 4)]) / 16.0 - 0.47) * dither
			var cr: float = clampf(rgb[i] + off, 0.0, 1.0)
			var cg: float = clampf(rgb[i + 1] + off, 0.0, 1.0)
			var cb: float = clampf(rgb[i + 2] + off, 0.0, 1.0)
			var key: int = (int(cr * 63.0) << 12) | (int(cg * 63.0) << 6) | int(cb * 63.0)
			var idx: int = cache.get(key, -1)
			if idx < 0:
				idx = _nearest(palette, cr, cg, cb)
				cache[key] = idx
			out[i] = int(round(palette[idx * 3] * 255.0))
			out[i + 1] = int(round(palette[idx * 3 + 1] * 255.0))
			out[i + 2] = int(round(palette[idx * 3 + 2] * 255.0))
	return out


func _nearest(palette: PackedFloat32Array, r: float, g: float, b: float) -> int:
	var best: int = 0
	var best_d: float = INF
	for c: int in range(palette.size() / 3):
		# Взвешенное расстояние: глаз чувствительнее к зеленому, чем к синему.
		var dr: float = r - palette[c * 3]
		var dg: float = g - palette[c * 3 + 1]
		var db: float = b - palette[c * 3 + 2]
		var d: float = dr * dr * 0.3 + dg * dg * 0.59 + db * db * 0.11
		if d < best_d:
			best_d = d
			best = c
	return best


func _luma(samples: PackedFloat32Array, s: int) -> float:
	return 0.299 * samples[s * 3] + 0.587 * samples[s * 3 + 1] + 0.114 * samples[s * 3 + 2]


## Отладка кадра: красная линия ступней и два серых силуэта бойцов на стартовых позициях.
func _save_debug(small: Image, path: String) -> void:
	var dbg: Image = small.duplicate()
	for x: int in range(W):
		dbg.set_pixel(x, FEET_Y, Color.RED)
	for cx: int in [140, 340]:
		dbg.fill_rect(Rect2i(cx - 17, FEET_Y - 88, 34, 88), Color(0.15, 0.15, 0.2, 0.75))
	dbg.resize(W * 2, H * 2, Image.INTERPOLATE_NEAREST)
	dbg.save_png(path)
