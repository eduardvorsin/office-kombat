class_name AudioManager
extends Node
## Менеджер аркадного звука (подписан на CombatEvents).
##
## Использует пул из 10 AudioStreamPlayer, чтобы несколько одновременных звуков
## (например, Trade двух ударов + приземление) не обрывали друг друга.
## Все звуки — чисто косметические и подавляются при CombatEvents.is_resimulating.

const POOL_SIZE: int = 10
const SFX_DIR: String = "res://assets/audio/sfx/"

var _players: Array[AudioStreamPlayer] = []
var _next_player_index: int = 0
var _streams: Dictionary[StringName, AudioStream] = {}


func _ready() -> void:
	# PROCESS_MODE_ALWAYS позволяет звукам кликов меню работать даже на паузе (Esc)!
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Шаг 9.3: звуки боя идут через свою шину SFX (громкость отдельно от музыки).
	AudioBuses.ensure_bus(AudioBuses.SFX, AudioBuses.SFX_DEFAULT_DB)
	for i: int in range(POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.bus = AudioBuses.SFX
		add_child(player)
		_players.append(player)

	_load_sfx_library()

	CombatEvents.hit_landed.connect(_on_hit_landed)
	CombatEvents.hit_blocked.connect(_on_hit_blocked)
	CombatEvents.projectiles_clashed.connect(_on_projectiles_clashed)
	CombatEvents.projectile_spawn_requested.connect(_on_projectile_spawned)
	CombatEvents.fighter_jumped.connect(_on_fighter_jumped)
	CombatEvents.fighter_landed.connect(_on_fighter_landed)
	CombatEvents.attack_started.connect(_on_attack_started)
	CombatEvents.super_activated.connect(_on_super_activated)
	CombatEvents.round_intro_started.connect(_on_round_intro_started)
	CombatEvents.round_fight_started.connect(_on_round_fight_started)
	CombatEvents.finish_him_triggered.connect(_on_finish_him_triggered)
	CombatEvents.fatality_triggered.connect(_on_fatality_triggered)
	CombatEvents.fatality_impacted.connect(_on_fatality_impacted)
	CombatEvents.win_pose_started.connect(_on_win_pose_started)
	CombatEvents.round_ended.connect(_on_round_ended)
	CombatEvents.ui_sfx_requested.connect(_on_ui_sfx_requested)


func play_sfx(sfx_id: StringName, volume_db: float = -4.0, pitch_jitter: float = 0.06) -> void:
	if CombatEvents.is_resimulating:
		return
	if not _streams.has(sfx_id):
		return

	var player: AudioStreamPlayer = _players[_next_player_index]
	_next_player_index = (_next_player_index + 1) % POOL_SIZE
	player.stream = _streams[sfx_id]
	player.volume_db = volume_db
	player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter) if pitch_jitter > 0.0 else 1.0
	player.play()


func _load_sfx_library() -> void:
	var names: Array[StringName] = [
		&"hit_light", &"hit_heavy", &"uppercut", &"block", &"whiff",
		&"jump", &"land", &"fireball", &"clash", &"super_flash",
		&"round_bell", &"fight_gong", &"finish_him", &"ko_boom", &"fatality_charge", &"fatality_boom",
		&"win_flourish", &"ui_move", &"ui_confirm", &"ui_back",
	]
	for sfx_name: StringName in names:
		var path: String = SFX_DIR + String(sfx_name) + ".wav"
		if ResourceLoader.exists(path):
			var stream: AudioStream = load(path) as AudioStream
			if stream != null:
				_streams[sfx_name] = stream


func _on_hit_landed(hit_info: HitInfo) -> void:
	if hit_info.move == null:
		return
	if hit_info.move.move_id == &"uppercut":
		play_sfx(&"uppercut", -2.0, 0.04)
	elif hit_info.damage_dealt >= 90 or hit_info.move.knockdown:
		play_sfx(&"hit_heavy", -3.0, 0.06)
	else:
		play_sfx(&"hit_light", -4.0, 0.08)


func _on_hit_blocked(_hit_info: HitInfo) -> void:
	play_sfx(&"block", -4.0, 0.07)


func _on_projectiles_clashed(_contact_point: Vector2) -> void:
	play_sfx(&"clash", -3.0, 0.05)


func _on_projectile_spawned(_owner_id: int, _move: MoveData, _direction: int, _spawn_pos: Vector2) -> void:
	play_sfx(&"fireball", -4.0, 0.06)


func _on_fighter_jumped(_player_id: int) -> void:
	play_sfx(&"jump", -7.0, 0.06)


func _on_fighter_landed(_player_id: int, _foot_pos: Vector2) -> void:
	play_sfx(&"land", -8.0, 0.08)


func _on_attack_started(_player_id: int, move: MoveData) -> void:
	if move != null and not move.spawns_projectile and not move.is_super_move:
		play_sfx(&"whiff", -8.0, 0.1)


func _on_super_activated(_player_id: int, _move: MoveData, _origin_pos: Vector2) -> void:
	play_sfx(&"super_flash", -1.5, 0.0)


func _on_round_intro_started(_round_number: int) -> void:
	play_sfx(&"round_bell", -3.0, 0.0)


func _on_round_fight_started(_round_number: int) -> void:
	play_sfx(&"fight_gong", -2.0, 0.0)


func _on_finish_him_triggered(_winner_id: int, _loser_id: int, _hint: String) -> void:
	play_sfx(&"finish_him", -2.0, 0.0)


func _on_fatality_triggered(_attacker_id: int, _fatality: FatalityData) -> void:
	play_sfx(&"fatality_charge", -2.5, 0.0)


func _on_fatality_impacted(_attacker_id: int, _fatality: FatalityData, _impact_pos: Vector2) -> void:
	play_sfx(&"fatality_boom", -1.0, 0.0)


func _on_win_pose_started(_winner_id: int, _fighter_data: FighterData, _winner_pos: Vector2) -> void:
	play_sfx(&"win_flourish", -3.0, 0.0)


func _on_round_ended(_winner_id: int, _p1_wins: int, _p2_wins: int, _is_flawless: bool, reason: String) -> void:
	if reason != "FATALITY":
		play_sfx(&"ko_boom", -3.0, 0.0)


func _on_ui_sfx_requested(sfx_id: StringName) -> void:
	play_sfx(sfx_id, -5.0, 0.02)
