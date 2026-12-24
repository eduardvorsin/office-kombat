extends SceneTree
## Генератор фоновой музыки Office Kombat (Шаг 9.3) — «партитуры» четырех стартовых треков.
##
## Запуск из папки проекта (окно игры не открывается):
##   Godot_v4.8-stable_win64_console.exe --headless --path . -s res://tools/chiptune/generate_music.gd
## Затем открой редактор Godot — он импортирует новые .wav.
##
## Файлы пишутся в assets/audio/music/. Хочешь свой трек? Положи рядом battle_theme.ogg (или .mp3) —
## MusicManager выберет его вместо сгенерированного battle_theme.wav. Этот скрипт его не тронет.

const Synth = preload("res://tools/chiptune/chiptune_synth.gd")
const OUT_DIR: String = "res://assets/audio/music/"
const MASTER_PEAK: float = 0.89  # ≈ -1 dBFS: запас, чтобы не было цифрового клиппинга

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var started: int = Time.get_ticks_msec()
	_save("battle_theme", _battle_theme())
	_save("menu_theme", _menu_theme())
	_save("victory_fanfare", _victory_fanfare())
	_save("finish_him_drone", _finish_him_drone())
	print("MUSIC: done in %.1f s" % (float(Time.get_ticks_msec() - started) / 1000.0))
	quit()


# =====================================================================
#  BATTLE THEME — ля минор, 150 BPM, 16 тактов (25.6 сек, петля)
#  Форма: A (8 тактов, тема) -> B (8 тактов, выше и напряженнее) -> снова A.
# =====================================================================

func _battle_theme() -> Synth:
	var step: int = Synth.step_samples(150.0)
	var chords: PackedStringArray = PackedStringArray([
		"Am", "F", "G", "Em", "Am", "F", "G", "E",
		"F", "G", "Am", "Am", "F", "G", "E", "E",
	])
	var lead_bars: PackedStringArray = PackedStringArray([
		"E5 - - . E5 - D5 - C5 - - . A4 - B4 -",
		"C5 - - . C5 - B4 - A4 - - . F4 - G4 -",
		"B4 - - . B4 - C5 - D5 - - . G5 - - -",
		"E5 - - - B4 - - - G4 - - - B4 - D5 -",
		"E5 - - . E5 - D5 - C5 - - . A4 - C5 -",
		"F5 - - . E5 - D5 - C5 - - . A4 - C5 -",
		"D5 - - . D5 - E5 - G5 - - . F5 - E5 -",
		"E5 - - - - - . . G#4 - - - B4 - D5 -",
		"A5 - - . A5 - G5 - F5 - E5 - F5 - - .",
		"G5 - - . G5 - F5 - E5 - D5 - E5 - - .",
		"E5 - - . A5 - - . C6 - - . B5 - A5 -",
		"A5 - - - - - - - . . E5 - G5 - A5 -",
		"A5 - - . A5 - G5 - F5 - E5 - F5 - A5 -",
		"B5 - - . B5 - A5 - G5 - F5 - G5 - B5 -",
		"G#5 - - - - - E5 - - - B4 - - - E5 -",
		"D5 - - - C5 - - - B4 - - - G#4 - - -",
	])
	var length: int = chords.size() * 16 * step

	var lead_voice: Synth.Voice = Synth.Voice.new(Synth.Wave.PULSE_25, 0.2, 0.003, 0.12, 0.65, 0.05, 0.005)
	var lead: Synth = Synth.new(length, true)
	_render_bars(lead, lead_bars, step, lead_voice, 0.9)
	lead.apply_echo(step * 3, 0.3, 0.4)

	var arp: Synth = Synth.new(length, true)
	_render_arp(arp, chords, step, 4, Synth.Voice.new(Synth.Wave.PULSE_12, 0.055, 0.002, 0.06, 0.3, 0.03), 0.55)

	# Бас «восьмушками» с прыжком на октаву — классический драйв аркадных файтингов.
	var bass: Synth = Synth.new(length, true)
	var tri: Synth.Voice = Synth.Voice.new(Synth.Wave.TRIANGLE, 0.34, 0.002, 0.08, 0.8, 0.03)
	var bite: Synth.Voice = Synth.Voice.new(Synth.Wave.PULSE_50, 0.05, 0.002, 0.05, 0.5, 0.03)
	for bar: int in range(chords.size()):
		var root: int = Synth.chord_midis(chords[bar], 2)[0]
		for eighth: int in range(8):
			var midi: int = root + (12 if eighth % 2 == 1 else 0)
			var start: int = (bar * 16 + eighth * 2) * step
			bass.add_note(start, int(step * 1.5), Synth.midi_freq(midi), tri)
			bass.add_note(start, int(step * 1.2), Synth.midi_freq(midi), bite)

	var drums: Synth = Synth.new(length, true)
	for bar: int in range(chords.size()):
		var is_fill: bool = (bar % 4 == 3)
		_render_drums(drums, "K . H . S . H . K . S S S . S S" if is_fill else "K . H . S . H . K K H . S . H H", bar * 16, step, 0.6, 0.38, 0.12)
		if bar == 0 or bar == 8:
			drums.add_crash(bar * 16 * step, 0.22)

	return _mix(length, true, [lead, arp, bass, drums])


# =====================================================================
#  MENU THEME — ре минор, 108 BPM, 16 тактов (~35.5 сек, петля)
#  Такты 1–4: только арпеджио и бас; 5–8: + барабаны; 9–16: + мелодия.
# =====================================================================

func _menu_theme() -> Synth:
	var step: int = Synth.step_samples(108.0)
	var progression: PackedStringArray = PackedStringArray(["Dm", "Bb", "F", "C", "Dm", "Bb", "Gm", "A"])
	var chords: PackedStringArray = PackedStringArray()
	chords.append_array(progression)
	chords.append_array(progression)
	var melody: PackedStringArray = PackedStringArray([
		"A4 - - - - - D5 - - - F5 - E5 - D5 -",
		"D5 - - - - - - - . . F5 - D5 - Bb4 -",
		"C5 - - - - - A4 - - - C5 - F5 - - -",
		"E5 - - - - - - - G5 - - - E5 - C5 -",
		"A4 - - - - - D5 - - - F5 - A5 - - -",
		"Bb5 - - - A5 - - - F5 - - - D5 - - -",
		"G5 - - - F5 - - - D5 - - - Bb4 - - -",
		"A4 - - - C#5 - - - E5 - - - G5 - - -",
	])
	var length: int = chords.size() * 16 * step

	var lead: Synth = Synth.new(length, true)
	var lead_bars: PackedStringArray = PackedStringArray()
	for i: int in range(8):
		lead_bars.append(". . . . . . . . . . . . . . . .")
	lead_bars.append_array(melody)
	_render_bars(lead, lead_bars, step, Synth.Voice.new(Synth.Wave.PULSE_25, 0.17, 0.02, 0.2, 0.6, 0.12, 0.006), 0.95)
	lead.apply_echo(step * 3, 0.42, 0.5)

	var arp: Synth = Synth.new(length, true)
	_render_arp(arp, chords, step, 4, Synth.Voice.new(Synth.Wave.PULSE_12, 0.05, 0.003, 0.08, 0.25, 0.05), 0.5)
	arp.apply_echo(step * 3, 0.4, 0.45)

	# Синкопированный бас: тоника, тоника, октава, тоника, тоника, квинта.
	var bass: Synth = Synth.new(length, true)
	var tri: Synth.Voice = Synth.Voice.new(Synth.Wave.TRIANGLE, 0.32, 0.004, 0.1, 0.75, 0.05)
	var groove: Array[Vector3i] = [
		Vector3i(0, 3, 0), Vector3i(3, 3, 0), Vector3i(6, 2, 12),
		Vector3i(8, 3, 0), Vector3i(11, 3, 0), Vector3i(14, 2, 7),
	]
	for bar: int in range(chords.size()):
		var root: int = Synth.chord_midis(chords[bar], 2)[0]
		for hit: Vector3i in groove:
			bass.add_note((bar * 16 + hit.x) * step, int(step * hit.y * 0.85), Synth.midi_freq(root + hit.z), tri)

	var drums: Synth = Synth.new(length, true)
	for bar: int in range(4, chords.size()):
		_render_drums(drums, "K . . H S . . H K . K H S . . H", bar * 16, step, 0.45, 0.22, 0.07)
	drums.add_crash(8 * 16 * step, 0.18)

	return _mix(length, true, [lead, arp, bass, drums])


# =====================================================================
#  VICTORY FANFARE — до мажор, 140 BPM, 3 такта + хвост (~6.3 сек, без петли)
# =====================================================================

func _victory_fanfare() -> Synth:
	var step: int = Synth.step_samples(140.0)
	var tail: int = int(1.2 * Synth.SAMPLE_RATE)
	var length: int = 3 * 16 * step + tail

	var lead: Synth = Synth.new(length, false)
	_render_bars(lead, PackedStringArray([
		"G4 . G4 . G4 . C5 - - - - - E5 - - -",
		"F5 - - . F5 . A5 - G5 - - . G5 . B5 -",
		"C6 - - - - - - - - - - - - - - -",
	]), step, Synth.Voice.new(Synth.Wave.PULSE_25, 0.22, 0.003, 0.1, 0.75, 0.25, 0.007), 0.92)
	lead.apply_echo(step * 2, 0.3, 0.35)

	var harmony: Synth = Synth.new(length, false)
	_render_bars(harmony, PackedStringArray([
		"E4 . E4 . E4 . G4 - - - - - C5 - - -",
		"C5 - - . C5 . F5 - D5 - - . D5 . G5 -",
		"G5 - - - - - - - - - - - - - - -",
	]), step, Synth.Voice.new(Synth.Wave.PULSE_12, 0.1, 0.003, 0.1, 0.7, 0.25), 0.92)

	var bass: Synth = Synth.new(length, false)
	_render_bars(bass, PackedStringArray([
		"C3 . C3 . C3 . E3 - - - - - G3 - - -",
		"F2 - - - - - - - G2 - - - - - - -",
		"C2 - - - - - - - - - - - - - - -",
	]), step, Synth.Voice.new(Synth.Wave.TRIANGLE, 0.36, 0.003, 0.1, 0.8, 0.3), 0.95)

	var drums: Synth = Synth.new(length, false)
	_render_drums(drums, "S . S . S . K . . . S . K . S .", 0, step, 0.55, 0.32, 0.1)
	_render_drums(drums, "K . S . K . S . K . S . S S S S", 16, step, 0.55, 0.32, 0.1)
	drums.add_kick(32 * step, 0.6)
	drums.add_crash(32 * step, 0.3)

	return _mix(length, false, [lead, harmony, bass, drums])


# =====================================================================
#  FINISH HIM DRONE — тревожный гул + сердцебиение (6.4 сек, петля)
#  Все частоты подобраны так, чтобы за 6.4 сек укладывалось целое число периодов (бесшовная петля).
# =====================================================================

func _finish_him_drone() -> Synth:
	var loop_sec: float = 6.4
	var length: int = int(loop_sec * Synth.SAMPLE_RATE)

	var drone: Synth = Synth.new(length, true)
	drone.add_drone(55.0, Synth.Wave.PULSE_50, 0.16, 0.3125, 0.35)     # A1: 352 периода
	drone.add_drone(55.3125, Synth.Wave.SAW, 0.1, 0.3125, 0.2)         # чуть расстроенный: «биения»
	drone.add_drone(82.5, Synth.Wave.TRIANGLE, 0.12, 0.625, 0.3)       # E2 (квинта): 528 периодов
	drone.add_drone(932.5, Synth.Wave.PULSE_12, 0.018, 1.875, 0.9)     # Bb5 ┐ тритон — «звук опасности»
	drone.add_drone(1318.75, Synth.Wave.PULSE_12, 0.016, 2.5, 0.9)     # E6  ┘
	drone.apply_echo(int(0.3 * Synth.SAMPLE_RATE), 0.35, 0.4)

	# Сердцебиение «тук-тук» каждые 0.8 сек и тиканье часов каждые 0.4 сек: время на добивание идет!
	var beat: Synth = Synth.new(length, true)
	var beat_period: int = int(0.8 * Synth.SAMPLE_RATE)
	for i: int in range(8):
		var t: int = i * beat_period
		beat.add_kick(t, 0.7)
		beat.add_kick(t + int(0.17 * Synth.SAMPLE_RATE), 0.45)
	for i: int in range(16):
		beat.add_hat(i * beat_period / 2 + beat_period / 4, 0.08, false)

	return _mix(length, true, [drone, beat])


# =====================================================================
#  ОБЩИЕ ХЕЛПЕРЫ ПАРТИТУРЫ
# =====================================================================

## Играет такты из текстовых паттернов. gate_ratio < 1 — ноты чуть короче шага (четкая артикуляция).
func _render_bars(track: Synth, bars: PackedStringArray, step: int, voice: Synth.Voice, gate_ratio: float) -> void:
	for bar: int in range(bars.size()):
		for ev: Synth.NoteEvent in Synth.parse_pattern(bars[bar]):
			var start: int = (bar * 16 + ev.step) * step
			track.add_note(start, int(float(ev.length * step) * gate_ratio), ev.freq, voice)


## Арпеджио 1/16: тоника -> терция -> квинта -> октава по кругу для каждого аккорда.
func _render_arp(track: Synth, chords: PackedStringArray, step: int, octave: int, voice: Synth.Voice, gate_ratio: float) -> void:
	for bar: int in range(chords.size()):
		var tones: PackedInt32Array = Synth.chord_midis(chords[bar], octave)
		tones.append(tones[0] + 12)
		for s: int in range(16):
			track.add_note((bar * 16 + s) * step, int(float(step) * gate_ratio), Synth.midi_freq(tones[s % 4]), voice)


## Барабанный паттерн: K — бочка, S — малый, H — закрытый хэт, O — открытый хэт, «.» — пауза.
func _render_drums(track: Synth, pattern: String, first_step: int, step: int, kick_vol: float, snare_vol: float, hat_vol: float) -> void:
	var tokens: PackedStringArray = pattern.split(" ", false)
	for i: int in range(tokens.size()):
		var start: int = (first_step + i) * step
		for ch: String in tokens[i]:
			match ch:
				"K":
					track.add_kick(start, kick_vol)
				"S":
					track.add_snare(start, snare_vol)
				"H":
					track.add_hat(start, hat_vol, false)
				"O":
					track.add_hat(start, hat_vol, true)


func _mix(length: int, looping: bool, tracks: Array) -> Synth:
	var master: Synth = Synth.new(length, looping)
	for t: Synth in tracks:
		master.mix_from(t, 1.0)
	return master


func _save(track_name: String, master: Synth) -> void:
	var buf: PackedFloat32Array = master.get("buffer")
	var seam: float = absf(buf[buf.size() - 1] - buf[0])
	var pcm: PackedByteArray = master.to_pcm16(MASTER_PEAK)
	var path: String = OUT_DIR + track_name + ".wav"
	var err: Error = Synth.save_wav(pcm, path)
	var seconds: float = float(buf.size()) / float(Synth.SAMPLE_RATE)
	print("MUSIC: %s  %.2f s  %d KB  seam_jump=%.4f  err=%d" % [path, seconds, pcm.size() / 1024, seam, err])
