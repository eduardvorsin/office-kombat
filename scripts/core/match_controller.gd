class_name MatchController
extends Node2D
## Единый оркестратор боевой симуляции (вешается на корневую ноду арены TestArena).
##
## Содержит ЕДИНСТВЕННЫЙ _physics_process() в боевой системе и управляет 6 фазами матча:
##   ROUND_INTRO -> FIGHTING -> FINISH_HIM -> FATALITY_CINEMATIC -> ROUND_END -> MATCH_END
##
## Вся игровая логика и таймеры работают строго в целочисленных тиках (60 FPS).
## Единственное _process(delta) здесь — плавное затухание затемнения фона (чистая косметика).

const DEFAULT_ROSTER_PATHS: Array[String] = [
	"res://resources/fighters/coder/coder_data.tres",
	"res://resources/fighters/bass/bass_data.tres",
	"res://resources/fighters/phantom/phantom_data.tres",
	"res://resources/fighters/tiger/tiger_data.tres",
	"res://resources/fighters/nova/nova_data.tres",
]
## Арены (Шаг 10.2). ПОРЯДОК ВАЖЕН: в онлайне хост передает клиенту индекс арены в этом списке.
const DEFAULT_STAGE_PATHS: Array[String] = [
	"res://resources/stages/office.tres",
	"res://resources/stages/open_space.tres",
	"res://resources/stages/bc_porch.tres",
	"res://resources/stages/bc_corridor.tres",
	"res://resources/stages/bc_lobby.tres",
	"res://resources/stages/supermarket.tres",
]

@export var fighter_p1: Fighter
@export var fighter_p2: Fighter
@export var debug_overlay: DebugOverlay
## Сцена снаряда (scenes/fighter/projectile.tscn), назначается в Инспекторе.
@export var projectile_scene: PackedScene
## Опциональный ColorRect в TestArena (между Floor и бойцами) для затемнения фона на фаталити.
@export var dim_overlay: ColorRect

## Профили бойцов (coder / bass / phantom / tiger / nova). Если оба одинаковые — включается mirror tint.
@export var p1_fighter_data: FighterData
@export var p2_fighter_data: FighterData
## Полный ростер для быстрого переключения в бою по F2 (P1) и F3 (P2). Если пуст — загружается автоматически.
@export var roster: Array[FighterData] = []

## Фон арены (Sprite2D). Если не назначен — ищется нода StageBackground или Sprite2D у TestArena.
@export var stage_background: Sprite2D

## Временные цвета (используются только если у бойца не задан спрайтшит).
@export var p1_color: Color = Color(0.31, 0.66, 0.87, 1.0)
@export var p2_color: Color = Color(0.94, 0.28, 0.44, 1.0)

const TRAINING_REFILL_IDLE_TICKS: int = 45

var _p1_provider: InputProvider
var _p2_provider: InputProvider
var _p2_local_provider: LocalInputProvider
var _p2_ai_provider: AIInputProvider
var _p2_dummy_provider: DummyInputProvider
## Онлайн-режим: Rollback-менеджер сам вызывает simulate_tick() (включая пересчет при откатах).
var _net: RollbackNetManager = null
var _local_input_muted: bool = false
var _online_bot_pilot: bool = false
var _online_pilot_ai: AIInputProvider = null
var _projectiles: Array[Projectile] = []
var _roster: Array[FighterData] = []
var _stages: Array[StageData] = []
var _current_stage: StageData = null
## «Свет» арены: CanvasModulate подкрашивает весь мир (фон, бойцов, VFX), но не HUD на CanvasLayer.
var _stage_light: CanvasModulate = null
var _p1_roster_index: int = 0
var _p2_roster_index: int = 1
var _session: GameSession = GameSession.new()
var _p1_alt_palette: bool = false
var _p2_alt_palette: bool = false
var _match_active: bool = true
var _p1_training_idle_ticks: int = 0
var _p2_training_idle_ticks: int = 0

var _current_tick: int = 0
var _hitstop_frames: int = 0
var _is_ready_to_simulate: bool = false

## Состояние матча и раундов (все таймеры — строго в тиках!).
var _phase: CombatConstants.MatchPhase = CombatConstants.MatchPhase.ROUND_INTRO
var _phase_ticks: int = 0
var _round_number: int = 0
var _p1_wins: int = 0
var _p2_wins: int = 0
var _round_timer_ticks: int = CombatConstants.ROUND_DURATION_TICKS
var _last_announced_second: int = CombatConstants.ROUND_DURATION_SECONDS

var _finish_winner_id: int = 0
var _round_winner_id: int = 0
var _round_is_fatality: bool = false
var _round_is_flawless: bool = false
var _win_pose_triggered: bool = false
var _first_attack_awarded: bool = false
var _active_fatality: FatalityData = null
var _fatality_frame: int = 0

## Временные буферы попаданий за текущий тик (для передачи смертельного удара в DeadState).
var _last_hit_on_p1: HitInfo = null
var _last_hit_on_p2: HitInfo = null
var _dizzy_finishing_hit: HitInfo = null

## Косметическая целевая прозрачность затемнения фона и таймер вспышки Суперудара.
var _target_dim_alpha: float = 0.0
var _super_flash_ticks: int = 0
## Ручной слот сохранения состояния по клавише [1] (загрузка — по клавише [2]).
var _manual_save_slot: Dictionary = {}


func _ready() -> void:
	if fighter_p1 == null or fighter_p2 == null:
		push_error("MatchController: назначь FighterP1 и FighterP2 в Инспекторе у TestArena!")
		return

	if projectile_scene == null:
		push_warning("MatchController: назначь projectile_base.tscn в слот Projectile Scene у TestArena!")

	if dim_overlay != null:
		dim_overlay.color = Color(0.0, 0.0, 0.0, 0.0)
		dim_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Делаем чуть шире экрана, чтобы при сильной тряске камеры края фона не просвечивали.
		dim_overlay.position = Vector2(CombatConstants.ARENA_LEFT - 32.0, -35.0)
		dim_overlay.size = Vector2(CombatConstants.ARENA_RIGHT - CombatConstants.ARENA_LEFT + 64.0, 340.0)

	_p1_provider = LocalInputProvider.new("p1_")
	_p2_local_provider = LocalInputProvider.new("p2_")
	_p2_ai_provider = AIInputProvider.new(fighter_p2, fighter_p1, self, _session.ai_difficulty)
	_p2_dummy_provider = DummyInputProvider.new(fighter_p2, fighter_p1, _p2_ai_provider, _p2_local_provider)
	_configure_input_providers()

	_init_roster()
	_init_stages()
	_apply_selected_fighters()

	CombatEvents.hitstop_requested.connect(_on_hitstop_requested)
	CombatEvents.super_activated.connect(_on_super_activated)
	CombatEvents.projectile_spawn_requested.connect(_on_projectile_spawn_requested)
	CombatEvents.rematch_requested.connect(_on_rematch_requested)

	# Если на арене есть GameFlowOverlay, ждем выбора режима и бойцов в меню (без гонга на старте!).
	if _has_game_flow_overlay():
		_match_active = false
		fighter_p1.reset_for_round(CombatConstants.P1_START_POS, 1)
		fighter_p2.reset_for_round(CombatConstants.P2_START_POS, -1)
	else:
		_match_active = true
		restart_match()

	_is_ready_to_simulate = true


func _unhandled_input(event: InputEvent) -> void:
	if not _is_ready_to_simulate or not _match_active or _roster.is_empty():
		return
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	# В онлайне разрешен ТОЛЬКО F4 (Bot Pilot — эмулирует локальный ввод для соло-теста в 2 окна);
	# локальные чит-клавиши (F2/F3 смена бойца, Save/Load, RB Test) запрещены, чтобы не вызвать десинк!
	if _session.is_online():
		if key_event.physical_keycode == KEY_F4:
			_toggle_online_bot_pilot()
		return

	if key_event.physical_keycode == KEY_F2:
		_cycle_fighter(1)
	elif key_event.physical_keycode == KEY_F3:
		_cycle_fighter(2)
	elif key_event.physical_keycode == KEY_F4 and _session.is_training():
		_cycle_training_dummy_mode()
	elif key_event.physical_keycode == KEY_1:
		save_manual_snapshot()
	elif key_event.physical_keycode == KEY_2:
		load_manual_snapshot()
	elif key_event.physical_keycode == KEY_3:
		run_determinism_test()


func _process(delta: float) -> void:
	if dim_overlay != null:
		var desired_alpha: float = (
			maxf(_target_dim_alpha, 0.64) if _super_flash_ticks > 0 else _target_dim_alpha
		)
		var speed: float = 14.0 if _super_flash_ticks > 0 else 3.2
		dim_overlay.color.a = move_toward(dim_overlay.color.a, desired_alpha, speed * delta)


func _physics_process(_delta: float) -> void:
	if not _is_ready_to_simulate or not _match_active:
		return

	if _net != null:
		# Локальная переменная держит ссылку на RefCounted-менеджер до конца кадра.
		var net: RollbackNetManager = _net
		net.advance(_poll_online_local_held())
		return

	var p1_input: InputFrame = _p1_provider.poll(_current_tick)
	var p2_input: InputFrame = _p2_provider.poll(_current_tick)
	simulate_tick(p1_input, p2_input)


func get_roster() -> Array[FighterData]:
	return _roster


func get_stages() -> Array[StageData]:
	return _stages


## Ставит арену: фон, оттенок освещения. Чистая косметика — на бой и Rollback не влияет.
func apply_stage(stage: StageData) -> void:
	if stage == null and not _stages.is_empty():
		stage = _stages[0]
	_current_stage = stage
	if stage == null:
		return
	if stage_background != null and stage.background != null:
		var tex_size: Vector2 = stage.background.get_size()
		var view: Vector2 = Vector2(CombatConstants.ARENA_RIGHT - CombatConstants.ARENA_LEFT, 270.0)
		# «cover»: масштаб, при котором картинка закрывает весь мир арены (960×540 -> ровно 0.5).
		var k: float = maxf(view.x / tex_size.x, view.y / tex_size.y)
		stage_background.texture = stage.background
		stage_background.centered = false
		stage_background.scale = Vector2(k, k)
		stage_background.position = Vector2(CombatConstants.ARENA_LEFT, 0.0)
	if _stage_light == null:
		_stage_light = CanvasModulate.new()
		_stage_light.name = "StageLight"
		add_child(_stage_light)
	_stage_light.color = stage.light_tint


func get_current_stage() -> StageData:
	return _current_stage


func get_current_session() -> GameSession:
	return _session


func get_current_tick() -> int:
	return _current_tick


func get_phase() -> CombatConstants.MatchPhase:
	return _phase


## Счет матча (x = победы P1, y = победы P2) — для экрана победителя.
func get_match_score() -> Vector2i:
	return Vector2i(_p1_wins, _p2_wins)


## --- Онлайн (Шаг 7.2) ---

## Запускает онлайн-матч: оба клиента стартуют с одинакового кадра 0 и одинакового состава бойцов.
func start_online_session(session: GameSession, transport: ENetTransport) -> void:
	_local_input_muted = false
	_online_bot_pilot = false
	_net = RollbackNetManager.new(self, transport, session.local_player_id, session.online_input_delay)
	start_session(session)
	var my_fighter: Fighter = fighter_p1 if session.local_player_id == 1 else fighter_p2
	var opp_fighter: Fighter = fighter_p2 if session.local_player_id == 1 else fighter_p1
	_online_pilot_ai = AIInputProvider.new(
		my_fighter, opp_fighter, self, GameSession.AIDifficulty.MEDIUM, 505000 + session.local_player_id
	)


func end_online_session() -> void:
	_net = null
	_local_input_muted = false
	_online_bot_pilot = false
	_online_pilot_ai = null
	set_match_active(false)


func is_online_active() -> bool:
	return _net != null


func set_local_input_muted(muted: bool) -> void:
	_local_input_muted = muted


## После тихого пересчета (Rollback) синхронизируем HUD и, если фаза матча изменилась внутри пересчета
## (например, KO случился именно в пересчитанном кадре), повторно публикуем событие этой фазы.
func present_after_rollback(prev_phase: CombatConstants.MatchPhase) -> void:
	sync_hud_state()
	if _phase == CombatConstants.MatchPhase.FINISH_HIM:
		_emit_finish_him_status()
	if _phase == prev_phase:
		return
	match _phase:
		CombatConstants.MatchPhase.ROUND_INTRO:
			CombatEvents.round_intro_started.emit(_round_number)
		CombatConstants.MatchPhase.FIGHTING:
			CombatEvents.round_fight_started.emit(_round_number)
		CombatConstants.MatchPhase.FINISH_HIM:
			var winner: Fighter = _get_fighter(_finish_winner_id)
			var loser_id: int = 2 if _finish_winner_id == 1 else 1
			CombatEvents.finish_him_triggered.emit(_finish_winner_id, loser_id, winner.get_primary_fatality_hint())
		CombatConstants.MatchPhase.FATALITY_CINEMATIC:
			if _active_fatality != null:
				CombatEvents.fatality_triggered.emit(_finish_winner_id, _active_fatality)
		CombatConstants.MatchPhase.ROUND_END:
			var reason: String = "FATALITY" if _round_is_fatality else ""
			CombatEvents.round_ended.emit(_round_winner_id, _p1_wins, _p2_wins, _round_is_flawless, reason)
			if _win_pose_triggered and _round_winner_id != 0:
				var rw: Fighter = _get_fighter(_round_winner_id)
				CombatEvents.win_pose_started.emit(rw.player_id, rw.fighter_data, rw.global_position)
		CombatConstants.MatchPhase.MATCH_END:
			CombatEvents.match_ended.emit(_round_winner_id, _round_is_fatality, _round_is_flawless)
			if _win_pose_triggered and _round_winner_id != 0:
				var mw: Fighter = _get_fighter(_round_winner_id)
				CombatEvents.win_pose_started.emit(mw.player_id, mw.fighter_data, mw.global_position)


func _on_rematch_requested() -> void:
	if _net != null and _session.is_online():
		# В онлайне реванш стартует только когда его подтвердили ОБА игрока.
		_net.request_rematch()
		return
	restart_match()


func _toggle_online_bot_pilot() -> void:
	_online_bot_pilot = not _online_bot_pilot
	if _online_bot_pilot and _online_pilot_ai != null:
		_online_pilot_ai.reset_for_round(505000 + _current_tick)
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	CombatEvents.status_toast_requested.emit(
		Loc.tr_pair("ONLINE BOT PILOT: ", "ИИ-ПИЛОТ ОНЛАЙН: ") + (Loc.tr_pair("ON", "ВКЛ") if _online_bot_pilot else Loc.tr_pair("OFF", "ВЫКЛ")),
		""
	)


func _poll_online_local_held() -> int:
	if _local_input_muted:
		return InputFrame.ButtonFlag.NONE
	if _online_bot_pilot and _online_pilot_ai != null:
		return _online_pilot_ai.poll(_current_tick).held

	# В активном онлайн-окне работают ОБЕ раскладки (WASD и Стрелки+Numpad),
	# чтобы при тесте в 2 окна не путаться, каким окном ты сейчас управляешь.
	var held: int = _p1_provider.poll(_current_tick).held | _p2_local_provider.poll(_current_tick).held
	const LR_MASK: int = InputFrame.ButtonFlag.LEFT | InputFrame.ButtonFlag.RIGHT
	if (held & LR_MASK) == LR_MASK:
		held &= ~LR_MASK
	const UD_MASK: int = InputFrame.ButtonFlag.UP | InputFrame.ButtonFlag.DOWN
	if (held & UD_MASK) == UD_MASK:
		held &= ~UD_MASK
	return held


func is_finish_him_winner(player_id: int) -> bool:
	return _phase == CombatConstants.MatchPhase.FINISH_HIM and _finish_winner_id == player_id


func find_approaching_projectile(defender: Fighter, max_distance: float) -> Projectile:
	if defender == null:
		return null
	var closest: Projectile = null
	var best_dist: float = max_distance
	for proj: Projectile in _projectiles:
		if proj == null or proj.is_expired or proj.owner_id == defender.player_id:
			continue
		var delta_x: float = defender.global_position.x - proj.global_position.x
		# Снаряд должен лететь В СТОРОНУ защитника (знак delta_x совпадает с proj.direction).
		if delta_x * float(proj.direction) < -8.0:
			continue
		var dist: float = absf(delta_x)
		if dist <= best_dist:
			best_dist = dist
			closest = proj
	return closest


func set_match_active(active: bool) -> void:
	_match_active = active
	if not active:
		_clear_all_projectiles()
		_hitstop_frames = 0
		_super_flash_ticks = 0
		_target_dim_alpha = 0.0


## Запускает матч с параметрами, выбранными игроками в Main Menu и Character Select.
func start_session(session: GameSession) -> void:
	_session = session if session != null else GameSession.new()
	if _session.p1_fighter != null:
		p1_fighter_data = _session.p1_fighter
		var i1: int = _find_roster_index(p1_fighter_data.fighter_id)
		if i1 >= 0:
			_p1_roster_index = i1
	if _session.p2_fighter != null:
		p2_fighter_data = _session.p2_fighter
		var i2: int = _find_roster_index(p2_fighter_data.fighter_id)
		if i2 >= 0:
			_p2_roster_index = i2

	_p1_alt_palette = _session.p1_use_alt_palette
	_p2_alt_palette = _session.p2_use_alt_palette
	apply_stage(_session.stage)
	if _session.is_training() and _p2_dummy_provider != null:
		_p2_dummy_provider.mode = DummyInputProvider.DummyMode.STAND
	_configure_input_providers()
	_apply_selected_fighters()
	_match_active = true
	restart_match()


## Полностью перезапускает матч (счет 0:0, Раунд 1) без перезагрузки сцены.
func restart_match() -> void:
	_match_active = true
	_manual_save_slot.clear()
	# Обнуляем часы симуляции: у обоих онлайн-клиентов матч начинается с тика 0.
	_current_tick = 0
	_last_hit_on_p1 = null
	_last_hit_on_p2 = null
	_dizzy_finishing_hit = null
	_p1_wins = 0
	_p2_wins = 0
	_round_number = 0
	_p1_training_idle_ticks = 0
	_p2_training_idle_ticks = 0
	fighter_p1.reset_meter_for_match()
	fighter_p2.reset_meter_for_match()
	if _session.is_training():
		fighter_p1.restore_full_super_meter()
		fighter_p2.restore_full_super_meter()
	_configure_input_providers()
	if _net != null:
		_net.reset_for_match()
	CombatEvents.session_configured.emit(_get_p2_role_tag(), _session.is_training())
	CombatEvents.fighters_assigned.emit(fighter_p1.fighter_data, fighter_p2.fighter_data)
	CombatEvents.match_started.emit(
		fighter_p1.display_name,
		fighter_p2.display_name,
		fighter_p1.portrait,
		fighter_p2.portrait
	)
	_start_next_round()


func _configure_input_providers() -> void:
	if _p2_ai_provider != null:
		_p2_ai_provider.set_difficulty(_session.ai_difficulty)
	match _session.mode:
		GameSession.GameMode.VERSUS_CPU:
			_p2_provider = _p2_ai_provider
		GameSession.GameMode.TRAINING:
			if _p2_ai_provider != null:
				_p2_ai_provider.set_difficulty(GameSession.AIDifficulty.MEDIUM)
			_p2_provider = _p2_dummy_provider
		_:
			_p2_provider = _p2_local_provider


func _get_p2_role_tag() -> String:
	match _session.mode:
		GameSession.GameMode.VERSUS_CPU:
			return "CPU"
		GameSession.GameMode.TRAINING:
			return _p2_dummy_provider.get_mode_label() if _p2_dummy_provider != null else "DUMMY"
		GameSession.GameMode.ONLINE_VERSUS:
			return "NET" if _session.local_player_id == 1 else "YOU"
		_:
			return "P2"


func _cycle_training_dummy_mode() -> void:
	if _p2_dummy_provider == null:
		return
	var new_mode: DummyInputProvider.DummyMode = _p2_dummy_provider.cycle_mode()
	if new_mode == DummyInputProvider.DummyMode.CPU_SPARRING and _p2_ai_provider != null:
		_p2_ai_provider.reset_for_round(200200 + _current_tick)
	var label: String = _p2_dummy_provider.get_mode_label()
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	CombatEvents.status_toast_requested.emit(Loc.tr_pair("DUMMY MODE: ", "МАНЕКЕН: ") + Loc.role_tag(label), label)


func _init_stages() -> void:
	_stages.clear()
	for path: String in DEFAULT_STAGE_PATHS:
		if ResourceLoader.exists(path):
			var loaded: StageData = load(path) as StageData
			if loaded != null:
				_stages.append(loaded)
	if stage_background == null:
		stage_background = get_node_or_null("StageBackground") as Sprite2D
	if stage_background == null:
		stage_background = get_node_or_null("Sprite2D") as Sprite2D


func _init_roster() -> void:
	_roster.clear()
	for entry: FighterData in roster:
		if entry != null:
			_roster.append(entry)

	if _roster.is_empty():
		for path: String in DEFAULT_ROSTER_PATHS:
			if ResourceLoader.exists(path):
				var loaded: FighterData = load(path) as FighterData
				if loaded != null:
					_roster.append(loaded)

	var p1_initial: FighterData = p1_fighter_data if p1_fighter_data != null else fighter_p1.fighter_data
	var p2_initial: FighterData = p2_fighter_data if p2_fighter_data != null else fighter_p2.fighter_data
	if p1_initial != null:
		var idx1: int = _find_roster_index(p1_initial.fighter_id)
		if idx1 >= 0:
			_p1_roster_index = idx1
	if p2_initial != null:
		var idx2: int = _find_roster_index(p2_initial.fighter_id)
		if idx2 >= 0:
			_p2_roster_index = idx2
	elif _roster.size() > 1:
		_p2_roster_index = 1


func _find_roster_index(id: StringName) -> int:
	for i: int in range(_roster.size()):
		if _roster[i].fighter_id == id:
			return i
	return -1


func _cycle_fighter(player_slot: int) -> void:
	if _roster.is_empty():
		return
	if player_slot == 1:
		_p1_roster_index = (_p1_roster_index + 1) % _roster.size()
		p1_fighter_data = _roster[_p1_roster_index]
	else:
		_p2_roster_index = (_p2_roster_index + 1) % _roster.size()
		p2_fighter_data = _roster[_p2_roster_index]

	_apply_selected_fighters()
	restart_match()


func _apply_selected_fighters() -> void:
	var p1_data: FighterData = p1_fighter_data if p1_fighter_data != null else fighter_p1.fighter_data
	var p2_data: FighterData = p2_fighter_data if p2_fighter_data != null else fighter_p2.fighter_data
	if not _roster.is_empty():
		if p1_data == null:
			p1_data = _roster[_p1_roster_index % _roster.size()]
		if p2_data == null:
			p2_data = _roster[_p2_roster_index % _roster.size()]

	if p1_data != null:
		fighter_p1.fighter_data = p1_data
		_session.p1_fighter = p1_data
	if p2_data != null:
		fighter_p2.fighter_data = p2_data
		_session.p2_fighter = p2_data

	var same_fighter: bool = (p1_data != null and p2_data != null and p1_data.fighter_id == p2_data.fighter_id)
	var use_p1_tint: bool = _p1_alt_palette
	var use_p2_tint: bool = _p2_alt_palette or (same_fighter and not _p1_alt_palette)
	fighter_p1.setup(1, 1, p1_color, use_p1_tint)
	fighter_p2.setup(2, -1, p2_color, use_p2_tint)


func _has_game_flow_overlay() -> bool:
	for child: Node in get_children():
		if child is CanvasLayer and child.get_script() != null:
			var script_res: Script = child.get_script() as Script
			if script_res != null and script_res.resource_path.ends_with("game_flow_overlay.gd"):
				return true
	return false


## Чистый шаг симуляции за 1 тик (на Этапе 7 его сможет вызывать Rollback-менеджер).
func simulate_tick(raw_p1_input: InputFrame, raw_p2_input: InputFrame) -> void:
	_current_tick += 1

	var p1_input: InputFrame = _filter_input_for_phase(1, raw_p1_input)
	var p2_input: InputFrame = _filter_input_for_phase(2, raw_p2_input)

	# Записываем ввод в кольцевые буферы ДО проверки Hitstop, чтобы нажатия
	# во время короткого стоп-кадра не «проглатывались».
	fighter_p1.record_input(p1_input)
	fighter_p2.record_input(p2_input)

	if _hitstop_frames > 0:
		_hitstop_frames -= 1
		_super_flash_ticks = maxi(_super_flash_ticks - 1, 0)
		fighter_p1.step_hitstop_visual()
		fighter_p2.step_hitstop_visual()
		if _hitstop_frames == 0:
			fighter_p1.end_hitstop_visual()
			fighter_p2.end_hitstop_visual()
		_update_debug(p1_input, p2_input)
		return

	_super_flash_ticks = maxi(_super_flash_ticks - 1, 0)

	# В фазе FINISH_HIM проверяем фаталити ДО шага бойца — так сработает даже при удержании Block!
	if _phase == CombatConstants.MatchPhase.FINISH_HIM:
		if _try_trigger_fatality():
			p1_input = _make_empty_input()
			p2_input = _make_empty_input()

	if _phase == CombatConstants.MatchPhase.FATALITY_CINEMATIC:
		_step_fatality_cinematic()
		fighter_p1.step(p1_input)
		fighter_p2.step(p2_input)
		_resolve_pushboxes()
		_update_debug(p1_input, p2_input)
		return

	fighter_p1.step(p1_input)
	fighter_p2.step(p2_input)

	_step_projectiles()
	_resolve_pushboxes()
	_update_auto_facing()
	_resolve_combat_hits()
	_cleanup_expired_projectiles()
	_step_match_rules()

	_update_debug(p1_input, p2_input)


func _start_next_round() -> void:
	_round_number += 1
	_clear_all_projectiles()
	_hitstop_frames = 0
	_finish_winner_id = 0
	_round_winner_id = 0
	_round_is_fatality = false
	_round_is_flawless = false
	_win_pose_triggered = false
	_first_attack_awarded = false
	_active_fatality = null
	_fatality_frame = 0
	_dizzy_finishing_hit = null
	_target_dim_alpha = 0.0
	_super_flash_ticks = 0

	fighter_p1.reset_for_round(CombatConstants.P1_START_POS, 1)
	fighter_p2.reset_for_round(CombatConstants.P2_START_POS, -1)
	if _p2_ai_provider != null:
		_p2_ai_provider.reset_for_round(200200 + _round_number * 97 + _current_tick)
	if not CombatEvents.is_resimulating and _online_pilot_ai != null:
		_online_pilot_ai.reset_for_round(505000 + _round_number * 97 + _current_tick)
	_resolve_pushboxes()
	_update_auto_facing()

	if _session.is_training():
		_round_timer_ticks = CombatConstants.ROUND_DURATION_TICKS
		_last_announced_second = -1
		CombatEvents.round_timer_updated.emit(-1)
		_phase = CombatConstants.MatchPhase.FIGHTING
		_phase_ticks = 0
		CombatEvents.round_fight_started.emit(1)
		return

	_round_timer_ticks = CombatConstants.ROUND_DURATION_TICKS
	_last_announced_second = CombatConstants.ROUND_DURATION_SECONDS
	CombatEvents.round_timer_updated.emit(_last_announced_second)

	_phase = CombatConstants.MatchPhase.ROUND_INTRO
	_phase_ticks = CombatConstants.ROUND_INTRO_TICKS
	CombatEvents.round_intro_started.emit(_round_number)


func _step_match_rules() -> void:
	match _phase:
		CombatConstants.MatchPhase.ROUND_INTRO:
			_phase_ticks -= 1
			if _phase_ticks <= 0:
				_phase = CombatConstants.MatchPhase.FIGHTING
				CombatEvents.round_fight_started.emit(_round_number)

		CombatConstants.MatchPhase.FIGHTING:
			if _session.is_training():
				_p1_training_idle_ticks = _step_training_refill(fighter_p1, _p1_training_idle_ticks)
				_p2_training_idle_ticks = _step_training_refill(fighter_p2, _p2_training_idle_ticks)
				return

			_round_timer_ticks = maxi(_round_timer_ticks - 1, 0)
			var seconds_left: int = ceili(float(_round_timer_ticks) / float(CombatConstants.PHYSICS_FPS))
			if seconds_left != _last_announced_second:
				_last_announced_second = seconds_left
				CombatEvents.round_timer_updated.emit(seconds_left)

			var p1_ko: bool = fighter_p1.current_hp <= 0
			var p2_ko: bool = fighter_p2.current_hp <= 0
			if p1_ko and p2_ko:
				CombatEvents.hitstop_requested.emit(CombatConstants.KO_HITSTOP_FRAMES)
				fighter_p1.force_dead(_last_hit_on_p1)
				fighter_p2.force_dead(_last_hit_on_p2)
				_enter_round_end(0, false, "DOUBLE KO")
			elif p1_ko:
				_handle_ko(2, 1, _last_hit_on_p1)
			elif p2_ko:
				_handle_ko(1, 2, _last_hit_on_p2)
			elif _round_timer_ticks <= 0:
				if fighter_p1.current_hp == fighter_p2.current_hp:
					_enter_round_end(0, false, "DRAW")
				elif fighter_p1.current_hp > fighter_p2.current_hp:
					_enter_round_end(1, false, "TIME OVER")
				else:
					_enter_round_end(2, false, "TIME OVER")

		CombatConstants.MatchPhase.FINISH_HIM:
			var loser: Fighter = _get_fighter(2 if _finish_winner_id == 1 else 1)
			if _dizzy_finishing_hit != null:
				CombatEvents.hitstop_requested.emit(CombatConstants.KO_HITSTOP_FRAMES)
				loser.force_dead(_dizzy_finishing_hit)
				_dizzy_finishing_hit = null
				_enter_round_end(_finish_winner_id, false, "")
				return

			_phase_ticks -= 1
			if _phase_ticks <= 0:
				loser.force_dead()
				_enter_round_end(_finish_winner_id, false, "")
			else:
				_emit_finish_him_status()

		CombatConstants.MatchPhase.ROUND_END:
			_try_enter_winner_pose()
			_phase_ticks -= 1
			if _phase_ticks <= 0:
				if _p1_wins >= CombatConstants.ROUNDS_TO_WIN or _p2_wins >= CombatConstants.ROUNDS_TO_WIN:
					_phase = CombatConstants.MatchPhase.MATCH_END
					CombatEvents.match_ended.emit(_round_winner_id, _round_is_fatality, _round_is_flawless)
				else:
					_start_next_round()

		CombatConstants.MatchPhase.MATCH_END:
			pass


func _handle_ko(winner_id: int, loser_id: int, killing_hit: HitInfo) -> void:
	CombatEvents.hitstop_requested.emit(CombatConstants.KO_HITSTOP_FRAMES)
	var winner: Fighter = _get_fighter(winner_id)
	var loser: Fighter = _get_fighter(loser_id)
	var winner_wins: int = _p1_wins if winner_id == 1 else _p2_wins

	# Фаза «FINISH HIM!» включается только в решающем раунде (для 2-й победы).
	if winner_wins + 1 >= CombatConstants.ROUNDS_TO_WIN:
		_clear_all_projectiles()
		loser.force_dizzy()
		winner.input_buffer.clear()
		_finish_winner_id = winner_id
		_dizzy_finishing_hit = null
		_phase = CombatConstants.MatchPhase.FINISH_HIM
		_phase_ticks = CombatConstants.FINISH_HIM_TICKS
		_target_dim_alpha = CombatConstants.ARENA_DIM_FINISH_HIM
		CombatEvents.finish_him_triggered.emit(winner_id, loser_id, winner.get_primary_fatality_hint())
		_emit_finish_him_status()
	else:
		loser.force_dead(killing_hit)
		_enter_round_end(winner_id, false, "")


func _try_trigger_fatality() -> bool:
	var winner: Fighter = _get_fighter(_finish_winner_id)
	var loser: Fighter = _get_fighter(2 if _finish_winner_id == 1 else 1)
	if not winner.is_actionable_for_fatality():
		return false

	var distance: float = absf(loser.global_position.x - winner.global_position.x)
	var fatality: FatalityData = winner.poll_fatality(distance)
	if fatality == null:
		return false

	_clear_all_projectiles()
	_active_fatality = fatality
	_fatality_frame = 0
	_phase = CombatConstants.MatchPhase.FATALITY_CINEMATIC
	_phase_ticks = fatality.sequence_duration_frames
	_target_dim_alpha = CombatConstants.ARENA_DIM_FATALITY

	winner.force_idle()
	winner.set_fatality_pose_stage(1)
	CombatEvents.fatality_triggered.emit(_finish_winner_id, fatality)
	CombatEvents.fatality_cinematic_started.emit(
		_finish_winner_id, fatality, winner.global_position, loser.global_position
	)
	return true


func _step_fatality_cinematic() -> void:
	var winner: Fighter = _get_fighter(_finish_winner_id)
	var loser: Fighter = _get_fighter(2 if _finish_winner_id == 1 else 1)
	var impact_frame: int = _active_fatality.impact_frame if _active_fatality != null else 45
	var theme_col: Color = _active_fatality.theme_color if _active_fatality != null else Color(1.0, 0.2, 0.2, 1.0)

	if _fatality_frame < impact_frame:
		# Фаза зарядки: пульсирующее фирменное свечение атакующего.
		var pulse: float = 0.5 + 0.5 * sin(float(_fatality_frame) * 0.65)
		winner.set_fatality_charge_visual(true, pulse, theme_col)
	elif _fatality_frame == impact_frame:
		# Момент добивания: рывок вплотную, стоп-кадр, тряска и разгром цели.
		var stand_off: float = winner.get_half_width() + loser.get_half_width() + 2.0
		winner.global_position.x = loser.global_position.x - float(winner.facing_dir) * stand_off
		_clamp_fighter_to_arena(winner)
		winner.set_fatality_pose_stage(2)
		winner.set_fatality_charge_visual(true, 1.0, theme_col)
		loser.force_fatality_death()
		var impact_pos: Vector2 = loser.global_position + Vector2(0.0, -loser.standing_height * 0.5)
		CombatEvents.fatality_impacted.emit(_finish_winner_id, _active_fatality, impact_pos)
		CombatEvents.hitstop_requested.emit(CombatConstants.KO_HITSTOP_FRAMES)
	elif _fatality_frame == impact_frame + 14:
		winner.set_fatality_charge_visual(false)
		winner.set_fatality_pose_stage(0)

	_fatality_frame += 1
	_phase_ticks -= 1
	if _phase_ticks <= 0:
		winner.set_fatality_charge_visual(false)
		winner.set_fatality_pose_stage(0)
		_enter_round_end(_finish_winner_id, true, "FATALITY")


func _enter_round_end(winner_id: int, is_fatality: bool, reason: String) -> void:
	_clear_all_projectiles()
	fighter_p1.set_fatality_charge_visual(false)
	fighter_p2.set_fatality_charge_visual(false)
	fighter_p1.set_fatality_pose_stage(0)
	fighter_p2.set_fatality_pose_stage(0)

	_round_winner_id = winner_id
	_round_is_fatality = is_fatality
	_win_pose_triggered = false

	if winner_id == 1:
		_p1_wins += 1
		_round_is_flawless = (fighter_p1.current_hp == fighter_p1.max_hp)
	elif winner_id == 2:
		_p2_wins += 1
		_round_is_flawless = (fighter_p2.current_hp == fighter_p2.max_hp)
	else:
		_round_is_flawless = false

	# Снимаем затемнение арены к победной стойке даже после фаталити, чтобы победителя было видно.
	_target_dim_alpha = 0.0

	_phase = CombatConstants.MatchPhase.ROUND_END
	_phase_ticks = CombatConstants.ROUND_END_TICKS
	CombatEvents.round_ended.emit(winner_id, _p1_wins, _p2_wins, _round_is_flawless, reason)
	_try_enter_winner_pose()


func _try_enter_winner_pose() -> void:
	if _win_pose_triggered or _round_winner_id == 0:
		return
	var winner: Fighter = _get_fighter(_round_winner_id)
	if winner == null:
		return
	var st: StringName = winner.get_current_state_id()
	if not winner.is_grounded() or st == CombatConstants.STATE_ATTACK or st == CombatConstants.STATE_HITSTUN:
		return
	_win_pose_triggered = true
	winner.force_win()
	CombatEvents.win_pose_started.emit(winner.player_id, winner.fighter_data, winner.global_position)


func _filter_input_for_phase(player_id: int, raw_input: InputFrame) -> InputFrame:
	if _phase == CombatConstants.MatchPhase.FIGHTING:
		return raw_input
	if _phase == CombatConstants.MatchPhase.FINISH_HIM and player_id == _finish_winner_id:
		return raw_input
	return _make_empty_input()


func _make_empty_input() -> InputFrame:
	return InputFrame.new(InputFrame.ButtonFlag.NONE, InputFrame.ButtonFlag.NONE, _current_tick)


func _get_fighter(player_id: int) -> Fighter:
	return fighter_p1 if player_id == 1 else fighter_p2


func _on_projectile_spawn_requested(owner_id: int, move: MoveData, direction: int, spawn_pos: Vector2) -> void:
	if projectile_scene == null:
		push_error("MatchController: невозможно создать снаряд — не назначен Projectile Scene!")
		return

	var instance: Node = projectile_scene.instantiate()
	var projectile: Projectile = instance as Projectile
	if projectile == null:
		push_error("MatchController: корневой узел projectile_base.tscn должен иметь скрипт projectile.gd!")
		instance.queue_free()
		return

	add_child(projectile)
	projectile.setup(owner_id, move, direction, spawn_pos)
	_projectiles.append(projectile)
	_sync_projectile_counts()


func _step_projectiles() -> void:
	for projectile: Projectile in _projectiles:
		if not projectile.is_expired:
			projectile.step()


func _cleanup_expired_projectiles() -> void:
	var removed_any: bool = false
	for i: int in range(_projectiles.size() - 1, -1, -1):
		var projectile: Projectile = _projectiles[i]
		if projectile.is_expired:
			projectile.monitoring = false
			projectile.monitorable = false
			projectile.visible = false
			projectile.queue_free()
			_projectiles.remove_at(i)
			removed_any = true

	if removed_any:
		_sync_projectile_counts()


func _clear_all_projectiles() -> void:
	for projectile: Projectile in _projectiles:
		if projectile != null:
			projectile.monitoring = false
			projectile.monitorable = false
			projectile.visible = false
			projectile.queue_free()
	_projectiles.clear()
	fighter_p1.active_projectile_count = 0
	fighter_p2.active_projectile_count = 0


func _sync_projectile_counts() -> void:
	var p1_count: int = 0
	var p2_count: int = 0
	for projectile: Projectile in _projectiles:
		if projectile.is_expired:
			continue
		if projectile.owner_id == 1:
			p1_count += 1
		else:
			p2_count += 1
	fighter_p1.active_projectile_count = p1_count
	fighter_p2.active_projectile_count = p2_count


func _resolve_combat_hits() -> void:
	_last_hit_on_p1 = null
	_last_hit_on_p2 = null

	_resolve_projectile_clashes()

	var p1_melee_hit: HitInfo = _check_melee_hit(fighter_p1, fighter_p2)
	var p2_melee_hit: HitInfo = _check_melee_hit(fighter_p2, fighter_p1)

	var hit_projectiles: Array[Projectile] = []
	var projectile_hits: Array[HitInfo] = []
	for projectile: Projectile in _projectiles:
		if projectile.is_expired:
			continue
		var defender: Fighter = fighter_p2 if projectile.owner_id == 1 else fighter_p1
		var proj_hit: HitInfo = _check_projectile_hit(projectile, defender)
		if proj_hit != null:
			hit_projectiles.append(projectile)
			projectile_hits.append(proj_hit)

	# Снимаем pre-hit статус для симметричных Counter Hit и определения продолжения комбо.
	var p1_pre_counter: bool = fighter_p1.is_in_counter_window()
	var p2_pre_counter: bool = fighter_p2.is_in_counter_window()
	var p1_pre_combo: bool = fighter_p1.is_in_combo_hitstun()
	var p2_pre_combo: bool = fighter_p2.is_in_combo_hitstun()

	var max_hitstop: int = 0
	if p1_melee_hit != null:
		max_hitstop = maxi(
			max_hitstop,
			_apply_hit(fighter_p1, fighter_p2, p1_melee_hit, true, p2_pre_counter, p2_pre_combo)
		)
	if p2_melee_hit != null:
		max_hitstop = maxi(
			max_hitstop,
			_apply_hit(fighter_p2, fighter_p1, p2_melee_hit, true, p1_pre_counter, p1_pre_combo)
		)

	for i: int in range(projectile_hits.size()):
		var projectile: Projectile = hit_projectiles[i]
		var hit_info: HitInfo = projectile_hits[i]
		var attacker: Fighter = _get_fighter(hit_info.attacker_id)
		var defender: Fighter = _get_fighter(hit_info.defender_id)
		var def_pre_counter: bool = p1_pre_counter if defender.player_id == 1 else p2_pre_counter
		var def_pre_combo: bool = (p1_pre_combo if defender.player_id == 1 else p2_pre_combo) or defender.is_in_combo_hitstun()
		projectile.mark_consumed()
		max_hitstop = maxi(
			max_hitstop,
			_apply_hit(attacker, defender, hit_info, false, def_pre_counter, def_pre_combo)
		)

	if max_hitstop > 0:
		CombatEvents.hitstop_requested.emit(max_hitstop)


func _resolve_projectile_clashes() -> void:
	var count: int = _projectiles.size()
	if count < 2:
		return

	var clashed: Array[bool] = []
	clashed.resize(count)
	clashed.fill(false)

	for i: int in range(count):
		var a: Projectile = _projectiles[i]
		if a.is_expired:
			continue
		var rect_a: Rect2 = a.get_world_rect()
		for j: int in range(i + 1, count):
			var b: Projectile = _projectiles[j]
			if b.is_expired or a.owner_id == b.owner_id:
				continue
			var rect_b: Rect2 = b.get_world_rect()
			if rect_a.intersects(rect_b):
				var a_super: bool = a.move != null and a.move.is_super_move
				var b_super: bool = b.move != null and b.move.is_super_move
				if a_super and not b_super:
					clashed[j] = true
				elif b_super and not a_super:
					clashed[i] = true
				else:
					clashed[i] = true
					clashed[j] = true
				CombatEvents.projectiles_clashed.emit(rect_a.intersection(rect_b).get_center())

	for i: int in range(count):
		if clashed[i]:
			_projectiles[i].mark_consumed()


func _check_melee_hit(attacker: Fighter, defender: Fighter) -> HitInfo:
	if not attacker.hitbox.can_hit() or not defender.can_be_hit():
		return null

	var move: MoveData = attacker.hitbox.active_move
	if _is_high_whiff_over_crouch(move, defender):
		return null

	var hit_rect: Rect2 = attacker.hitbox.get_world_rect()
	var hurt_rect: Rect2 = defender.hurtbox.get_world_rect()
	if not hit_rect.intersects(hurt_rect):
		return null

	return _build_hit_info(attacker.player_id, defender.player_id, move, attacker.facing_dir, hit_rect, hurt_rect)


func _check_projectile_hit(projectile: Projectile, defender: Fighter) -> HitInfo:
	if projectile.move == null or not defender.can_be_hit():
		return null

	if _is_high_whiff_over_crouch(projectile.move, defender):
		return null

	var hit_rect: Rect2 = projectile.get_world_rect()
	var hurt_rect: Rect2 = defender.hurtbox.get_world_rect()
	if not hit_rect.intersects(hurt_rect):
		return null

	return _build_hit_info(
		projectile.owner_id,
		defender.player_id,
		projectile.move,
		projectile.direction,
		hit_rect,
		hurt_rect
	)


func _is_high_whiff_over_crouch(move: MoveData, defender: Fighter) -> bool:
	return move.hit_level == MoveData.HitLevel.HIGH and defender.is_crouching() and not defender.is_blocking()


func _build_hit_info(
	attacker_id: int,
	defender_id: int,
	move: MoveData,
	attack_dir: int,
	hit_rect: Rect2,
	hurt_rect: Rect2
) -> HitInfo:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = attacker_id
	info.defender_id = defender_id
	info.move = move
	info.attack_dir = attack_dir
	info.contact_point = hit_rect.intersection(hurt_rect).get_center()
	return info


func _apply_hit(
	attacker: Fighter,
	defender: Fighter,
	hit_info: HitInfo,
	is_melee: bool,
	defender_pre_counter: bool,
	defender_pre_combo: bool
) -> int:
	if is_melee:
		attacker.hitbox.mark_hit()

	var defender_was_dizzy: bool = (defender.get_current_state_id() == CombatConstants.STATE_DIZZY)
	var defender_was_in_corner: bool = _is_pinned_to_corner(defender, hit_info.attack_dir)
	var will_be_blocked: bool = defender.will_block_hit(hit_info.move.hit_level)
	var stale_pct: int = 100
	if not will_be_blocked:
		stale_pct = attacker.register_landed_move_and_get_stale_pct(hit_info.move.move_id)
		hit_info.is_counter = defender_pre_counter

	var hitstop: int = defender.receive_hit(hit_info, stale_pct, defender_pre_combo)

	if _phase == CombatConstants.MatchPhase.FIGHTING:
		if hit_info.was_blocked:
			if not hit_info.move.is_super_move:
				attacker.add_super_meter(CombatConstants.SUPER_GAIN_ON_BLOCK_ATTACKER)
			defender.add_super_meter(CombatConstants.SUPER_GAIN_ON_BLOCK_DEFENDER)
		else:
			if not hit_info.move.is_super_move:
				attacker.add_super_meter(CombatConstants.SUPER_GAIN_ON_HIT_ATTACKER)
			defender.add_super_meter(CombatConstants.SUPER_GAIN_ON_HIT_DEFENDER)

	if not hit_info.was_blocked and _phase == CombatConstants.MatchPhase.FIGHTING and not _first_attack_awarded:
		_first_attack_awarded = true
		hit_info.is_first_attack = true

	if defender.player_id == 1:
		_last_hit_on_p1 = hit_info
	else:
		_last_hit_on_p2 = hit_info

	if _phase == CombatConstants.MatchPhase.FINISH_HIM and defender_was_dizzy:
		_dizzy_finishing_hit = hit_info

	if is_melee and defender_was_in_corner:
		var pushback: float = (
			hit_info.move.block_pushback_x
			if hit_info.was_blocked
			else hit_info.move.pushback_x
		)
		attacker.apply_corner_recoil(-float(hit_info.attack_dir) * pushback)

	if hit_info.was_blocked:
		CombatEvents.hit_blocked.emit(hit_info)
	else:
		CombatEvents.hit_landed.emit(hit_info)

	return hitstop


func _emit_finish_him_status() -> void:
	if CombatEvents.is_resimulating or _phase != CombatConstants.MatchPhase.FINISH_HIM:
		return
	var winner: Fighter = _get_fighter(_finish_winner_id)
	var loser: Fighter = _get_fighter(2 if _finish_winner_id == 1 else 1)
	if winner == null or loser == null:
		return
	var dist: float = absf(loser.global_position.x - winner.global_position.x)
	var fat: FatalityData = winner.get_primary_fatality()
	var in_range: bool = fat != null and fat.is_in_range(dist)
	var range_text: String = Loc.tr_pair("NO FATALITY", "НЕТ ФАТАЛИТИ")
	if fat != null:
		if in_range:
			range_text = Loc.tr_pair("IN RANGE [OK]  —  ENTER FATALITY!", "В ЗОНЕ [OK]  —  ВВОДИТЕ ФАТАЛИТИ!")
		elif dist > fat.max_distance:
			range_text = Loc.tr_pair("STEP CLOSER  >>>  (%d px)", "ПОДОЙДИТЕ БЛИЖЕ  >>>  (%d пкс)") % int(round(dist - fat.max_distance))
		else:
			range_text = Loc.tr_pair("STEP BACK  <<<", "ОТОЙДИТЕ НАЗАД  <<<")
	CombatEvents.finish_him_status_updated.emit(
		_finish_winner_id,
		_phase_ticks,
		CombatConstants.FINISH_HIM_TICKS,
		in_range,
		range_text,
		fat,
		winner.facing_dir
	)


func _is_pinned_to_corner(fighter: Fighter, push_dir: int) -> bool:
	var half_w: float = fighter.get_half_width()
	if push_dir > 0:
		return fighter.global_position.x >= (CombatConstants.ARENA_RIGHT - half_w - CombatConstants.CORNER_EPSILON)
	return fighter.global_position.x <= (CombatConstants.ARENA_LEFT + half_w + CombatConstants.CORNER_EPSILON)


func _step_training_refill(fighter: Fighter, idle_ticks: int) -> int:
	var needs_hp: bool = fighter.current_hp < fighter.max_hp
	var needs_meter: bool = fighter.super_meter < CombatConstants.MAX_SUPER_METER
	if not needs_hp and not needs_meter:
		return 0
	var state_id: StringName = fighter.get_current_state_id()
	var is_neutral: bool = (
		state_id == CombatConstants.STATE_IDLE
		or state_id == CombatConstants.STATE_WALK
		or state_id == CombatConstants.STATE_CROUCH
	)
	if not is_neutral:
		return 0
	var next_ticks: int = idle_ticks + 1
	if next_ticks >= TRAINING_REFILL_IDLE_TICKS:
		if needs_hp:
			fighter.restore_full_hp()
		if needs_meter:
			fighter.restore_full_super_meter()
		return 0
	return next_ticks


func _on_hitstop_requested(frames: int) -> void:
	_hitstop_frames = maxi(_hitstop_frames, frames)


func _on_super_activated(_player_id: int, _move: MoveData, _origin_pos: Vector2) -> void:
	_super_flash_ticks = CombatConstants.SUPER_FLASH_HITSTOP_FRAMES


func _resolve_pushboxes() -> void:
	var rect_1: Rect2 = fighter_p1.get_pushbox_world_rect()
	var rect_2: Rect2 = fighter_p2.get_pushbox_world_rect()

	if rect_1.intersects(rect_2):
		var left_fighter: Fighter
		var right_fighter: Fighter
		var diff_x: float = fighter_p2.global_position.x - fighter_p1.global_position.x

		if diff_x > 0.001:
			left_fighter = fighter_p1
			right_fighter = fighter_p2
		elif diff_x < -0.001:
			left_fighter = fighter_p2
			right_fighter = fighter_p1
		elif fighter_p1.facing_dir >= 0:
			left_fighter = fighter_p1
			right_fighter = fighter_p2
		else:
			left_fighter = fighter_p2
			right_fighter = fighter_p1

		var min_dist: float = (rect_1.size.x + rect_2.size.x) * 0.5
		var overlap: float = min_dist - (right_fighter.global_position.x - left_fighter.global_position.x)
		if overlap > 0.0:
			var half_push: float = overlap * 0.5
			left_fighter.global_position.x -= half_push
			right_fighter.global_position.x += half_push

	_clamp_fighter_to_arena(fighter_p1)
	_clamp_fighter_to_arena(fighter_p2)

	rect_1 = fighter_p1.get_pushbox_world_rect()
	rect_2 = fighter_p2.get_pushbox_world_rect()
	if rect_1.intersects(rect_2):
		var min_dist_after: float = (rect_1.size.x + rect_2.size.x) * 0.5
		var left_f: Fighter = fighter_p1 if fighter_p1.global_position.x <= fighter_p2.global_position.x else fighter_p2
		var right_f: Fighter = fighter_p2 if left_f == fighter_p1 else fighter_p1
		var overlap_after: float = min_dist_after - (right_f.global_position.x - left_f.global_position.x)
		if overlap_after > 0.0:
			var left_limit: float = CombatConstants.ARENA_LEFT + left_f.get_half_width()
			var right_limit: float = CombatConstants.ARENA_RIGHT - right_f.get_half_width()
			if is_equal_approx(left_f.global_position.x, left_limit):
				right_f.global_position.x = minf(right_f.global_position.x + overlap_after, right_limit)
			elif is_equal_approx(right_f.global_position.x, right_limit):
				left_f.global_position.x = maxf(left_f.global_position.x - overlap_after, left_limit)


func _clamp_fighter_to_arena(fighter: Fighter) -> void:
	var half_width: float = fighter.get_half_width()
	fighter.global_position.x = clampf(
		fighter.global_position.x,
		CombatConstants.ARENA_LEFT + half_width,
		CombatConstants.ARENA_RIGHT - half_width
	)


func _update_auto_facing() -> void:
	var diff_x: float = fighter_p2.global_position.x - fighter_p1.global_position.x
	if absf(diff_x) < 0.001:
		return

	var p1_desired: int = 1 if diff_x > 0.0 else -1
	var p2_desired: int = -p1_desired

	if fighter_p1.allows_auto_facing():
		fighter_p1.set_facing(p1_desired)
	if fighter_p2.allows_auto_facing():
		fighter_p2.set_facing(p2_desired)


func _update_debug(p1_input: InputFrame, p2_input: InputFrame) -> void:
	if CombatEvents.is_resimulating:
		return
	if debug_overlay != null and debug_overlay.visible:
		debug_overlay.update_info(
			_current_tick,
			_hitstop_frames,
			_phase,
			fighter_p1,
			p1_input,
			fighter_p2,
			p2_input,
			compute_state_hash()
		)


## --- Сериализация состояния (Rollback Netcode & Save States) ---

func save_state() -> Dictionary:
	var proj_states: Array[Dictionary] = []
	for proj: Projectile in _projectiles:
		if proj != null and not proj.is_expired:
			proj_states.append(proj.save_state())

	var state: Dictionary = {
		"current_tick": _current_tick,
		"hitstop_frames": _hitstop_frames,
		"phase": int(_phase),
		"phase_ticks": _phase_ticks,
		"round_number": _round_number,
		"p1_wins": _p1_wins,
		"p2_wins": _p2_wins,
		"round_timer_ticks": _round_timer_ticks,
		"last_announced_second": _last_announced_second,
		"finish_winner_id": _finish_winner_id,
		"round_winner_id": _round_winner_id,
		"round_is_fatality": _round_is_fatality,
		"round_is_flawless": _round_is_flawless,
		"win_pose_triggered": _win_pose_triggered,
		"first_attack_awarded": _first_attack_awarded,
		"active_fatality": _active_fatality,
		"fatality_frame": _fatality_frame,
		"p1_training_idle_ticks": _p1_training_idle_ticks,
		"p2_training_idle_ticks": _p2_training_idle_ticks,
		"last_hit_on_p1": _last_hit_on_p1.save_state() if _last_hit_on_p1 != null else null,
		"last_hit_on_p2": _last_hit_on_p2.save_state() if _last_hit_on_p2 != null else null,
		"dizzy_finishing_hit": _dizzy_finishing_hit.save_state() if _dizzy_finishing_hit != null else null,
		"target_dim_alpha": _target_dim_alpha,
		"super_flash_ticks": _super_flash_ticks,
		"p1": fighter_p1.save_state(),
		"p2": fighter_p2.save_state(),
		"projectiles": proj_states,
	}
	if _p2_ai_provider != null:
		state["ai_p2"] = _p2_ai_provider.save_state()
	return state


func load_state(state: Dictionary) -> void:
	_current_tick = int(state["current_tick"])
	_hitstop_frames = int(state["hitstop_frames"])
	_phase = int(state["phase"]) as CombatConstants.MatchPhase
	_phase_ticks = int(state["phase_ticks"])
	_round_number = int(state["round_number"])
	_p1_wins = int(state["p1_wins"])
	_p2_wins = int(state["p2_wins"])
	_round_timer_ticks = int(state["round_timer_ticks"])
	_last_announced_second = int(state["last_announced_second"])
	_finish_winner_id = int(state["finish_winner_id"])
	_round_winner_id = int(state["round_winner_id"])
	_round_is_fatality = bool(state["round_is_fatality"])
	_round_is_flawless = bool(state["round_is_flawless"])
	_win_pose_triggered = bool(state.get("win_pose_triggered", false))
	_first_attack_awarded = bool(state.get("first_attack_awarded", false))
	_active_fatality = state["active_fatality"] as FatalityData
	_fatality_frame = int(state["fatality_frame"])
	_p1_training_idle_ticks = int(state["p1_training_idle_ticks"])
	_p2_training_idle_ticks = int(state["p2_training_idle_ticks"])
	_last_hit_on_p1 = HitInfo.from_state(state["last_hit_on_p1"])
	_last_hit_on_p2 = HitInfo.from_state(state["last_hit_on_p2"])
	_dizzy_finishing_hit = HitInfo.from_state(state["dizzy_finishing_hit"])
	_target_dim_alpha = float(state["target_dim_alpha"])
	_super_flash_ticks = int(state.get("super_flash_ticks", 0))

	fighter_p1.load_state(state["p1"] as Dictionary)
	fighter_p2.load_state(state["p2"] as Dictionary)

	var saved_projs: Array = state["projectiles"] as Array
	var desired_count: int = saved_projs.size()
	while _projectiles.size() > desired_count:
		var extra: Projectile = _projectiles.pop_back()
		if extra != null:
			extra.monitoring = false
			extra.monitorable = false
			extra.visible = false
			extra.queue_free()

	while _projectiles.size() < desired_count:
		if projectile_scene == null:
			break
		var inst: Projectile = projectile_scene.instantiate() as Projectile
		if inst == null:
			break
		add_child(inst)
		_projectiles.append(inst)

	for i: int in range(mini(_projectiles.size(), desired_count)):
		var proj: Projectile = _projectiles[i]
		proj.visible = true
		proj.load_state(saved_projs[i] as Dictionary)

	_sync_projectile_counts()

	if _p2_ai_provider != null and state.has("ai_p2"):
		_p2_ai_provider.load_state(state["ai_p2"] as Dictionary)


## Вычисляет 64-битный детерминированный хэш мира (FNV-1a) для сверки реплеев и обнаружения десинка в сети.
func compute_state_hash() -> int:
	var h: int = 1469598103934665603
	h = ((h * 1099511628211) ^ _current_tick) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ _hitstop_frames) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ int(_phase)) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ _phase_ticks) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ _round_number) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ ((_p1_wins << 4) | _p2_wins)) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ _round_timer_ticks) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ _finish_winner_id) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ _fatality_frame) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ ((1 if _first_attack_awarded else 0) | (2 if _win_pose_triggered else 0))) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ fighter_p1.compute_hash()) & 0x7FFFFFFFFFFFFFFF
	h = ((h * 1099511628211) ^ fighter_p2.compute_hash()) & 0x7FFFFFFFFFFFFFFF

	for proj: Projectile in _projectiles:
		if proj == null or proj.is_expired:
			continue
		var px: int = int(round(proj.global_position.x * 10000.0))
		var py: int = int(round(proj.global_position.y * 10000.0))
		var p_mix: int = (proj.owner_id << 24) ^ (proj.direction << 16) ^ proj.lifetime_ticks
		h = ((h * 1099511628211) ^ px) & 0x7FFFFFFFFFFFFFFF
		h = ((h * 1099511628211) ^ py) & 0x7FFFFFFFFFFFFFFF
		h = ((h * 1099511628211) ^ p_mix) & 0x7FFFFFFFFFFFFFFF

	return h


## Чистая стартовая позиция для фонового автотеста детерминизма (решающий 3-й раунд 1:1).
func prepare_determinism_test_arena() -> void:
	_clear_all_projectiles()
	_current_tick = 0
	_hitstop_frames = 0
	_round_number = 3
	_p1_wins = 1
	_p2_wins = 1
	_round_timer_ticks = CombatConstants.ROUND_DURATION_TICKS
	_last_announced_second = CombatConstants.ROUND_DURATION_SECONDS
	_finish_winner_id = 0
	_round_winner_id = 0
	_round_is_fatality = false
	_round_is_flawless = false
	_win_pose_triggered = false
	_first_attack_awarded = false
	_active_fatality = null
	_fatality_frame = 0
	_last_hit_on_p1 = null
	_last_hit_on_p2 = null
	_dizzy_finishing_hit = null
	_target_dim_alpha = 0.0
	_super_flash_ticks = 0
	_p1_training_idle_ticks = 0
	_p2_training_idle_ticks = 0
	_phase = CombatConstants.MatchPhase.FIGHTING
	_phase_ticks = 0

	fighter_p1.reset_for_round(CombatConstants.P1_START_POS, 1)
	fighter_p2.reset_for_round(CombatConstants.P2_START_POS, -1)
	fighter_p1.super_meter = 880
	fighter_p2.super_meter = 880
	_resolve_pushboxes()
	_update_auto_facing()


func sync_hud_state() -> void:
	if CombatEvents.is_resimulating:
		return
	CombatEvents.fighters_assigned.emit(fighter_p1.fighter_data, fighter_p2.fighter_data)
	CombatEvents.fighter_health_changed.emit(1, fighter_p1.current_hp, fighter_p1.max_hp)
	CombatEvents.fighter_health_changed.emit(2, fighter_p2.current_hp, fighter_p2.max_hp)
	CombatEvents.fighter_meter_changed.emit(1, fighter_p1.super_meter, CombatConstants.MAX_SUPER_METER)
	CombatEvents.fighter_meter_changed.emit(2, fighter_p2.super_meter, CombatConstants.MAX_SUPER_METER)
	CombatEvents.round_timer_updated.emit(-1 if _session.is_training() else _last_announced_second)
	CombatEvents.round_pips_synced.emit(_p1_wins, _p2_wins, _phase == CombatConstants.MatchPhase.MATCH_END)


func save_manual_snapshot() -> void:
	_manual_save_slot = save_state()
	var h: int = compute_state_hash() & 0xFFFFFFFF
	CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
	CombatEvents.status_toast_requested.emit(
		Loc.tr_pair("STATE SAVED  •  TICK %d  (0x%08X)", "СНИМОК СОХРАНЁН  •  ТИК %d  (0x%08X)") % [_current_tick, h], ""
	)


func load_manual_snapshot() -> void:
	if _manual_save_slot.is_empty():
		CombatEvents.ui_sfx_requested.emit(&"ui_back")
		CombatEvents.status_toast_requested.emit(
			Loc.tr_pair("NO SAVED STATE  (PRESS [1] FIRST)", "НЕТ СНИМКА  (СНАЧАЛА НАЖМИТЕ [1])"), ""
		)
		return
	load_state(_manual_save_slot)
	sync_hud_state()
	var h: int = compute_state_hash() & 0xFFFFFFFF
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	CombatEvents.status_toast_requested.emit(
		Loc.tr_pair("STATE LOADED  •  TICK %d  (0x%08X)", "СНИМОК ЗАГРУЖЕН  •  ТИК %d  (0x%08X)") % [_current_tick, h], ""
	)


func run_determinism_test() -> void:
	var report: Dictionary = DeterminismVerifier.run_suite(self)
	var passed: bool = bool(report["passed"])
	if passed:
		CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
		var msg: String = Loc.tr_pair(
			"ROLLBACK TEST PASS [OK]  •  %dt  •  %d RB  •  0x%08X  (%.1f ms)",
			"РОЛЛБЕК-ТЕСТ [OK]  •  %dт  •  %d откатов  •  0x%08X  (%.1f мс)"
		) % [
			int(report["ticks"]),
			int(report["rollbacks"]),
			int(report["final_hash"]) & 0xFFFFFFFF,
			float(report["elapsed_ms"]),
		]
		CombatEvents.status_toast_requested.emit(msg, "")
	else:
		CombatEvents.ui_sfx_requested.emit(&"ui_back")
		CombatEvents.status_toast_requested.emit(
			Loc.tr_pair("ROLLBACK TEST FAIL [X]  •  ", "ОШИБКА РОЛЛБЕК-ТЕСТА [X]  •  ") + String(report["error"]), ""
		)
