class_name MusicManager
extends Node
## Фоновая музыка Office Kombat (Шаг 9.3).
##
## • Два AudioStreamPlayer по очереди (A/B): новый трек плавно нарастает, старый затихает — кроссфейд.
## • Своя шина «Music»: громкость отдельно от звуков боя + фильтр низких частот, «приглушающий» музыку на паузе.
## • Треки ищутся по имени в assets/audio/music/: свой .ogg или .mp3 перекрывает сгенерированный .wav.
## • Боевые музыкальные реплики (FINISH HIM, фаталити, победа) слушает сам через CombatEvents,
##   а экранные (меню, VS, пауза) ему сообщает роутер GameFlowOverlay.
##
## Чистая косметика: на бой и Rollback не влияет, во время пересчета (is_resimulating) молчит.
## Создается кодом в GameFlowOverlay — поэтому наследует его PROCESS_MODE_ALWAYS и играет даже на паузе.

const MUSIC_DIR: String = "res://assets/audio/music/"
## Порядок поиска: свой трек в .ogg или .mp3 главнее сгенерированного .wav с тем же именем.
const EXTENSIONS: PackedStringArray = ["ogg", "mp3", "wav"]

const MENU_THEME: StringName = &"menu_theme"
const BATTLE_THEME: StringName = &"battle_theme"
const VICTORY_FANFARE: StringName = &"victory_fanfare"
const FINISH_HIM_DRONE: StringName = &"finish_him_drone"
## Эти треки зацикливаются; фанфара играет один раз, а потом включается то, что стоит в очереди.
const LOOPING_TRACKS: Array[StringName] = [MENU_THEME, BATTLE_THEME, FINISH_HIM_DRONE]

const OPEN_CUTOFF_HZ: float = 20000.0
const MUFFLED_CUTOFF_HZ: float = 800.0
const SILENT_GAIN: float = 0.0001

var _players: Array[AudioStreamPlayer] = []
var _gains: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
var _fade_tweens: Array[Tween] = [null, null]
var _active: int = 0
var _current: StringName = &""
var _queued: StringName = &""
var _cache: Dictionary[StringName, AudioStream] = {}
var _missing: Dictionary[StringName, bool] = {}
var _bus_idx: int = -1
var _lowpass: AudioEffectLowPassFilter = null
var _muffle_tween: Tween = null
var _muffled: bool = false
## Боевая тема текущей арены (Шаг 10.2): своя, если файл есть, иначе общая battle_theme.
var _battle_track: StringName = BATTLE_THEME


func _ready() -> void:
	_bus_idx = AudioBuses.ensure_bus(AudioBuses.MUSIC, AudioBuses.MUSIC_DEFAULT_DB)
	_lowpass = _ensure_lowpass(_bus_idx)
	for i: int in range(2):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "MusicPlayer%s" % ["A", "B"][i]
		player.bus = AudioBuses.MUSIC
		player.volume_db = linear_to_db(SILENT_GAIN)
		player.finished.connect(_on_player_finished.bind(i))
		add_child(player)
		_players.append(player)

	CombatEvents.match_started.connect(_on_match_started)
	CombatEvents.round_intro_started.connect(_on_round_intro_started)
	CombatEvents.finish_him_triggered.connect(_on_finish_him_triggered)
	CombatEvents.fatality_triggered.connect(_on_fatality_triggered)
	CombatEvents.round_ended.connect(_on_round_ended)
	CombatEvents.match_ended.connect(_on_match_ended)


## Выход из игры посреди трека: останавливаем плееры и отпускаем потоки, иначе AudioServer
## не успевает освободить воспроизведение и Godot пишет в консоль «resources still in use at exit».
## (В --headless с «пустым» аудиодрайвером это предупреждение остается — там нет потока микшера.)
func _exit_tree() -> void:
	for player: AudioStreamPlayer in _players:
		player.stop()
		player.stream = null


## Включает трек с кроссфейдом. Если он уже играет — ничего не делает (музыка не «перезапускается»
## на каждом раунде). then_track — что включить, когда незацикленный трек (фанфара) доиграет.
func play(track_id: StringName, fade_sec: float = 1.0, then_track: StringName = &"") -> void:
	_queued = then_track
	if track_id == _current and _players[_active].playing:
		return
	_current = track_id
	_fade(_active, 0.0, fade_sec, true)

	var stream: AudioStream = _get_stream(track_id)
	if stream == null:
		return
	_active = 1 - _active
	var incoming: AudioStreamPlayer = _players[_active]
	incoming.stream = stream
	_apply_gain(SILENT_GAIN if fade_sec > 0.0 else 1.0, _active)
	incoming.play()
	_fade(_active, 1.0, fade_sec, false)


## Арена сообщает свою музыку. Нет такого файла — тихо остаемся на общей battle_theme
## (поэтому достаточно положить stage_supermarket.ogg, и у супермаркета появится своя тема).
func set_battle_track(track_id: StringName) -> void:
	_battle_track = track_id if (track_id != &"" and has_track(track_id)) else BATTLE_THEME


func get_battle_track() -> StringName:
	return _battle_track


## Есть ли трек в assets/audio/music/ (без предупреждений в консоль).
func has_track(track_id: StringName) -> bool:
	if _cache.has(track_id):
		return true
	for ext: String in EXTENSIONS:
		if ResourceLoader.exists("%s%s.%s" % [MUSIC_DIR, track_id, ext]):
			return true
	return false


func stop(fade_sec: float = 1.0) -> void:
	_current = &""
	_queued = &""
	_fade(_active, 0.0, fade_sec, true)


func get_current_track() -> StringName:
	return _current


## «Приглушение» на паузе: фильтр низких частот на шине Music плавно срезает верха —
## музыка звучит как из-за стены, но не обрывается.
func set_muffled(muffled: bool) -> void:
	if muffled == _muffled or _lowpass == null:
		return
	_muffled = muffled
	if _muffle_tween != null:
		_muffle_tween.kill()
	_muffle_tween = create_tween()
	_muffle_tween.tween_property(_lowpass, "cutoff_hz", MUFFLED_CUTOFF_HZ if muffled else OPEN_CUTOFF_HZ, 0.35)


## Вкл/выкл всей музыки (клавиша F9). Возвращает true, если музыка теперь выключена.
func toggle_mute() -> bool:
	var muted: bool = not AudioServer.is_bus_mute(_bus_idx)
	AudioServer.set_bus_mute(_bus_idx, muted)
	return muted


# =====================================================================
#  БОЕВЫЕ МУЗЫКАЛЬНЫЕ РЕПЛИКИ (адаптивная музыка)
# =====================================================================

func _on_match_started(_p1_name: String, _p2_name: String, _p1_portrait: Texture2D, _p2_portrait: Texture2D) -> void:
	if not CombatEvents.is_resimulating:
		play(_battle_track, 0.4)


## Новый раунд: если до этого звучал гул FINISH HIM или пауза после раунда — возвращаем боевую тему.
func _on_round_intro_started(_round_number: int) -> void:
	if not CombatEvents.is_resimulating:
		play(_battle_track, 0.8)


func _on_finish_him_triggered(_winner_id: int, _loser_id: int, _input_hint: String) -> void:
	if not CombatEvents.is_resimulating:
		play(FINISH_HIM_DRONE, 0.5)


## Фаталити играет в тишине: у нее свои звуки заряда и взрыва, а пауза в музыке усиливает момент.
func _on_fatality_triggered(_attacker_id: int, _fatality_data: FatalityData) -> void:
	if not CombatEvents.is_resimulating:
		stop(0.3)


## Решающий раунд закончен — музыка затихает под победную стойку (и звук win_flourish).
func _on_round_ended(_winner_id: int, p1_wins: int, p2_wins: int, _is_flawless: bool, _reason: String) -> void:
	if CombatEvents.is_resimulating:
		return
	if maxi(p1_wins, p2_wins) >= CombatConstants.ROUNDS_TO_WIN:
		stop(0.8)


## Фанфара победителя (один раз), а после нее — спокойная тема меню под экран победителя.
func _on_match_ended(_winner_id: int, _is_fatality: bool, _is_flawless: bool) -> void:
	if not CombatEvents.is_resimulating:
		play(VICTORY_FANFARE, 0.0, MENU_THEME)


# =====================================================================
#  ВНУТРЕННЕЕ
# =====================================================================

func _on_player_finished(player_index: int) -> void:
	if player_index != _active or _queued == &"":
		return
	var next_track: StringName = _queued
	_queued = &""
	play(next_track, 1.5)


## Плавное изменение громкости плеера. Анимируем ЛИНЕЙНУЮ громкость 0..1 и переводим ее в децибелы:
## если тянуть сами dB от -80 до 0, ухо услышит «тишина... тишина... и резко громко».
func _fade(player_index: int, target_gain: float, seconds: float, stop_after: bool) -> void:
	if _fade_tweens[player_index] != null:
		_fade_tweens[player_index].kill()
		_fade_tweens[player_index] = null
	var player: AudioStreamPlayer = _players[player_index]
	if seconds <= 0.0 or not player.playing:
		_apply_gain(maxf(target_gain, SILENT_GAIN), player_index)
		if stop_after:
			player.stop()
		return
	var tween: Tween = create_tween()
	tween.tween_method(_apply_gain.bind(player_index), _gains[player_index], maxf(target_gain, SILENT_GAIN), seconds)
	if stop_after:
		tween.tween_callback(player.stop)
	_fade_tweens[player_index] = tween


func _apply_gain(gain: float, player_index: int) -> void:
	_gains[player_index] = gain
	_players[player_index].volume_db = linear_to_db(gain)


func _get_stream(track_id: StringName) -> AudioStream:
	if _cache.has(track_id):
		return _cache[track_id]
	for ext: String in EXTENSIONS:
		var path: String = "%s%s.%s" % [MUSIC_DIR, track_id, ext]
		if not ResourceLoader.exists(path):
			continue
		var stream: AudioStream = load(path) as AudioStream
		if stream != null:
			_apply_loop(stream, LOOPING_TRACKS.has(track_id))
			_cache[track_id] = stream
			return stream
	if not _missing.has(track_id):
		_missing[track_id] = true
		push_warning("MusicManager: трек '%s' не найден в %s (.ogg / .mp3 / .wav)" % [track_id, MUSIC_DIR])
	return null


## У каждого формата свое свойство зацикливания. Для WAV петлю задаем по длине файла
## (сгенерированные .wav не содержат маркеров петли, а импортер по умолчанию ищет именно их).
func _apply_loop(stream: AudioStream, loop: bool) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = loop
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = loop
	elif stream is AudioStreamWAV:
		var wav: AudioStreamWAV = stream as AudioStreamWAV
		if not loop:
			wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
		elif wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * float(wav.mix_rate))  # в сэмплах; вниз — чтобы не выйти за край


func _ensure_lowpass(bus_idx: int) -> AudioEffectLowPassFilter:
	for i: int in range(AudioServer.get_bus_effect_count(bus_idx)):
		var existing: AudioEffect = AudioServer.get_bus_effect(bus_idx, i)
		if existing is AudioEffectLowPassFilter:
			return existing as AudioEffectLowPassFilter
	var lowpass: AudioEffectLowPassFilter = AudioEffectLowPassFilter.new()
	lowpass.cutoff_hz = OPEN_CUTOFF_HZ
	AudioServer.add_bus_effect(bus_idx, lowpass)
	return lowpass
