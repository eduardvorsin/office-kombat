class_name GameSettings
extends RefCounted
## Пользовательские настройки игры (Шаг 11.1): громкость музыки и SFX, режим окна, назначение геймпадов.
##
## Хранятся в том же user://settings.cfg, что и язык (Loc), но в своих секциях [audio], [video], [input]:
##   [ui]     language = "ru"        <- пишет Loc
##   [audio]  music = 10, sfx = 10   <- пишет GameSettings
##   [video]  window = 0, last_windowed = 0
##   [input]  p1_pad = 0, p2_pad = 1
##
## Аналогия с фронтендом: это store с persist-плагином (Pinia + localStorage). Каждый сеттер сразу
## применяет значение (громкость шины, размер окна, привязки геймпада) и сохраняет файл — кнопки «Применить» нет.
##
## Правило детерминизма соблюдено: настройки трогают только звук, окно и Input Map. Боевое ядро
## получает тот же InputFrame, откуда бы ни пришло нажатие — с клавиатуры или геймпада.

enum WindowPreset { HD_720, HD_900, FHD_1080, FULLSCREEN }

const SETTINGS_PATH: String = Loc.SETTINGS_PATH
const VOLUME_STEPS: int = 10
const PAD_OFF: int = -1
## Сколько «слотов» геймпадов можно выбрать в настройках: PAD 1 и PAD 2.
const PAD_SLOT_COUNT: int = 2

const WINDOW_SIZES: Dictionary[WindowPreset, Vector2i] = {
	WindowPreset.HD_720: Vector2i(1280, 720),
	WindowPreset.HD_900: Vector2i(1600, 900),
	WindowPreset.FHD_1080: Vector2i(1920, 1080),
}

## Запас по высоте экрана под заголовок окна и панель задач, чтобы окно 1080p не вылезало за монитор 1080p.
const WINDOW_TITLE_MARGIN: int = 64

static var _loaded: bool = false
static var _music_level: int = VOLUME_STEPS
static var _sfx_level: int = VOLUME_STEPS
static var _window_preset: WindowPreset = WindowPreset.HD_720
## Каким было окно до F11 / FULLSCREEN — в него и вернемся из полного экрана.
static var _last_windowed: WindowPreset = WindowPreset.HD_720
## Индекс 0 — игрок P1, индекс 1 — игрок P2. Значение: номер слота геймпада (0 = PAD 1) или PAD_OFF.
static var _pad_slots: PackedInt32Array = PackedInt32Array([0, 1])
## Адрес WebSocket-ретранслятора ([network] relay_url) для кроссплея.
static var _relay_url: String = ""


## Вызывается один раз при старте игры (GameFlowOverlay._ready): звук, окно и геймпады из файла.
static func apply_all(window: Window) -> void:
	_ensure_loaded()
	apply_audio()
	apply_window(window)
	GamepadBindings.rebind()


# =====================================================================
#  ЗВУК
# =====================================================================

static func get_music_level() -> int:
	_ensure_loaded()
	return _music_level


static func get_sfx_level() -> int:
	_ensure_loaded()
	return _sfx_level


static func set_music_level(level: int) -> void:
	_ensure_loaded()
	_music_level = clampi(level, 0, VOLUME_STEPS)
	apply_audio()
	_save()


static func set_sfx_level(level: int) -> void:
	_ensure_loaded()
	_sfx_level = clampi(level, 0, VOLUME_STEPS)
	apply_audio()
	_save()


static func apply_audio() -> void:
	_ensure_loaded()
	AudioBuses.set_level(AudioBuses.MUSIC, AudioBuses.MUSIC_DEFAULT_DB, float(_music_level) / float(VOLUME_STEPS))
	AudioBuses.set_level(AudioBuses.SFX, AudioBuses.SFX_DEFAULT_DB, float(_sfx_level) / float(VOLUME_STEPS))


# =====================================================================
#  ОКНО
# =====================================================================

static func get_window_preset() -> WindowPreset:
	_ensure_loaded()
	return _window_preset


static func set_window_preset(preset: WindowPreset, window: Window) -> void:
	_ensure_loaded()
	_window_preset = preset
	if preset != WindowPreset.FULLSCREEN:
		_last_windowed = preset
	apply_window(window)
	_save()


## F11 / Alt+Enter: полный экран <-> последнее оконное разрешение.
static func toggle_fullscreen(window: Window) -> void:
	_ensure_loaded()
	if _window_preset == WindowPreset.FULLSCREEN:
		set_window_preset(_last_windowed, window)
	else:
		set_window_preset(WindowPreset.FULLSCREEN, window)


static func apply_window(window: Window) -> void:
	_ensure_loaded()
	# В --headless окна нет (автотесты, генераторы) — менять нечего.
	if window == null or DisplayServer.get_name() == "headless":
		return
	if OS.has_feature("web"):
		var web_mode: Window.Mode = (
			Window.MODE_FULLSCREEN if _window_preset == WindowPreset.FULLSCREEN else Window.MODE_WINDOWED
		)
		if window.mode != web_mode:
			window.mode = web_mode
		return
	if _window_preset == WindowPreset.FULLSCREEN:
		window.mode = Window.MODE_FULLSCREEN
		return
	if window.mode != Window.MODE_WINDOWED:
		window.mode = Window.MODE_WINDOWED
	window.size = _fit_to_screen(WINDOW_SIZES[_window_preset], window)
	window.move_to_center()


## Окно не должно быть больше монитора: на ноутбуке 1366×768 пресет 1080p уменьшится с сохранением 16:9.
static func _fit_to_screen(wanted: Vector2i, window: Window) -> Vector2i:
	var usable: Vector2i = DisplayServer.screen_get_usable_rect(window.current_screen).size
	var room: Vector2i = Vector2i(usable.x, usable.y - WINDOW_TITLE_MARGIN)
	if room.x <= 0 or room.y <= 0 or (wanted.x <= room.x and wanted.y <= room.y):
		return wanted
	var k: float = minf(float(room.x) / float(wanted.x), float(room.y) / float(wanted.y))
	return Vector2i(int(float(wanted.x) * k), int(float(wanted.y) * k))


# =====================================================================
#  ГЕЙМПАДЫ
# =====================================================================

## Слот геймпада игрока: 0 = PAD 1, 1 = PAD 2, PAD_OFF = только клавиатура.
static func get_pad_slot(player_id: int) -> int:
	_ensure_loaded()
	return _pad_slots[clampi(player_id - 1, 0, 1)]


## Назначает игроку геймпад. Если этот геймпад был у второго игрока — игроки меняются геймпадами
## (один контроллер не может управлять обоими бойцами сразу).
static func set_pad_slot(player_id: int, slot: int) -> void:
	_ensure_loaded()
	var me: int = clampi(player_id - 1, 0, 1)
	var other: int = 1 - me
	var old_slot: int = _pad_slots[me]
	if slot != PAD_OFF and _pad_slots[other] == slot:
		_pad_slots[other] = old_slot
	_pad_slots[me] = slot
	GamepadBindings.rebind()
	_save()


## Следующее значение по кругу: OFF -> PAD 1 -> PAD 2 -> OFF (step = -1 — в обратную сторону).
static func cycle_pad_slot(player_id: int, step: int) -> void:
	var count: int = PAD_SLOT_COUNT + 1
	var as_index: int = get_pad_slot(player_id) + 1  # OFF -> 0, PAD 1 -> 1, PAD 2 -> 2
	set_pad_slot(player_id, wrapi(as_index + step, 0, count) - 1)


## =====================================================================
#  СЕТЬ (WebSocket Relay)
# =====================================================================

static func get_relay_url(fallback_url: String) -> String:
	_ensure_loaded()
	return _relay_url if _relay_url != "" else fallback_url


static func set_relay_url(url: String) -> void:
	_ensure_loaded()
	var trimmed: String = url.strip_edges()
	if _relay_url == trimmed:
		return
	_relay_url = trimmed
	_save()


# =====================================================================
#  СБРОС И ФАЙЛ
# =====================================================================

static func reset_to_defaults(window: Window) -> void:
	_ensure_loaded()
	_music_level = VOLUME_STEPS
	_sfx_level = VOLUME_STEPS
	_window_preset = WindowPreset.HD_720
	_last_windowed = WindowPreset.HD_720
	_pad_slots = PackedInt32Array([0, 1])
	apply_audio()
	apply_window(window)
	GamepadBindings.rebind()
	_save()


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	_music_level = clampi(int(cfg.get_value("audio", "music", VOLUME_STEPS)), 0, VOLUME_STEPS)
	_sfx_level = clampi(int(cfg.get_value("audio", "sfx", VOLUME_STEPS)), 0, VOLUME_STEPS)
	_window_preset = _to_preset(int(cfg.get_value("video", "window", WindowPreset.HD_720)))
	_last_windowed = _to_preset(int(cfg.get_value("video", "last_windowed", WindowPreset.HD_720)))
	if _last_windowed == WindowPreset.FULLSCREEN:
		_last_windowed = WindowPreset.HD_720
	_pad_slots[0] = clampi(int(cfg.get_value("input", "p1_pad", 0)), PAD_OFF, PAD_SLOT_COUNT - 1)
	_pad_slots[1] = clampi(int(cfg.get_value("input", "p2_pad", 1)), PAD_OFF, PAD_SLOT_COUNT - 1)
	_relay_url = String(cfg.get_value("network", "relay_url", "")).strip_edges()


## Загружаем файл целиком и переписываем только свои секции — язык, который хранит Loc, не теряется.
static func _save() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("audio", "music", _music_level)
	cfg.set_value("audio", "sfx", _sfx_level)
	cfg.set_value("video", "window", int(_window_preset))
	cfg.set_value("video", "last_windowed", int(_last_windowed))
	cfg.set_value("input", "p1_pad", _pad_slots[0])
	cfg.set_value("input", "p2_pad", _pad_slots[1])
	cfg.set_value("network", "relay_url", _relay_url)
	cfg.save(SETTINGS_PATH)


static func _to_preset(value: int) -> WindowPreset:
	return clampi(value, 0, WindowPreset.size() - 1) as WindowPreset
