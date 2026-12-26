class_name OnlineLobbyPanel
extends Control
## Экран лобби ONLINE VERSUS: кроссплей по коду комнаты (WebSocket Relay, Web <-> PC)
## или прямое подключение по IP и порту в локальной сети (ENet UDP, только на Desktop).

signal back_requested()
signal match_ready(session: GameSession)

const PING_PRESETS: Array[int] = [0, 60, 120, 180]
const MAX_INPUT_DELAY: int = 6

var _transport: ENetTransport = null
var _roster: Array[FighterData] = []
var _stages: Array[StageData] = []
var _stage_index: int = -1
var _fighter_index: int = 0
var _use_alt: bool = false
var _use_ws_relay: bool = true
var _input_delay: int = 3
var _ping_index: int = 0
var _is_busy: bool = false
var _remote_opponent_data: FighterData = null
var _status_key: StringName = &"idle"
var _last_room_code: String = ""

var _title_label: Label
var _subtitle_label: Label
var _fighter_panel_title: Label
var _status_label: Label
var _opponent_label: Label
var _mode_caption: Label
var _server_caption: Label
var _room_caption: Label
var _delay_caption: Label
var _stage_caption: Label
var _net_hint_label: Label
var _footer_label: Label

var _mode_btn: Button
var _relay_edit: LineEdit
var _ip_edit: LineEdit
var _room_box: HBoxContainer
var _room_edit: LineEdit
var _copy_btn: Button
var _port_edit: LineEdit
var _fighter_name_label: Label
var _fighter_portrait: TextureRect
var _palette_btn: Button
var _delay_label: Label
var _ping_btn: Button
var _stage_btn: Button
var _host_btn: Button
var _join_btn: Button
var _cancel_btn: Button
var _back_btn: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	_build_ui()
	CombatEvents.language_changed.connect(_on_language_changed)


func setup(transport: ENetTransport) -> void:
	_transport = transport
	_transport.peer_joined.connect(_on_peer_joined)
	_transport.peer_left.connect(_on_peer_left)
	_transport.connection_failed.connect(_on_connection_failed)
	_transport.hello_received.connect(_on_hello_received)
	_transport.start_received.connect(_on_start_received)
	_transport.room_created.connect(_on_room_created)
	_transport.transport_status.connect(_on_transport_status)


func open_lobby(roster: Array[FighterData], stages: Array[StageData], status_text: String = "") -> void:
	_roster = roster
	_stages = stages
	_stage_index = clampi(_stage_index, -1, _stages.size() - 1)
	_fighter_index = clampi(_fighter_index, 0, maxi(_roster.size() - 1, 0))
	if OS.has_feature("web"):
		_use_ws_relay = true
	if _relay_edit != null and _relay_edit.text.strip_edges() == "":
		_relay_edit.text = GameSettings.get_relay_url(ENetTransport.normalize_relay_url(""))
	_is_busy = false
	_remote_opponent_data = null
	_last_room_code = ""
	visible = true
	if status_text != "":
		_status_key = &"custom"
		_set_status(status_text, true)
	else:
		_status_key = &"idle"
		_set_idle_status()
	_refresh_all()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo:
		return

	if get_viewport().gui_get_focus_owner() is LineEdit:
		if key.physical_keycode == KEY_ESCAPE:
			get_viewport().gui_release_focus()
			get_viewport().set_input_as_handled()
		return

	match key.physical_keycode:
		KEY_ESCAPE:
			_on_back_pressed()
			get_viewport().set_input_as_handled()
		KEY_A, KEY_LEFT:
			_cycle_fighter(-1)
			get_viewport().set_input_as_handled()
		KEY_D, KEY_RIGHT:
			_cycle_fighter(1)
			get_viewport().set_input_as_handled()
		KEY_SPACE, KEY_KP_0:
			_toggle_palette()
			get_viewport().set_input_as_handled()


func _cycle_fighter(step: int) -> void:
	if _is_busy or _roster.is_empty():
		return
	_fighter_index = (_fighter_index + step + _roster.size()) % _roster.size()
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	_refresh_all()


func _toggle_palette() -> void:
	if _is_busy:
		return
	_use_alt = not _use_alt
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	_refresh_all()


func _on_mode_pressed() -> void:
	if _is_busy or OS.has_feature("web"):
		return
	_use_ws_relay = not _use_ws_relay
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	if not _is_busy and _status_key == &"idle":
		_set_idle_status()
	_refresh_all()


func _change_delay(step: int) -> void:
	if _is_busy:
		return
	_input_delay = clampi(_input_delay + step, 0, MAX_INPUT_DELAY)
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	_refresh_all()


func _cycle_ping() -> void:
	if _is_busy:
		return
	_ping_index = (_ping_index + 1) % PING_PRESETS.size()
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	_refresh_all()


func _cycle_stage() -> void:
	if _is_busy or _stages.is_empty():
		return
	_stage_index = _stage_index + 1 if _stage_index + 1 < _stages.size() else -1
	CombatEvents.ui_sfx_requested.emit(&"ui_move")
	_refresh_all()


func _resolve_stage_index() -> int:
	if _stages.is_empty():
		return 0
	if _stage_index < 0:
		return randi() % _stages.size()
	return _stage_index


func _on_host_pressed() -> void:
	get_viewport().gui_release_focus()
	if _transport == null or _is_busy or _roster.is_empty():
		return

	_transport.simulated_ping_ms = PING_PRESETS[_ping_index]
	if _use_ws_relay:
		var raw_url: String = _relay_edit.text.strip_edges()
		if raw_url != "":
			GameSettings.set_relay_url(raw_url)
		var err: Error = _transport.start_ws_host(raw_url)
		if err != OK:
			CombatEvents.ui_sfx_requested.emit(&"ui_back")
			_status_key = &"custom"
			_set_status(
				Loc.tr_pair("CANNOT CONNECT TO RELAY (ERROR %d)", "ОШИБКА ПОДКЛЮЧЕНИЯ (%d)") % err,
				true
			)
			return
		_is_busy = true
		_last_room_code = ""
		_set_window_title_safe("Office Kombat  —  HOST (P1)")
		CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
		_status_key = &"ws_connecting"
		_set_status(Loc.tr_pair("CONNECTING TO RELAY...", "ПОДКЛЮЧЕНИЕ К СЕРВЕРУ..."), false)
		_refresh_all()
		return

	var port: int = _parse_port()
	var udp_err: Error = _transport.start_host(port)
	if udp_err != OK:
		CombatEvents.ui_sfx_requested.emit(&"ui_back")
		_status_key = &"custom"
		_set_status(
			Loc.tr_pair(
				"CANNOT HOST ON PORT %d (ERROR %d)  •  PORT BUSY?",
				"ОШИБКА ХОСТА НА ПОРТУ %d (%d)  •  ПОРТ ЗАНЯТ?"
			) % [port, udp_err],
			true
		)
		return
	_is_busy = true
	_set_window_title_safe("Office Kombat  —  HOST (P1)")
	CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
	_status_key = &"hosting"
	_set_status(
		Loc.tr_pair("HOSTING ON PORT %d  •  WAITING FOR OPPONENT...", "СЕРВЕР НА ПОРТУ %d  •  ЖДЁМ СОПЕРНИКА...") % port,
		false
	)
	_refresh_all()


func _on_join_pressed() -> void:
	get_viewport().gui_release_focus()
	if _transport == null or _is_busy or _roster.is_empty():
		return

	_transport.simulated_ping_ms = PING_PRESETS[_ping_index]
	if _use_ws_relay:
		var code: String = _room_edit.text.strip_edges().to_upper()
		_room_edit.text = code
		if code.length() < 3 or code.length() > 8:
			CombatEvents.ui_sfx_requested.emit(&"ui_back")
			_status_key = &"custom"
			_set_status(
				Loc.tr_pair("ENTER 4-LETTER ROOM CODE FIRST", "СНАЧАЛА ВВЕДИТЕ КОД КОМНАТЫ"),
				true
			)
			return
		var raw_url: String = _relay_edit.text.strip_edges()
		if raw_url != "":
			GameSettings.set_relay_url(raw_url)
		var err: Error = _transport.start_ws_join(raw_url, code)
		if err != OK:
			CombatEvents.ui_sfx_requested.emit(&"ui_back")
			_status_key = &"custom"
			_set_status(
				Loc.tr_pair("CANNOT JOIN ROOM (ERROR %d)", "НЕ УДАЛОСЬ ВОЙТИ В КОМНАТУ (%d)") % err,
				true
			)
			return
		_is_busy = true
		_last_room_code = code
		_set_window_title_safe("Office Kombat  —  CLIENT (P2)")
		CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
		_status_key = &"ws_joining"
		_set_status(Loc.tr_pair("JOINING ROOM %s ...", "ВХОД В КОМНАТУ %s ...") % code, false)
		_refresh_all()
		return

	var address: String = _ip_edit.text.strip_edges()
	if address == "":
		address = "127.0.0.1"
	var port: int = _parse_port()
	var udp_err: Error = _transport.start_join(address, port)
	if udp_err != OK:
		CombatEvents.ui_sfx_requested.emit(&"ui_back")
		_status_key = &"custom"
		_set_status(Loc.tr_pair("CANNOT START CLIENT (ERROR %d)", "НЕ УДАЛОСЬ ЗАПУСТИТЬ КЛИЕНТ (%d)") % udp_err, true)
		return
	_is_busy = true
	_set_window_title_safe("Office Kombat  —  CLIENT (P2)")
	CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
	_status_key = &"connecting"
	_set_status(Loc.tr_pair("CONNECTING TO %s:%d ...", "ПОДКЛЮЧЕНИЕ К %s:%d ...") % [address, port], false)
	_refresh_all()


func _on_copy_room_pressed() -> void:
	var code: String = _room_edit.text.strip_edges().to_upper()
	if code == "":
		return
	DisplayServer.clipboard_set(code)
	CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
	if _status_key == &"room_waiting":
		_set_status(
			Loc.tr_pair(
				"COPIED %s!  •  WAIT FOR OPPONENT TO JOIN...",
				"СКОПИРОВАНО %s!  •  ЖДЁМ ПОДКЛЮЧЕНИЯ ДРУГА..."
			) % code,
			false
		)


func _on_cancel_pressed() -> void:
	if not _is_busy:
		return
	_status_key = &"cancelled"
	_reset_connection(Loc.tr_pair("CANCELLED", "ОТМЕНЕНО"), false)
	CombatEvents.ui_sfx_requested.emit(&"ui_back")


func _on_back_pressed() -> void:
	if _transport != null:
		_transport.close()
	_is_busy = false
	_restore_window_title()
	CombatEvents.ui_sfx_requested.emit(&"ui_back")
	back_requested.emit()


func _on_room_created(room_code: String) -> void:
	if not visible:
		return
	_last_room_code = room_code
	_room_edit.text = room_code
	_status_key = &"room_waiting"
	_set_room_waiting_status()
	_refresh_all()


func _on_transport_status(status_id: StringName) -> void:
	if not visible:
		return
	if status_id == &"waking_server":
		_status_key = &"ws_waking"
		_set_status(
			Loc.tr_pair(
				"WAKING UP CLOUD SERVER (~20-30s)... PLEASE WAIT",
				"ПРОБУЖДЕНИЕ СЕРВЕРА (~20-30с)... ПОДОЖДИТЕ"
			),
			false
		)


func _on_peer_joined() -> void:
	if not visible:
		return
	_status_key = &"handshake"
	_set_status(Loc.tr_pair("OPPONENT CONNECTED  •  HANDSHAKE...", "СОПЕРНИК ПОДКЛЮЧЁН  •  СИНХРОНИЗАЦИЯ..."), false)
	_transport.send_hello(_fighter_index, _use_alt)


func _on_hello_received(fighter_index: int, use_alt: bool) -> void:
	if not visible or _roster.is_empty():
		return
	var remote_index: int = clampi(fighter_index, 0, _roster.size() - 1)
	_remote_opponent_data = _roster[remote_index]
	_refresh_opponent_label()
	if not _transport.is_host:
		_status_key = &"waiting_host"
		_set_status(Loc.tr_pair("OPPONENT READY  •  WAITING FOR HOST TO START...", "СОПЕРНИК ГОТОВ  •  ЖДЁМ СТАРТ ОТ ХОСТА..."), false)
		return

	_transport.clear_game_queues()
	var stage_index: int = _resolve_stage_index()
	_transport.send_start(_fighter_index, remote_index, _use_alt, use_alt, _input_delay, PING_PRESETS[_ping_index], stage_index)
	var session: GameSession = _make_session(1, _fighter_index, remote_index, _use_alt, use_alt, _input_delay, stage_index)
	_is_busy = false
	match_ready.emit(session)


func _on_start_received(p1_index: int, p2_index: int, p1_alt: bool, p2_alt: bool, input_delay: int, sim_ping_ms: int, stage_index: int) -> void:
	if not visible or _transport.is_host or _roster.is_empty():
		return
	if _transport.simulated_ping_ms == 0 and sim_ping_ms > 0:
		_transport.simulated_ping_ms = sim_ping_ms
	_transport.clear_game_queues()
	var i1: int = clampi(p1_index, 0, _roster.size() - 1)
	var i2: int = clampi(p2_index, 0, _roster.size() - 1)
	var session: GameSession = _make_session(2, i1, i2, p1_alt, p2_alt, input_delay, stage_index)
	_is_busy = false
	match_ready.emit(session)


func _on_peer_left(reason: String) -> void:
	if not visible:
		return
	_status_key = &"custom"
	_reset_connection(reason, true)


func _on_connection_failed(reason: String) -> void:
	if not visible:
		return
	_status_key = &"custom"
	_reset_connection(reason, true)


func _make_session(local_id: int, p1_index: int, p2_index: int, p1_alt: bool, p2_alt: bool, delay: int, stage_index: int) -> GameSession:
	var session: GameSession = GameSession.new()
	session.mode = GameSession.GameMode.ONLINE_VERSUS
	session.local_player_id = local_id
	session.online_input_delay = clampi(delay, 0, MAX_INPUT_DELAY)
	session.simulated_ping_ms = _transport.simulated_ping_ms if _transport != null else PING_PRESETS[_ping_index]
	session.p1_fighter = _roster[p1_index]
	session.p2_fighter = _roster[p2_index]
	session.p1_use_alt_palette = p1_alt
	session.p2_use_alt_palette = p2_alt
	if not _stages.is_empty():
		session.stage = _stages[clampi(stage_index, 0, _stages.size() - 1)]
	return session


func _reset_connection(status: String, is_error: bool) -> void:
	if _transport != null:
		_transport.close()
	_is_busy = false
	_remote_opponent_data = null
	_last_room_code = ""
	_restore_window_title()
	_set_status(status, is_error)
	_refresh_all()


func _set_window_title_safe(new_title: String) -> void:
	if not OS.has_feature("web"):
		get_window().title = new_title


func _restore_window_title() -> void:
	_set_window_title_safe(String(ProjectSettings.get_setting("application/config/name", "Office Kombat")))


func _parse_port() -> int:
	var port: int = _port_edit.text.strip_edges().to_int()
	if port < 1024 or port > 65535:
		port = ENetTransport.DEFAULT_PORT
		_port_edit.text = str(port)
	return port


func _set_idle_status() -> void:
	if _use_ws_relay:
		_set_status(
			Loc.tr_pair(
				"CREATE A ROOM OR ENTER A 4-LETTER CODE TO JOIN",
				"СОЗДАЙТЕ КОМНАТУ ИЛИ ВВЕДИТЕ КОД ДЛЯ ВХОДА"
			),
			false
		)
	else:
		_set_status(
			Loc.tr_pair("HOST A GAME OR JOIN BY IP", "СОЗДАЙТЕ ИГРУ ИЛИ ПОДКЛЮЧИТЕСЬ ПО IP"),
			false
		)


func _set_room_waiting_status() -> void:
	_set_status(
		Loc.tr_pair(
			"ROOM CODE: %s  •  SHARE CODE & WAIT FOR OPPONENT...",
			"КОД КОМНАТЫ: %s  •  ОТПРАВЬТЕ ДРУГУ, ЖДЁМ..."
		) % _last_room_code,
		false
	)


func _set_status(text_value: String, is_error: bool) -> void:
	_status_label.text = text_value
	_status_label.add_theme_color_override(
		&"font_color",
		Color(1.0, 0.45, 0.4, 1.0) if is_error else Color(0.95, 0.92, 0.6, 1.0)
	)


func _refresh_opponent_label() -> void:
	if _opponent_label == null:
		return
	var opp_name: String = Loc.fighter_name(_remote_opponent_data) if _remote_opponent_data != null else "—"
	_opponent_label.text = "%s: %s" % [Loc.tr_pair("OPPONENT", "СОПЕРНИК"), opp_name]


func _on_language_changed(_lang: StringName) -> void:
	_refresh_static_texts()
	match _status_key:
		&"idle":
			_set_idle_status()
		&"cancelled":
			_set_status(Loc.tr_pair("CANCELLED", "ОТМЕНЕНО"), false)
		&"ws_connecting":
			_set_status(Loc.tr_pair("CONNECTING TO RELAY...", "ПОДКЛЮЧЕНИЕ К СЕРВЕРУ..."), false)
		&"ws_waking":
			_set_status(
				Loc.tr_pair(
					"WAKING UP CLOUD SERVER (~20-30s)... PLEASE WAIT",
					"ПРОБУЖДЕНИЕ СЕРВЕРА (~20-30с)... ПОДОЖДИТЕ"
				),
				false
			)
		&"room_waiting":
			_set_room_waiting_status()
		&"ws_joining":
			_set_status(Loc.tr_pair("JOINING ROOM %s ...", "ВХОД В КОМНАТУ %s ...") % _last_room_code, false)
		&"handshake":
			_set_status(Loc.tr_pair("OPPONENT CONNECTED  •  HANDSHAKE...", "СОПЕРНИК ПОДКЛЮЧЁН  •  СИНХРОНИЗАЦИЯ..."), false)
		&"waiting_host":
			_set_status(Loc.tr_pair("OPPONENT READY  •  WAITING FOR HOST TO START...", "СОПЕРНИК ГОТОВ  •  ЖДЁМ СТАРТ ОТ ХОСТА..."), false)
	_refresh_all()


func _refresh_static_texts() -> void:
	if _title_label != null:
		_title_label.text = Loc.tr_pair("ONLINE VERSUS  •  CROSS-PLAY & ROLLBACK", "ОНЛАЙН-БОЙ  •  КРОССПЛЕЙ И ROLLBACK")
		ArcadeStyle.sync_text_gradient(_title_label)
	if _subtitle_label != null:
		_subtitle_label.text = (
			Loc.tr_pair(
				"Web / PC Cross-Play  •  WebSocket Room Relay + Rollback",
				"Кроссплей Браузер и ПК  •  Коды комнат + Rollback"
			)
			if _use_ws_relay
			else Loc.tr_pair(
				"Direct LAN UDP (ENet)  •  Input Delay + Prediction + Rollback",
				"Прямой LAN UDP (ENet)  •  Задержка ввода + Rollback"
			)
		)
	if _fighter_panel_title != null:
		_fighter_panel_title.text = Loc.tr_pair("YOUR FIGHTER  (A / D)", "ВАШ БОЕЦ  (A / D)")
	if _mode_caption != null:
		_mode_caption.text = Loc.tr_pair("MODE", "РЕЖИМ")
	if _server_caption != null:
		_server_caption.text = (
			Loc.tr_pair("RELAY", "СЕРВЕР")
			if _use_ws_relay
			else Loc.tr_pair("HOST IP", "IP ХОСТА")
		)
	if _room_caption != null:
		_room_caption.text = (
			Loc.tr_pair("ROOM", "КОД")
			if _use_ws_relay
			else Loc.tr_pair("PORT", "ПОРТ")
		)
	if _copy_btn != null:
		_copy_btn.text = Loc.tr_pair("COPY", "КОПИЯ")
	if _delay_caption != null:
		_delay_caption.text = Loc.tr_pair("DELAY", "ЛАГ")
	if _stage_caption != null:
		_stage_caption.text = Loc.tr_pair("STAGE", "АРЕНА")
	if _net_hint_label != null:
		_net_hint_label.text = (
			Loc.tr_pair("Enter relay URL once — works on PC & Browser.", "Укажите URL реле один раз — кроссплей Браузер и ПК.")
			if _use_ws_relay
			else Loc.tr_pair("HOST chooses delay & stage. Direct UDP on LAN.", "ХОСТ задаёт задержку и арену. Прямой LAN UDP.")
		)
	if _host_btn != null:
		_host_btn.text = (
			Loc.tr_pair("CREATE ROOM", "СОЗДАТЬ КОД")
			if _use_ws_relay
			else Loc.tr_pair("HOST GAME", "СОЗДАТЬ")
		)
	if _join_btn != null:
		_join_btn.text = (
			Loc.tr_pair("JOIN ROOM", "ВОЙТИ ПО КОДУ")
			if _use_ws_relay
			else Loc.tr_pair("JOIN GAME", "ВОЙТИ")
		)
	if _cancel_btn != null:
		_cancel_btn.text = Loc.tr_pair("CANCEL", "ОТМЕНА")
	if _back_btn != null:
		_back_btn.text = Loc.tr_pair("BACK (Esc)", "НАЗАД (Esc)")
	if _footer_label != null:
		_footer_label.text = (
			Loc.tr_pair(
				"1) CREATE ROOM -> share 4-letter code (e.g. K7M2)   •   2) Friend pastes code -> JOIN ROOM",
				"1) СОЗДАТЬ КОД -> отправь другу код (напр. K7M2)   •   2) Друг вводит код -> ВОЙТИ ПО КОДУ"
			)
			if _use_ws_relay
			else Loc.tr_pair(
				"Test on 1 PC: Open 2 windows.  Window A: HOST GAME  •  Window B: JOIN 127.0.0.1",
				"Тест на 1 ПК: Открой 2 окна.  Окно A: СОЗДАТЬ  •  Окно B: ВОЙТИ 127.0.0.1"
			)
		)


func _refresh_all() -> void:
	_refresh_static_texts()
	_refresh_opponent_label()
	if not _roster.is_empty():
		var data: FighterData = _roster[_fighter_index]
		_fighter_name_label.text = Loc.fighter_name(data)
		_fighter_portrait.texture = data.portrait
	_palette_btn.text = (
		Loc.tr_pair("PALETTE: ALT (Space)", "ЦВЕТ: АЛЬТ (Space)")
		if _use_alt
		else Loc.tr_pair("PALETTE: ORIGINAL (Space)", "ЦВЕТ: ОРИГИНАЛ (Space)")
	)

	if _mode_btn != null:
		if OS.has_feature("web"):
			_mode_btn.text = Loc.tr_pair("WEB / PC CROSS-PLAY", "КРОССПЛЕЙ WEB / ПК")
			_mode_btn.disabled = true
		else:
			_mode_btn.text = (
				Loc.tr_pair("RELAY • ROOM CODE", "РЕЛЕ • КОД КОМНАТЫ")
				if _use_ws_relay
				else Loc.tr_pair("DIRECT • LAN UDP", "ПРЯМОЙ • LAN UDP")
			)
			_mode_btn.disabled = _is_busy

	_relay_edit.visible = _use_ws_relay
	_ip_edit.visible = not _use_ws_relay
	_room_box.visible = _use_ws_relay
	_port_edit.visible = not _use_ws_relay

	var delay_ms: int = int(round(float(_input_delay) * 1000.0 / float(CombatConstants.PHYSICS_FPS)))
	_delay_label.text = "%df (%dms)" % [_input_delay, delay_ms]
	var ping_value: int = PING_PRESETS[_ping_index]
	_ping_btn.text = (
		Loc.tr_pair("SIM: OFF", "СИМ: ВЫКЛ")
		if ping_value == 0
		else "+%dms" % ping_value
	)
	if _stage_btn != null:
		_stage_btn.text = (
			Loc.tr_pair("? RANDOM", "? СЛУЧАЙНО")
			if (_stage_index < 0 or _stages.is_empty())
			else Loc.stage_name(_stages[_stage_index])
		)
		_stage_btn.disabled = _is_busy

	_host_btn.disabled = _is_busy
	_join_btn.disabled = _is_busy
	_cancel_btn.disabled = not _is_busy
	_relay_edit.editable = not _is_busy
	_room_edit.editable = not _is_busy
	_ip_edit.editable = not _is_busy
	_port_edit.editable = not _is_busy
	if _copy_btn != null:
		_copy_btn.disabled = (_room_edit.text.strip_edges() == "")


func _build_ui() -> void:
	add_child(CyberGridBackdrop.new())

	_title_label = _make_label("", 12, Color(1.0, 0.88, 0.25, 1.0))
	_title_label.add_theme_constant_override(&"outline_size", 3)
	_title_label.add_theme_color_override(&"font_outline_color", ArcadeStyle.INK)
	ArcadeStyle.apply_text_gradient(_title_label)
	_title_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_title_label.offset_top = 3.0
	_title_label.offset_bottom = 20.0
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_title_label)

	_subtitle_label = _make_label("", 7, Color(0.48, 0.88, 1.0, 0.95))
	_subtitle_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_subtitle_label.offset_top = 20.0
	_subtitle_label.offset_bottom = 32.0
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_subtitle_label)

	add_child(_build_fighter_panel())
	add_child(_build_network_panel())

	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.position = Vector2(12.0, 171.0)
	buttons.size = Vector2(456.0, 22.0)
	buttons.add_theme_constant_override(&"separation", 6)
	add_child(buttons)
	_host_btn = _make_button("", Vector2(0.0, 22.0), _on_host_pressed)
	_join_btn = _make_button("", Vector2(0.0, 22.0), _on_join_pressed)
	_cancel_btn = _make_button("", Vector2(0.0, 22.0), _on_cancel_pressed)
	_back_btn = _make_button("", Vector2(0.0, 22.0), _on_back_pressed)
	for btn: Button in [_host_btn, _join_btn, _cancel_btn, _back_btn]:
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(btn)

	_status_label = _make_label("", 8, Color(0.95, 0.92, 0.6, 1.0))
	_status_label.position = Vector2(12.0, 197.0)
	_status_label.size = Vector2(456.0, 28.0)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.clip_text = true
	add_child(_status_label)

	_footer_label = _make_label("", 6, Color(0.75, 0.8, 0.9, 0.85))
	_footer_label.position = Vector2(12.0, 229.0)
	_footer_label.size = Vector2(456.0, 36.0)
	_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_footer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_footer_label.clip_text = true
	add_child(_footer_label)

	_refresh_static_texts()


func _build_fighter_panel() -> PanelContainer:
	var panel: PanelContainer = _make_panel(Vector2(12.0, 35.0), Vector2(218.0, 130.0), Color(0.28, 0.68, 1.0, 0.9), 6)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 5)
	panel.add_child(vbox)

	_fighter_panel_title = _make_label("", 8, Color(0.5, 0.84, 1.0, 1.0))
	_fighter_panel_title.clip_text = true
	vbox.add_child(_fighter_panel_title)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 4)
	vbox.add_child(row)
	row.add_child(_make_button("<", Vector2(20.0, 44.0), func() -> void: _cycle_fighter(-1), true))

	_fighter_portrait = TextureRect.new()
	_fighter_portrait.custom_minimum_size = Vector2(44.0, 44.0)
	_fighter_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fighter_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	row.add_child(_fighter_portrait)

	_fighter_name_label = _make_label("-", 11, Color(1.0, 0.94, 0.55, 1.0))
	_fighter_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fighter_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fighter_name_label.clip_text = true
	row.add_child(_fighter_name_label)
	row.add_child(_make_button(">", Vector2(20.0, 44.0), func() -> void: _cycle_fighter(1), true))

	_palette_btn = _make_button("", Vector2(0.0, 18.0), _toggle_palette)
	vbox.add_child(_palette_btn)

	_opponent_label = _make_label("", 8, Color(1.0, 0.58, 0.66, 1.0))
	_opponent_label.clip_text = true
	vbox.add_child(_opponent_label)
	return panel


func _build_network_panel() -> PanelContainer:
	var panel: PanelContainer = _make_panel(Vector2(238.0, 35.0), Vector2(230.0, 130.0), Color(1.0, 0.32, 0.46, 0.9), 5)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 4)
	panel.add_child(vbox)

	_mode_btn = _make_button("", Vector2(0.0, 18.0), _on_mode_pressed)
	_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var mode_row: Dictionary = _make_field_row("", _mode_btn)
	_mode_caption = mode_row["caption"] as Label
	vbox.add_child(mode_row["row"] as HBoxContainer)

	# Строка сервера (Relay URL или Host IP).
	var server_row: HBoxContainer = HBoxContainer.new()
	server_row.add_theme_constant_override(&"separation", 4)
	_server_caption = _make_label("", 7, Color(0.85, 0.88, 0.95, 1.0))
	_server_caption.custom_minimum_size = Vector2(44.0, 0.0)
	_server_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_server_caption.clip_text = true
	server_row.add_child(_server_caption)
	_relay_edit = _make_line_edit(GameSettings.get_relay_url(ENetTransport.normalize_relay_url("")), "wss://.../ws")
	_relay_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	server_row.add_child(_relay_edit)
	_ip_edit = _make_line_edit("127.0.0.1", "192.168.1.10")
	_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip_edit.visible = false
	server_row.add_child(_ip_edit)
	vbox.add_child(server_row)

	# Строка комнаты/порта (Room Code + Copy или Port).
	var room_row: HBoxContainer = HBoxContainer.new()
	room_row.add_theme_constant_override(&"separation", 4)
	_room_caption = _make_label("", 7, Color(0.85, 0.88, 0.95, 1.0))
	_room_caption.custom_minimum_size = Vector2(44.0, 0.0)
	_room_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_room_caption.clip_text = true
	room_row.add_child(_room_caption)
	_room_box = HBoxContainer.new()
	_room_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_box.add_theme_constant_override(&"separation", 3)
	_room_edit = _make_line_edit("", "K7M2")
	_room_edit.max_length = 8
	_room_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_edit.text_changed.connect(func(_new_t: String) -> void:
		if _copy_btn != null:
			_copy_btn.disabled = (_room_edit.text.strip_edges() == "")
	)
	_copy_btn = _make_button("COPY", Vector2(46.0, 18.0), _on_copy_room_pressed, true)
	_room_box.add_child(_room_edit)
	_room_box.add_child(_copy_btn)
	room_row.add_child(_room_box)
	_port_edit = _make_line_edit(str(ENetTransport.DEFAULT_PORT), "7777")
	_port_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_port_edit.visible = false
	room_row.add_child(_port_edit)
	vbox.add_child(room_row)

	# Компактная строка: задержка ввода + симулятор пинга.
	var delay_row: HBoxContainer = HBoxContainer.new()
	delay_row.add_theme_constant_override(&"separation", 3)
	_delay_caption = _make_label("", 7, Color(0.85, 0.88, 0.95, 1.0))
	_delay_caption.custom_minimum_size = Vector2(44.0, 0.0)
	_delay_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_delay_caption.clip_text = true
	delay_row.add_child(_delay_caption)
	delay_row.add_child(_make_button("-", Vector2(18.0, 18.0), func() -> void: _change_delay(-1), true))
	_delay_label = _make_label("3f (50ms)", 7, Color(1.0, 0.94, 0.55, 1.0))
	_delay_label.custom_minimum_size = Vector2(48.0, 0.0)
	_delay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_delay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	delay_row.add_child(_delay_label)
	delay_row.add_child(_make_button("+", Vector2(18.0, 18.0), func() -> void: _change_delay(1), true))
	_ping_btn = _make_button("SIM: OFF", Vector2(54.0, 18.0), _cycle_ping, true)
	_ping_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	delay_row.add_child(_ping_btn)
	vbox.add_child(delay_row)

	_stage_btn = _make_button("? RANDOM", Vector2(0.0, 18.0), _cycle_stage)
	_stage_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var stage_row: Dictionary = _make_field_row("", _stage_btn)
	_stage_caption = stage_row["caption"] as Label
	vbox.add_child(stage_row["row"] as HBoxContainer)
	return panel


func _make_panel(pos: Vector2, panel_size: Vector2, border: Color, margin: int = 6) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.position = pos
	panel.size = panel_size
	var st: StyleBoxFlat = ArcadeStyle.make_panel_box(border)
	st.set_content_margin_all(margin)
	panel.add_theme_stylebox_override(&"panel", st)
	return panel


func _make_field_row(caption: String, field: Control) -> Dictionary:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 4)
	var lbl: Label = _make_label(caption, 7, Color(0.85, 0.88, 0.95, 1.0))
	lbl.custom_minimum_size = Vector2(44.0, 0.0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	row.add_child(lbl)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)
	return {"row": row, "caption": lbl}


func _make_line_edit(default_text: String, placeholder: String) -> LineEdit:
	var edit: LineEdit = LineEdit.new()
	edit.text = default_text
	edit.placeholder_text = placeholder
	edit.custom_minimum_size = Vector2(0.0, 18.0)
	edit.max_length = 96
	ArcadeStyle.style_line_edit(edit, 7)
	return edit


func _make_label(text_value: String, font_size: int, color: Color) -> Label:
	return ArcadeStyle.make_label(text_value, font_size, color)


func _make_button(text_value: String, min_size: Vector2, callback: Callable, compact: bool = false) -> Button:
	var btn: Button = Button.new()
	btn.text = text_value
	btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.clip_text = not compact
	_apply_lobby_btn_style(btn, false, compact)
	btn.mouse_entered.connect(func() -> void: _apply_lobby_btn_style(btn, true, compact))
	btn.mouse_exited.connect(func() -> void: _apply_lobby_btn_style(btn, false, compact))
	btn.pressed.connect(callback)
	return btn


func _apply_lobby_btn_style(btn: Button, hovered: bool, compact: bool) -> void:
	ArcadeStyle.style_button(btn, hovered, 7, 0.12 if compact else 0.20)
	var sb: StyleBoxFlat = btn.get_theme_stylebox(&"normal") as StyleBoxFlat
	if sb != null:
		sb.content_margin_left = 3.0 if compact else 5.0
		sb.content_margin_right = 3.0 if compact else 5.0
		sb.content_margin_top = 1.0
		sb.content_margin_bottom = 1.0
