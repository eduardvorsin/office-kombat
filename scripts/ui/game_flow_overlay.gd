class_name GameFlowOverlay
extends CanvasLayer
## Главный UI-роутер игры (вешается на одну ноду CanvasLayer "GameFlowOverlay" в TestArena).
##
## Связывает в единый поток без перезагрузки сцены:
##   MAIN_MENU -> CHARACTER_SELECT -> STAGE_SELECT -> VS_SCREEN -> IN_MATCH <-> PAUSED (Move List)
##   IN_MATCH -> (матч окончен) -> WINNER -> Rematch / Character Select / Main Menu
##   MAIN_MENU -> ONLINE_LOBBY -> VS_SCREEN -> IN_MATCH (онлайн, без заморозки дерева)
##   MAIN_MENU <-> SETTINGS,  PAUSED <-> SETTINGS (Шаг 11.1: громкость, окно, геймпады)
##
## Важная деталь Godot: process_mode = PROCESS_MODE_ALWAYS позволяет этому слою и его меню
## продолжать обрабатывать ввод, когда весь игровой мир заморожен через get_tree().paused = true!
## В онлайне паузы НЕТ (соперник продолжает играть) — меню открывается поверх живого боя,
## а наш ввод просто «глушится» (set_local_input_muted).

enum ScreenState {
	MAIN_MENU,
	CHARACTER_SELECT,
	STAGE_SELECT,
	ONLINE_LOBBY,
	STANDALONE_MOVELIST,
	VS_SCREEN,
	IN_MATCH,
	PAUSED,
	WINNER,
	SETTINGS,
}

## Пауза между концом матча и экраном победителя: даем досмотреть победную стойку и наезд камеры.
const WINNER_SCREEN_DELAY_SEC: float = 2.4

@export var match_controller: MatchController
@export var battle_hud: BattleHUD

var _state: ScreenState = ScreenState.MAIN_MENU
var _selected_mode: GameSession.GameMode = GameSession.GameMode.VERSUS_CPU

var _main_menu: MainMenuPanel
var _char_select: CharacterSelectPanel
var _stage_select: StageSelectPanel
var _lobby: OnlineLobbyPanel
var _pause_menu: PauseMenuPanel
var _vs_screen: VsScreenPanel
var _winner_screen: WinnerScreenPanel
var _settings: SettingsPanel
var _transport: ENetTransport
var _music: MusicManager
var _pad_bridge: GamepadMenuBridge

# Сессия ждет окончания VS-заставки, прежде чем MatchController запустит бой.
var _pending_session: GameSession = null
var _pending_is_online: bool = false
# Отложенный показ экрана победителя (секунды; < 0 — ничего не ждем).
var _winner_delay: float = -1.0
var _winner_id: int = 0
var _winner_is_fatality: bool = false
var _winner_is_flawless: bool = false
var _is_quitting: bool = false
# SETTINGS открыт из паузы (вернемся в паузу) или из главного меню (вернемся в меню).
var _settings_from_pause: bool = false


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS

	# Автоматически находим MatchController и BattleHUD по соседству в TestArena,
	# даже если забыть назначить их в Инспекторе.
	if match_controller == null and get_parent() is MatchController:
		match_controller = get_parent() as MatchController
	if battle_hud == null and get_parent() != null:
		battle_hud = get_parent().get_node_or_null("BattleHUD") as BattleHUD
	if battle_hud != null:
		# Кнопки после матча теперь живут на экране победителя.
		battle_hud.show_post_match_buttons = false

	# Сетевой транспорт живет здесь, потому что нужен и в лобби (вне боя), и в самом матче.
	_transport = ENetTransport.new()
	_transport.name = "ENetTransport"
	add_child(_transport)
	_transport.peer_left.connect(_on_transport_peer_left)

	# Музыка живет здесь же: роутер знает, какой экран открыт, а PROCESS_MODE_ALWAYS
	# этого слоя не дает ей замолкнуть, когда дерево сцены поставлено на паузу.
	_music = MusicManager.new()
	_music.name = "MusicManager"
	add_child(_music)

	# Сохраненные настройки (Шаг 11.1): громкость шин, размер окна, привязки геймпадов. Шина Music
	# уже создана MusicManager'ом выше, шину SFX GameSettings создаст сам, если AudioManager еще не успел.
	GameSettings.apply_all(get_window())

	# Геймпад в меню: переводит крестовину / A / B / START в клавиши, которые уже понимают все экраны.
	_pad_bridge = GamepadMenuBridge.new()
	_pad_bridge.name = "GamepadMenuBridge"
	add_child(_pad_bridge)

	_main_menu = MainMenuPanel.new()
	add_child(_main_menu)
	_main_menu.mode_selected.connect(_on_mode_selected)
	_main_menu.move_list_requested.connect(_on_standalone_movelist_requested)
	_main_menu.settings_requested.connect(_on_settings_requested.bind(false))
	_main_menu.quit_requested.connect(_on_quit_requested)

	_char_select = CharacterSelectPanel.new()
	_char_select.visible = false
	add_child(_char_select)
	_char_select.selection_confirmed.connect(_on_selection_confirmed)
	_char_select.back_requested.connect(show_main_menu)

	_stage_select = StageSelectPanel.new()
	_stage_select.visible = false
	add_child(_stage_select)
	_stage_select.stage_confirmed.connect(_on_stage_confirmed)
	_stage_select.back_requested.connect(_on_stage_back_requested)

	_lobby = OnlineLobbyPanel.new()
	_lobby.visible = false
	add_child(_lobby)
	_lobby.setup(_transport)
	_lobby.back_requested.connect(show_main_menu)
	_lobby.match_ready.connect(_on_online_match_ready)

	_pause_menu = PauseMenuPanel.new()
	_pause_menu.visible = false
	add_child(_pause_menu)
	_pause_menu.resume_requested.connect(_on_resume_requested)
	_pause_menu.rematch_requested.connect(_on_pause_rematch_requested)
	_pause_menu.character_select_requested.connect(_on_character_select_requested)
	_pause_menu.main_menu_requested.connect(show_main_menu)
	_pause_menu.settings_requested.connect(_on_settings_requested.bind(true))

	_vs_screen = VsScreenPanel.new()
	_vs_screen.visible = false
	add_child(_vs_screen)
	_vs_screen.finished.connect(_on_vs_finished)

	_winner_screen = WinnerScreenPanel.new()
	_winner_screen.visible = false
	add_child(_winner_screen)

	_settings = SettingsPanel.new()
	_settings.visible = false
	add_child(_settings)
	_settings.back_requested.connect(_on_settings_back)
	# Геймпад подключили / выдернули, пока открыт SETTINGS, — обновляем статус PAD 1 / PAD 2 и подписи кнопок.
	_pad_bridge.pads_changed.connect(func() -> void:
		if _settings.visible:
			_settings.refresh()
	)

	CombatEvents.character_select_requested.connect(_on_character_select_requested)
	CombatEvents.main_menu_requested.connect(show_main_menu)
	CombatEvents.match_ended.connect(_on_match_ended)
	CombatEvents.match_started.connect(_on_match_started)

	# Дожидаемся конца первого кадра инициализации родителя (TestArena._ready), чтобы ростер был загружен.
	get_tree().set_auto_accept_quit(false)
	call_deferred("show_main_menu")


func _process(delta: float) -> void:
	_sync_pad_bridge()
	if _winner_delay < 0.0:
		return
	_winner_delay -= delta
	if _winner_delay < 0.0:
		_show_winner_screen()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo:
		return
	var toggle_fs: bool = (
		key.physical_keycode == KEY_F11
		or (key.physical_keycode == KEY_ENTER and key.alt_pressed)
	)
	if toggle_fs:
		GameSettings.toggle_fullscreen(get_window())
		CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
		if _settings.visible:
			_settings.refresh()
		get_viewport().set_input_as_handled()
	elif key.physical_keycode == KEY_F9:
		var muted: bool = _music.toggle_mute()
		CombatEvents.status_toast_requested.emit(
			Loc.tr_pair("MUSIC: OFF", "МУЗЫКА: ВЫКЛ") if muted else Loc.tr_pair("MUSIC: ON", "МУЗЫКА: ВКЛ"),
			""
		)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _state != ScreenState.IN_MATCH:
		return
	if not (event is InputEventKey):
		return

	var key: InputEventKey = event as InputEventKey
	if key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		_open_pause()
		get_viewport().set_input_as_handled()


func show_main_menu() -> void:
	_shutdown_online()
	_set_paused(false)
	_state = ScreenState.MAIN_MENU
	_cancel_pending_flow()
	if match_controller != null:
		match_controller.set_match_active(false)
	if battle_hud != null:
		battle_hud.visible = false
	_hide_all_panels()
	_main_menu.open_menu()
	_music.play(MusicManager.MENU_THEME, 1.0)


func _on_mode_selected(mode: GameSession.GameMode) -> void:
	_selected_mode = mode
	if mode == GameSession.GameMode.ONLINE_VERSUS:
		_open_lobby("")
	else:
		_open_character_select()


func _on_character_select_requested() -> void:
	_set_paused(false)
	if _is_online_match():
		_return_to_lobby(Loc.tr_pair("YOU LEFT THE MATCH", "ВЫ ВЫШЛИ ИЗ МАТЧА"))
		return
	_open_character_select()


func _open_character_select() -> void:
	_set_paused(false)
	_state = ScreenState.CHARACTER_SELECT
	_cancel_pending_flow()
	if match_controller != null:
		match_controller.set_match_active(false)
	if battle_hud != null:
		battle_hud.visible = false
	_hide_all_panels()
	var roster: Array[FighterData] = match_controller.get_roster() if match_controller != null else []
	_char_select.open_select(roster, _selected_mode)
	_music.play(MusicManager.MENU_THEME, 1.0)


func _open_lobby(status_text: String) -> void:
	_set_paused(false)
	_state = ScreenState.ONLINE_LOBBY
	_cancel_pending_flow()
	if match_controller != null:
		match_controller.set_match_active(false)
	if battle_hud != null:
		battle_hud.visible = false
	_hide_all_panels()
	var roster: Array[FighterData] = match_controller.get_roster() if match_controller != null else []
	var stages: Array[StageData] = match_controller.get_stages() if match_controller != null else []
	_lobby.open_lobby(roster, stages, status_text)
	_music.play(MusicManager.MENU_THEME, 1.0)


## SETTINGS из главного меню или из паузы. В локальной паузе дерево заморожено, но этот слой
## (PROCESS_MODE_ALWAYS) и его панели работают; в онлайне бой идет дальше, а наш ввод заглушен паузой.
func _on_settings_requested(from_pause: bool) -> void:
	_settings_from_pause = from_pause
	_state = ScreenState.SETTINGS
	if from_pause:
		_pause_menu.visible = false
		# Громкость музыки подбирают на слух — снимаем «приглушение» паузы, пока открыты настройки.
		_music.set_muffled(false)
	else:
		_hide_all_panels()
	_settings.open_settings()


func _on_settings_back() -> void:
	_settings.visible = false
	if _settings_from_pause:
		_settings_from_pause = false
		_state = ScreenState.PAUSED
		_music.set_muffled(true)
		_pause_menu.visible = true
	else:
		show_main_menu()


func _on_standalone_movelist_requested() -> void:
	_set_paused(false)
	_state = ScreenState.STANDALONE_MOVELIST
	_hide_all_panels()
	var roster: Array[FighterData] = match_controller.get_roster() if match_controller != null else []
	_pause_menu.open_standalone_roster(roster)


func _on_selection_confirmed(session: GameSession) -> void:
	_set_paused(false)
	_pending_session = session
	_state = ScreenState.STAGE_SELECT
	_hide_all_panels()
	var stages: Array[StageData] = match_controller.get_stages() if match_controller != null else []
	_stage_select.open_select(stages, session.get_mode_title())


## Арена выбрана — дальше VS-заставка (в тренировке заставка не нужна — сразу в бой, как в KOF).
func _on_stage_confirmed(stage: StageData) -> void:
	if _state != ScreenState.STAGE_SELECT or _pending_session == null:
		return
	var session: GameSession = _pending_session
	session.stage = stage
	_hide_all_panels()
	if session.is_training():
		_pending_session = null
		_start_match(session, false)
	else:
		_play_vs_screen(session, false)


func _on_stage_back_requested() -> void:
	_open_character_select()


func _on_online_match_ready(session: GameSession) -> void:
	_set_paused(false)
	_hide_all_panels()
	_play_vs_screen(session, true)


## VS-заставка ДО старта матча. В онлайне ее нельзя пропустить: оба клиента ждут одинаковые 2.8 сек,
## поэтому взаимный сдвиг старта (как и раньше, ~половина пинга) не меняется. Входящие пакеты
## соперника за это время копит ENetTransport — RollbackNetManager заберет их на первом тике.
func _play_vs_screen(session: GameSession, is_online: bool) -> void:
	_state = ScreenState.VS_SCREEN
	_pending_session = session
	_pending_is_online = is_online
	if battle_hud != null:
		battle_hud.visible = false
	# Боевая тема (своя у арены, если есть) стартует вместе с заставкой: удар «VS» ложится уже на музыку.
	_music.set_battle_track(session.stage.music_track if session.stage != null else &"")
	_music.play(_music.get_battle_track(), 0.35)
	var tags: PackedStringArray = _side_tags(session)
	_vs_screen.open_vs(session.p1_fighter, session.p2_fighter, tags[0], tags[1], _vs_subtitle(session), not is_online)


func _on_vs_finished() -> void:
	if _state != ScreenState.VS_SCREEN or _pending_session == null:
		return
	var session: GameSession = _pending_session
	_pending_session = null
	_start_match(session, _pending_is_online)


func _start_match(session: GameSession, is_online: bool) -> void:
	_state = ScreenState.IN_MATCH
	_music.set_battle_track(session.stage.music_track if session.stage != null else &"")
	if battle_hud != null:
		battle_hud.visible = true
	if match_controller == null:
		return
	if is_online:
		match_controller.start_online_session(session, _transport)
	else:
		match_controller.start_session(session)


func _on_match_ended(winner_id: int, is_fatality: bool, is_flawless: bool) -> void:
	if CombatEvents.is_resimulating:
		return
	if not _is_match_screen():
		return
	# В онлайне после отката match_ended может прийти повторно — экран показываем один раз.
	if _winner_delay >= 0.0 or _winner_screen.visible:
		return
	_winner_id = winner_id
	_winner_is_fatality = is_fatality
	_winner_is_flawless = is_flawless
	_winner_delay = WINNER_SCREEN_DELAY_SEC


func _show_winner_screen() -> void:
	if match_controller == null:
		return
	if _is_match_screen() and _state != ScreenState.IN_MATCH:
		_on_resume_requested()
	if _state != ScreenState.IN_MATCH:
		return
	_state = ScreenState.WINNER
	var session: GameSession = match_controller.get_current_session()
	_winner_screen.open_winner(
		_winner_id,
		match_controller.fighter_p1.fighter_data,
		match_controller.fighter_p2.fighter_data,
		_side_tags(session),
		match_controller.get_match_score(),
		_winner_is_fatality,
		_winner_is_flawless,
		_is_online_match()
	)


## Реванш (локальный или подтвержденный обоими онлайн-игроками) начинается с match_started —
## прячем экран победителя и возвращаемся в бой.
func _on_match_started(_p1_name: String, _p2_name: String, _p1_portrait: Texture2D, _p2_portrait: Texture2D) -> void:
	if CombatEvents.is_resimulating:
		return
	_winner_delay = -1.0
	if _state == ScreenState.WINNER:
		_winner_screen.visible = false
		_state = ScreenState.IN_MATCH


func _on_transport_peer_left(reason: String) -> void:
	# Пока открыт экран лобби, отключение обрабатывает само лобби.
	if _is_match_screen() or _state == ScreenState.VS_SCREEN or _state == ScreenState.WINNER:
		_return_to_lobby(reason)


func _return_to_lobby(reason: String) -> void:
	_shutdown_online()
	_open_lobby(reason)


func _shutdown_online() -> void:
	if match_controller != null and match_controller.is_online_active():
		match_controller.end_online_session()
	if _transport != null and _transport.is_active():
		_transport.close()
		get_window().title = String(ProjectSettings.get_setting("application/config/name", "Office Kombat"))


func _is_online_match() -> bool:
	return match_controller != null and match_controller.is_online_active()


## Идет матч: бой, пауза или SETTINGS, открытые из паузы.
func _is_match_screen() -> bool:
	return (
		_state == ScreenState.IN_MATCH
		or _state == ScreenState.PAUSED
		or (_state == ScreenState.SETTINGS and _settings_from_pause)
	)


func _open_pause() -> void:
	if match_controller == null:
		return
	_state = ScreenState.PAUSED
	_music.set_muffled(true)
	if _is_online_match():
		match_controller.set_local_input_muted(true)
	else:
		_set_paused(true)
	CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
	_pause_menu.open_pause(
		match_controller.fighter_p1.fighter_data,
		match_controller.fighter_p2.fighter_data
	)


func _on_resume_requested() -> void:
	_set_paused(false)
	if match_controller != null:
		match_controller.set_local_input_muted(false)
	_pause_menu.visible = false
	_settings.visible = false
	_settings_from_pause = false
	_state = ScreenState.IN_MATCH


func _on_pause_rematch_requested() -> void:
	_set_paused(false)
	if match_controller != null:
		match_controller.set_local_input_muted(false)
	_pause_menu.visible = false
	_state = ScreenState.IN_MATCH
	CombatEvents.rematch_requested.emit()


func _on_quit_requested() -> void:
	_quit_gracefully()


## Крестик окна (Alt+F4) приходит уведомлением, а не сразу закрывает игру — auto_accept_quit выключен в _ready().
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit_gracefully()


## Мягкий выход: глушим музыку и даем аудиопотоку микшера пару кадров освободить воспроизведение.
## При мгновенном quit() посреди трека Godot пишет в консоль «resources still in use at exit».
## (await здесь допустим: это выход из приложения, а не боевая логика.)
func _quit_gracefully() -> void:
	if _is_quitting:
		return
	_is_quitting = true
	_shutdown_online()
	_set_paused(false)
	_music.stop(0.0)
	await get_tree().create_timer(0.15).timeout
	get_tree().quit()


func _set_paused(paused_now: bool) -> void:
	get_tree().paused = paused_now
	# Любой выход из паузы (Resume, Rematch, меню) снимает «приглушение» музыки.
	_music.set_muffled(paused_now)


func _hide_all_panels() -> void:
	_main_menu.visible = false
	_char_select.visible = false
	_stage_select.visible = false
	_lobby.visible = false
	_pause_menu.visible = false
	_vs_screen.visible = false
	_winner_screen.visible = false
	_settings.visible = false
	_settings_from_pause = false


## Сбрасывает «висящие» переходы: недоигранную VS-заставку и отложенный экран победителя.
func _cancel_pending_flow() -> void:
	_pending_session = null
	_winner_delay = -1.0


## Подписи сторон для VS-заставки и экрана победителя.
func _side_tags(session: GameSession) -> PackedStringArray:
	match session.mode:
		GameSession.GameMode.VERSUS_CPU:
			return PackedStringArray(["1P", "CPU"])
		GameSession.GameMode.TRAINING:
			return PackedStringArray(["1P", "DUMMY"])
		GameSession.GameMode.ONLINE_VERSUS:
			if session.local_player_id == 1:
				return PackedStringArray(["YOU", "NET"])
			return PackedStringArray(["NET", "YOU"])
		_:
			return PackedStringArray(["1P", "2P"])


func _vs_subtitle(session: GameSession) -> String:
	var text: String = session.get_mode_title()
	if session.is_vs_cpu():
		text = "%s   •   %s" % [Loc.tr_pair("1P VS CPU", "1P ПРОТИВ ИИ"), GameSession.get_difficulty_title(session.ai_difficulty)]
	if session.stage != null:
		text += "   •   %s: %s" % [Loc.tr_pair("STAGE", "АРЕНА"), Loc.stage_name(session.stage)]
	return text


## Сообщаем мосту геймпада, какой экран открыт: в бою кнопки идут бойцу, а не в меню.
func _sync_pad_bridge() -> void:
	_pad_bridge.menu_active = _state != ScreenState.IN_MATCH
	_pad_bridge.start_is_pause = _state == ScreenState.IN_MATCH or _state == ScreenState.PAUSED
	_pad_bridge.per_player_back = _state == ScreenState.CHARACTER_SELECT
