class_name AudioBuses
extends RefCounted
## Аудиошины игры — как каналы на микшерном пульте (Шаг 9.3):
##
##   Music ──┐
##           ├──> Master ──> колонки
##   SFX  ───┘
##
## Отдельные шины дают раздельную громкость музыки и эффектов (регуляторы в меню SETTINGS, Шаг 11.1)
## и позволяют вешать эффекты только на музыку (фильтр «приглушения» на паузе).
## Шины создаются из кода при старте, поэтому не нужен вручную собранный default_bus_layout.tres.

const MASTER: StringName = &"Master"
const MUSIC: StringName = &"Music"
const SFX: StringName = &"SFX"

## Музыка тише эффектов: удары и аннонсер должны «прорезать» микс.
const MUSIC_DEFAULT_DB: float = -9.0
const SFX_DEFAULT_DB: float = 0.0
## Громкость «0 %» — практическая тишина (−inf dB AudioServer не принимает).
const SILENCE_DB: float = -80.0


## Громкость шины из регулятора SETTINGS: level 0..1 поверх базового уровня шины (base_db).
## Ухо слышит громкость логарифмически, поэтому регулятор идет по квадрату: 50 % -> -12 dB,
## 10 % -> -40 dB. При линейной шкале (50 % -> -6 dB) почти весь ход регулятора звучал бы «громко».
static func set_level(bus_name: StringName, base_db: float, level: float) -> void:
	var idx: int = ensure_bus(bus_name, base_db)
	var gain: float = clampf(level, 0.0, 1.0)
	if gain <= 0.0:
		AudioServer.set_bus_volume_db(idx, SILENCE_DB)
		return
	AudioServer.set_bus_volume_db(idx, base_db + linear_to_db(gain * gain))


## Возвращает индекс шины, создавая ее (с отправкой в Master), если такой еще нет.
static func ensure_bus(bus_name: StringName, volume_db: float = 0.0) -> int:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		return idx
	AudioServer.add_bus()
	idx = AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, MASTER)
	AudioServer.set_bus_volume_db(idx, volume_db)
	return idx
