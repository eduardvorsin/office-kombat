extends RefCounted
## Мини-синтезатор чиптюна для генерации музыки Office Kombat (Шаг 9.3).
## Инструмент разработчика, а не часть игры: запускается из generate_music.gd и пишет .wav файлы.
##
## Как в приставках 8/16 бит:
##   • PULSE (импульсная волна) с разной скважностью — 12.5 % «тонкий», 25 % «носовой», 50 % «квадрат»;
##   • TRIANGLE — мягкий бас (как канал треугольника в NES);
##   • шумовой генератор — барабаны (бочка, малый, хэты, тарелка).
## Один экземпляр = одна дорожка (моно-буфер float). Дорожки смешиваются в мастер через mix_from().
##
## Время меряется в сэмплах: при SAMPLE_RATE = 32000 одна секунда = 32000 значений в буфере.

const SAMPLE_RATE: int = 32000

enum Wave { PULSE_12, PULSE_25, PULSE_50, TRIANGLE, SAW }

## Буфер дорожки: значения примерно в диапазоне -1..1 (до мастеринга могут выходить за него).
var buffer: PackedFloat32Array = PackedFloat32Array()
## Длина петли в сэмплах (0 — трек не зацикливается). Хвосты нот после конца петли
## «заворачиваются» в ее начало — так стык конца и начала звучит бесшовно.
var loop_length: int = 0

# Детерминированный генератор шума (LCG): файлы получаются одинаковыми при каждом запуске.
var _noise_state: int = 0x2545F491


## Пресет инструмента: форма волны + огибающая ADSR + вибрато.
## Аналогия: «патч» синтезатора. Партитура говорит ЧТО играть, Voice — КАК это звучит.
class Voice:
	var wave: int = 1
	var volume: float = 0.2
	var attack: float = 0.004   ## сек: нарастание от тишины до пика
	var decay: float = 0.1      ## сек: спад от пика до уровня sustain
	var sustain: float = 0.7    ## 0..1: уровень, пока нота зажата
	var release: float = 0.06   ## сек: затухание после отпускания
	var vibrato_depth: float = 0.0  ## доля частоты (0.005 ≈ 1/10 полутона)
	var vibrato_rate: float = 5.5   ## Гц
	var vibrato_delay: float = 0.14 ## сек: вибрато вступает только на длинных нотах

	func _init(p_wave: int, p_volume: float, p_attack: float, p_decay: float, p_sustain: float, p_release: float, p_vibrato: float = 0.0) -> void:
		wave = p_wave
		volume = p_volume
		attack = p_attack
		decay = p_decay
		sustain = p_sustain
		release = p_release
		vibrato_depth = p_vibrato


## Нота из текстового паттерна: начало и длина в шагах (1/16), частота в Гц.
class NoteEvent:
	var step: int = 0
	var length: int = 1
	var freq: float = 440.0

	func _init(p_step: int, p_length: int, p_freq: float) -> void:
		step = p_step
		length = p_length
		freq = p_freq


func _init(length_samples: int, looping: bool) -> void:
	buffer.resize(length_samples)
	buffer.fill(0.0)
	loop_length = length_samples if looping else 0


# =====================================================================
#  ТОНАЛЬНЫЕ ИНСТРУМЕНТЫ
# =====================================================================

## Одна нота. gate — сколько сэмплов нота «зажата»; после него звучит release.
func add_note(start: int, gate: int, freq: float, v: Voice) -> void:
	var sr: float = float(SAMPLE_RATE)
	var a_n: int = maxi(int(v.attack * sr), 1)
	var d_n: int = maxi(int(v.decay * sr), 1)
	var r_n: int = maxi(int(v.release * sr), 1)
	var total: int = gate + r_n
	var duty: float = _duty_for(v.wave)
	var dc: float = 2.0 * duty - 1.0
	var vib_start: int = int(v.vibrato_delay * sr)
	var vib_step: float = TAU * v.vibrato_rate / sr
	var size: int = buffer.size()
	var phase: float = 0.0
	var level: float = 0.0
	var gate_level: float = 0.0

	for i: int in range(total):
		var idx: int = start + i
		if loop_length > 0:
			idx = idx % loop_length
		elif idx >= size:
			return

		# ADSR-огибающая: Attack -> Decay -> Sustain (пока зажата) -> Release.
		if i < gate:
			if i < a_n:
				level = float(i) / float(a_n)
			elif i < a_n + d_n:
				level = 1.0 - (1.0 - v.sustain) * float(i - a_n) / float(d_n)
			else:
				level = v.sustain
			gate_level = level
		else:
			level = gate_level * (1.0 - float(i - gate) / float(r_n))

		var f: float = freq
		if v.vibrato_depth > 0.0 and i > vib_start:
			f *= 1.0 + v.vibrato_depth * sin(vib_step * float(i - vib_start))
		var dt: float = f / sr
		phase += dt
		if phase >= 1.0:
			phase -= 1.0

		buffer[idx] += _oscillator(v.wave, phase, dt, duty, dc) * level * v.volume


## Непрерывный тон на всю длину петли (гул для FINISH HIM). Для бесшовной петли частота должна
## укладываться в петлю целым числом периодов: freq * длина_петли_в_секундах = целое число.
## Тремоло (дрожание громкости) подчиняется тому же правилу.
func add_drone(freq: float, wave: int, volume: float, tremolo_rate: float, tremolo_depth: float) -> void:
	var sr: float = float(SAMPLE_RATE)
	var dt: float = freq / sr
	var duty: float = _duty_for(wave)
	var dc: float = 2.0 * duty - 1.0
	var trem_step: float = TAU * tremolo_rate / sr
	for i: int in range(buffer.size()):
		# Фаза считается от номера сэмпла, а не накапливается: никакого дрейфа за миллион шагов.
		var phase: float = fmod(float(i) * dt, 1.0)
		var trem: float = 1.0 - tremolo_depth * (0.5 + 0.5 * sin(trem_step * float(i)))
		buffer[i] += _oscillator(wave, phase, dt, duty, dc) * volume * trem


# =====================================================================
#  УДАРНЫЕ (шумовой канал + синус)
# =====================================================================

## Бочка: синус с частотой, падающей со 160 до 42 Гц, + короткий «щелчок» шума в атаке.
func add_kick(start: int, volume: float) -> void:
	var sr: float = float(SAMPLE_RATE)
	var phase: float = 0.0
	for i: int in range(int(0.24 * sr)):
		var t: float = float(i) / sr
		phase += (42.0 + 118.0 * exp(-t * 28.0)) / sr
		var s: float = sin(TAU * phase) * exp(-t * 11.0)
		if i < 64:
			s += _noise() * 0.35 * (1.0 - float(i) / 64.0)
		_add(start + i, s * volume)


## Малый барабан: шумовой «хлопок» + короткий тон корпуса ~180 Гц.
func add_snare(start: int, volume: float) -> void:
	var sr: float = float(SAMPLE_RATE)
	var phase: float = 0.0
	var prev: float = 0.0
	for i: int in range(int(0.2 * sr)):
		var t: float = float(i) / sr
		phase += (180.0 - 30.0 * t) / sr
		var n: float = _noise()
		var bright: float = n - prev * 0.6  # простейший фильтр верхних частот: чуть убираем «гул»
		prev = n
		var s: float = bright * exp(-t * 19.0) * 0.75 + sin(TAU * phase) * exp(-t * 32.0) * 0.6
		_add(start + i, s * volume)


## Хэт: шум, пропущенный через фильтр верхних частот (разность соседних сэмплов). open — длинный «тссс».
func add_hat(start: int, volume: float, open: bool) -> void:
	var sr: float = float(SAMPLE_RATE)
	var decay: float = 9.0 if open else 70.0
	var length: int = int((0.28 if open else 0.05) * sr)
	var prev: float = 0.0
	for i: int in range(length):
		var n: float = _noise()
		var s: float = (n - prev) * 0.5 * exp(-float(i) / sr * decay)
		prev = n
		_add(start + i, s * volume)


## Тарелка (crash): длинный яркий шум — отмечает начало новой части трека.
func add_crash(start: int, volume: float) -> void:
	var sr: float = float(SAMPLE_RATE)
	var prev: float = 0.0
	for i: int in range(int(1.4 * sr)):
		var n: float = _noise()
		var s: float = (n - prev) * 0.5 * exp(-float(i) / sr * 2.6)
		prev = n
		_add(start + i, s * volume)


# =====================================================================
#  ЭФФЕКТЫ, СВЕДЕНИЕ И МАСТЕРИНГ
# =====================================================================

## Эхо (задержка с обратной связью) — «зал аркадного автомата».
## Для петли считаем буфер по кругу дважды: эхо из конца трека должно успеть попасть в его начало.
func apply_echo(delay_samples: int, feedback: float, wet: float) -> void:
	var n: int = buffer.size()
	var dry: PackedFloat32Array = buffer.duplicate()
	var echo: PackedFloat32Array = PackedFloat32Array()
	echo.resize(n)
	echo.fill(0.0)
	var laps: int = 2 if loop_length > 0 else 1
	for lap: int in range(laps):
		for i: int in range(n):
			var src: int = i - delay_samples
			if src < 0:
				if loop_length == 0:
					continue
				src += n
			echo[i] = feedback * (dry[src] + echo[src])
	for i: int in range(n):
		buffer[i] = dry[i] + wet * echo[i]


## Подмешивает другую дорожку той же длины (сведение).
func mix_from(other: Object, gain: float) -> void:
	var src: PackedFloat32Array = other.get("buffer")
	for i: int in range(mini(buffer.size(), src.size())):
		buffer[i] += src[i] * gain


## Мастеринг: мягкое ограничение пиков (tanh), нормализация до peak и упаковка в 16-бит PCM.
func to_pcm16(peak: float) -> PackedByteArray:
	var n: int = buffer.size()
	var max_abs: float = 0.0001
	for i: int in range(n):
		var s: float = tanh(buffer[i] * 1.15)
		buffer[i] = s
		max_abs = maxf(max_abs, absf(s))
	var gain: float = peak / max_abs
	# Последние 5 мс незацикленного трека плавно гасим, чтобы не было щелчка в конце.
	var fade_len: int = 0 if loop_length > 0 else mini(160, n)
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(n * 2)
	for i: int in range(n):
		var s: float = buffer[i] * gain
		if i >= n - fade_len:
			s *= float(n - i) / float(fade_len)
		bytes.encode_s16(i * 2, int(round(clampf(s, -1.0, 1.0) * 32767.0)))
	return bytes


## Сохраняет 16-бит моно PCM в .wav через встроенный AudioStreamWAV.save_to_wav().
static func save_wav(bytes: PackedByteArray, path: String) -> Error:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav.save_to_wav(path)


# =====================================================================
#  НОТЫ, АККОРДЫ, ПАТТЕРНЫ
# =====================================================================

## Длина шага 1/16 в сэмплах для темпа bpm (округляем до целого, чтобы петля была точной).
static func step_samples(bpm: float) -> int:
	return int(round(float(SAMPLE_RATE) * 60.0 / bpm / 4.0))


## «A4» -> 440 Гц. Поддерживает диезы и бемоли: «C#5», «Bb4», «G#4».
static func note_freq(note_name: String) -> float:
	return midi_freq(note_midi(note_name))


static func note_midi(note_name: String) -> int:
	var semis: int = _letter_semitones(note_name.left(1))
	var rest: String = note_name.substr(1)
	if rest.begins_with("#"):
		semis += 1
		rest = rest.substr(1)
	elif rest.begins_with("b"):
		semis -= 1
		rest = rest.substr(1)
	return (rest.to_int() + 1) * 12 + semis


static func midi_freq(midi: int) -> float:
	return 440.0 * pow(2.0, float(midi - 69) / 12.0)


## Аккорд «Am», «F», «E», «Bb», «C#m» -> MIDI-номера [тоника, терция, квинта] в октаве octave.
static func chord_midis(symbol: String, octave: int) -> PackedInt32Array:
	var root_name: String = symbol.left(1)
	var rest: String = symbol.substr(1)
	if rest.begins_with("#") or rest.begins_with("b"):
		root_name += rest.left(1)
		rest = rest.substr(1)
	var root: int = note_midi(root_name + str(octave))
	var third: int = 3 if rest.begins_with("m") else 4
	return PackedInt32Array([root, root + third, root + 7])


## Текстовый паттерн: каждый токен — одна 1/16.
##   «E5»  — начать ноту,  «-» — тянуть предыдущую,  «.» — пауза.
## Пример такта: "E5 - - . E5 - D5 - C5 - - . A4 - B4 -"
static func parse_pattern(pattern: String) -> Array[NoteEvent]:
	var events: Array[NoteEvent] = []
	var tokens: PackedStringArray = pattern.split(" ", false)
	var current: NoteEvent = null
	for step: int in range(tokens.size()):
		var tok: String = tokens[step]
		if tok == "-":
			if current != null:
				current.length += 1
		elif tok == ".":
			current = null
		else:
			current = NoteEvent.new(step, 1, note_freq(tok))
			events.append(current)
	return events


# =====================================================================
#  ВНУТРЕННЕЕ
# =====================================================================

func _oscillator(wave: int, phase: float, dt: float, duty: float, dc: float) -> float:
	if wave == Wave.TRIANGLE:
		return 4.0 * absf(phase - 0.5) - 1.0
	if wave == Wave.SAW:
		return 2.0 * phase - 1.0 - _blep(phase, dt)
	# Импульс с PolyBLEP: сглаживаем вертикальные фронты, чтобы высокие ноты не «звенели» алиасингом.
	var s: float = 1.0 if phase < duty else -1.0
	s += _blep(phase, dt)
	s -= _blep(fmod(phase + 1.0 - duty, 1.0), dt)
	return s - dc


## PolyBLEP: маленькая поправка возле скачка волны (band-limited step) — дешевый антиалиасинг.
static func _blep(t: float, dt: float) -> float:
	if t < dt:
		var x: float = t / dt
		return x + x - x * x - 1.0
	if t > 1.0 - dt:
		var y: float = (t - 1.0) / dt
		return y * y + y + y + 1.0
	return 0.0


static func _duty_for(wave: int) -> float:
	match wave:
		Wave.PULSE_12:
			return 0.125
		Wave.PULSE_25:
			return 0.25
		_:
			return 0.5


static func _letter_semitones(letter: String) -> int:
	match letter.to_upper():
		"C":
			return 0
		"D":
			return 2
		"E":
			return 4
		"F":
			return 5
		"G":
			return 7
		"A":
			return 9
		_:
			return 11


func _noise() -> float:
	_noise_state = (_noise_state * 1103515245 + 12345) & 0x7FFFFFFF
	return float(_noise_state) / 1073741823.5 - 1.0


func _add(idx: int, value: float) -> void:
	if loop_length > 0:
		idx = idx % loop_length
	elif idx >= buffer.size():
		return
	buffer[idx] += value
