class_name ENetTransport
extends Node
## Сетевой P2P/Relay-транспорт: WebSocket Room-Code Relay (кроссплей Web <-> PC) + прямой LAN ENet UDP.
##
## Почему не @rpc и не MultiplayerSynchronizer?
## Rollback-файтинг передает по сети ТОЛЬКО ввод (2 байта на кадр), а не позиции и HP.
## Поэтому мы шлем «сырые» бинарные пакеты (ENet UDP в локалке или бинарные WebSocket-фреймы
## через комнатный ретранслятор) и сами контролируем формат, частоту и логику сообщений.
##
## Узел создается в GameFlowOverlay и работает с PROCESS_MODE_ALWAYS (лобби живет вне боя).

signal peer_joined()
signal peer_left(reason: String)
signal connection_failed(reason: String)
signal hello_received(fighter_index: int, use_alt_palette: bool)
signal start_received(p1_index: int, p2_index: int, p1_alt: bool, p2_alt: bool, input_delay: int, sim_ping_ms: int, stage_index: int)
signal room_created(room_code: String)
signal transport_status(status_id: StringName)

enum TransportMode { WS_RELAY, DIRECT_UDP }

enum PacketType {
	HELLO = 1,       # Рукопожатие: версия протокола + выбранный боец        (надежно)
	START = 2,       # Хост стартует матч: бойцы обеих сторон + input delay   (надежно)
	INPUT = 3,       # Пачка вводов с избыточностью + ack + frame advantage   (ненадежно, 60 раз/сек)
	STATE_HASH = 4,  # Хэш подтвержденного кадра для поиска десинка          (надежно)
	PING = 5,        # Замер RTT                                             (ненадежно)
	PONG = 6,
	REMATCH = 7,     # Запрос реванша                                        (надежно)
	BYE = 8,         # Вежливое отключение                                   (надежно)
}

## v2 (Шаг 10.2): в START добавлен индекс арены. Разные версии честно отказываются играть друг с другом.
const PROTOCOL_VERSION: int = 2
const DEFAULT_PORT: int = 7777
const DEFAULT_RELAY_URL: String = "ws://127.0.0.1:8787/ws"
const PING_INTERVAL_MSEC: int = 250
const WS_CONNECT_TIMEOUT_MSEC: int = 40000
const WS_WAKING_HINT_MSEC: int = 4500
const WS_KEEPALIVE_INTERVAL_MSEC: int = 15000
const MAX_INBOX_PACKETS: int = 512


## Декодированный пакет INPUT (внутренний класс-DTO).
class InputPacket:
	var epoch: int = 0
	var ack_frame: int = -1
	var sender_frame: int = 0
	var sender_advantage: int = 0
	var start_frame: int = 0
	var helds: PackedInt32Array = PackedInt32Array()


## Хэш подтвержденного кадра соперника.
class HashReport:
	var epoch: int = 0
	var frame: int = 0
	var hash_value: int = 0


## Пакет, «застрявший» в симуляторе задержки до момента отправки.
class DelayedPacket:
	var deliver_at_msec: int = 0
	var data: PackedByteArray = PackedByteArray()
	var reliable: bool = false


## Искусственный пинг (RTT) в мс: каждая сторона задерживает СВОИ исходящие пакеты на ping / 2.
var simulated_ping_ms: int = 0
var is_host: bool = false
var active_mode: TransportMode = TransportMode.WS_RELAY
var current_room_code: String = ""

var _peer: ENetMultiplayerPeer = null
var _ws: WebSocketPeer = null
var _ws_handshake_sent: bool = false
var _ws_join_code: String = ""
var _ws_connect_started_msec: int = 0
var _ws_last_keepalive_msec: int = 0
var _ws_waking_emitted: bool = false
var _ws_no_delay_applied: bool = false
var _remote_peer_id: int = 0
var _connected: bool = false
var _outbox: Array[DelayedPacket] = []
var _input_inbox: Array[InputPacket] = []
var _hash_inbox: Array[HashReport] = []
var _rematch_requests: int = 0
var _rtt_ms: float = 0.0
var _last_ping_sent_msec: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	poll()


## Приводит введенный пользователем адрес (https://..., domain.tld, localhost:8787) к виду ws(s)://.../ws.
static func normalize_relay_url(raw_url: String) -> String:
	var u: String = raw_url.strip_edges()
	if u == "" and OS.has_feature("web"):
		var origin: String = String(JavaScriptBridge.eval("window.location.origin || ''")).strip_edges()
		if (
			origin.begins_with("http")
			and not ("itch.zone" in origin or "hwcdn.net" in origin or "github.io" in origin)
		):
			u = origin
	if u == "":
		u = DEFAULT_RELAY_URL

	if u.begins_with("https://"):
		u = "wss://" + u.substr(8)
	elif u.begins_with("http://"):
		u = "ws://" + u.substr(7)
	elif not u.begins_with("ws://") and not u.begins_with("wss://"):
		var is_local: bool = (
			u.begins_with("localhost")
			or u.begins_with("127.")
			or u.begins_with("192.168.")
			or u.begins_with("10.")
			or u.begins_with("26.")
		)
		u = ("ws://" if is_local else "wss://") + u

	while u.ends_with("/"):
		u = u.left(u.length() - 1)
	var scheme_pos: int = u.find("://")
	if scheme_pos >= 0:
		var rest: String = u.substr(scheme_pos + 3)
		if rest.find("/") < 0:
			u += "/ws"
	return u


static func is_web_https_blocking_ws(normalized_url: String) -> bool:
	if not OS.has_feature("web") or not normalized_url.begins_with("ws://"):
		return false
	var proto: String = String(JavaScriptBridge.eval("window.location.protocol || ''")).strip_edges()
	return proto == "https:"


## Создает комнату на WebSocket-ретрансляторе (хост играет за P1).
func start_ws_host(raw_url: String) -> Error:
	return _start_ws(raw_url, "")


## Подключается к существующей комнате на WebSocket-ретрансляторе по коду (клиент играет за P2).
func start_ws_join(raw_url: String, room_code: String) -> Error:
	var clean_code: String = room_code.strip_edges().to_upper()
	if clean_code.length() < 3 or clean_code.length() > 8:
		return ERR_INVALID_PARAMETER
	return _start_ws(raw_url, clean_code)


func _start_ws(raw_url: String, join_code: String) -> Error:
	close()
	var url: String = normalize_relay_url(raw_url)
	if is_web_https_blocking_ws(url):
		call_deferred("_emit_connection_failed", "HTTPS BROWSER REQUIRES WSS:// SERVER URL")
		return ERR_INVALID_PARAMETER

	var ws: WebSocketPeer = WebSocketPeer.new()
	ws.inbound_buffer_size = 65536
	ws.outbound_buffer_size = 65536
	var err: Error = ws.connect_to_url(url)
	if err != OK:
		return err

	_ws = ws
	active_mode = TransportMode.WS_RELAY
	is_host = (join_code == "")
	current_room_code = ""
	_ws_handshake_sent = false
	_ws_join_code = join_code
	_ws_connect_started_msec = Time.get_ticks_msec()
	_ws_last_keepalive_msec = _ws_connect_started_msec
	_ws_waking_emitted = false
	_ws_no_delay_applied = false
	return OK


## Открывает прямой ENet UDP-сервер на порту (только Desktop; хост играет за P1).
func start_host(port: int) -> Error:
	if OS.has_feature("web"):
		return ERR_UNAVAILABLE
	close()
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, 1)
	if err != OK:
		return err
	_peer = peer
	active_mode = TransportMode.DIRECT_UDP
	is_host = true
	_bind_peer_signals()
	return OK


## Подключается к прямому ENet UDP-хосту по IP и порту (только Desktop; клиент играет за P2).
func start_join(address: String, port: int) -> Error:
	if OS.has_feature("web"):
		return ERR_UNAVAILABLE
	close()
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(address, port)
	if err != OK:
		return err
	_peer = peer
	active_mode = TransportMode.DIRECT_UDP
	is_host = false
	_bind_peer_signals()
	return OK


func close() -> void:
	if _ws != null:
		if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			if _connected:
				_raw_send(_build_simple(PacketType.BYE), true)
				_ws.poll()
			_ws.close(1000, "Match ended")
		_ws = null
	if _peer != null:
		if _connected:
			_raw_send(_build_simple(PacketType.BYE), true)
			if _peer.host != null:
				_peer.host.flush()
		_peer.close()
		_peer = null
	_connected = false
	_remote_peer_id = 0
	is_host = false
	current_room_code = ""
	_ws_handshake_sent = false
	_ws_join_code = ""
	_ws_waking_emitted = false
	_ws_no_delay_applied = false
	_outbox.clear()
	_input_inbox.clear()
	_hash_inbox.clear()
	_rematch_requests = 0
	_rtt_ms = 0.0


func is_active() -> bool:
	return _peer != null or _ws != null


func is_peer_connected() -> bool:
	return _connected


func is_reliable_stream() -> bool:
	return active_mode == TransportMode.WS_RELAY and _ws != null and simulated_ping_ms <= 0


func get_rtt_ms() -> float:
	return _rtt_ms


## Прокачивает транспорт (WebSocket Relay или ENet UDP): шлет созревшие пакеты и читает входящие.
## Безопасно вызывать несколько раз за кадр (из _process и из RollbackNetManager).
func poll() -> void:
	if _ws != null:
		_poll_ws()
		return
	if _peer != null:
		_poll_udp()


func _poll_ws() -> void:
	_ws.poll()
	if _ws == null:
		return
	var state: WebSocketPeer.State = _ws.get_ready_state()
	var now: int = Time.get_ticks_msec()

	match state:
		WebSocketPeer.STATE_CONNECTING:
			if not _ws_waking_emitted and (now - _ws_connect_started_msec) >= WS_WAKING_HINT_MSEC:
				_ws_waking_emitted = true
				transport_status.emit(&"waking_server")
			if (now - _ws_connect_started_msec) >= WS_CONNECT_TIMEOUT_MSEC:
				close()
				call_deferred("_emit_connection_failed", "RELAY SERVER TIMEOUT (CHECK SERVER URL)")
		WebSocketPeer.STATE_OPEN:
			if not _ws_no_delay_applied:
				_ws_no_delay_applied = true
				if not OS.has_feature("web") and _ws.has_method(&"set_no_delay"):
					_ws.call(&"set_no_delay", true)
			if not _ws_handshake_sent:
				_ws_handshake_sent = true
				_ws_last_keepalive_msec = now
				var hello_cmd: String = "HOST" if is_host else ("JOIN:" + _ws_join_code)
				_ws.send_text(hello_cmd)

			_flush_outbox()
			while (
				_ws != null
				and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN
				and _ws.get_available_packet_count() > 0
			):
				var raw: PackedByteArray = _ws.get_packet()
				if _ws.was_string_packet():
					_handle_ws_control(raw.get_string_from_utf8())
				else:
					_handle_packet(1, raw)
			if _ws == null:
				return

			if _connected:
				_maybe_send_ping(now)
			elif _ws_handshake_sent and (now - _ws_last_keepalive_msec) >= WS_KEEPALIVE_INTERVAL_MSEC:
				_ws_last_keepalive_msec = now
				_ws.send_text("PING_ROOM")
		WebSocketPeer.STATE_CLOSED:
			var was_connected: bool = _connected
			var close_code: int = _ws.get_close_code()
			var close_reason: String = _ws.get_close_reason()
			close()
			if was_connected:
				call_deferred("_emit_peer_left", "OPPONENT DISCONNECTED")
			else:
				var msg: String = (
					close_reason if close_reason != "" else ("CANNOT REACH RELAY (%d)" % close_code)
				)
				call_deferred("_emit_connection_failed", msg)


func _poll_udp() -> void:
	_peer.poll()
	if _peer == null:
		return

	_flush_outbox()
	while _peer != null and _peer.get_available_packet_count() > 0:
		# get_packet_peer() нужно вызывать ДО get_packet() — он возвращает отправителя следующего пакета.
		var sender: int = _peer.get_packet_peer()
		var bytes: PackedByteArray = _peer.get_packet()
		_handle_packet(sender, bytes)
	if _peer == null:
		return

	if not is_host and not _connected and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		call_deferred("_emit_connection_failed", "CANNOT CONNECT  •  CHECK IP / PORT / FIREWALL")
		close()
		return

	if _connected:
		_maybe_send_ping(Time.get_ticks_msec())


func _maybe_send_ping(now: int) -> void:
	if now - _last_ping_sent_msec < PING_INTERVAL_MSEC:
		return
	_last_ping_sent_msec = now
	var buf: StreamPeerBuffer = StreamPeerBuffer.new()
	buf.put_u8(PacketType.PING)
	buf.put_u32(now & 0xFFFFFFFF)
	_send(buf.data_array, false)


func _handle_ws_control(msg: String) -> void:
	if msg.begins_with("ROOM:"):
		current_room_code = msg.substr(5).strip_edges()
		room_created.emit(current_room_code)
	elif msg == "PAIRED":
		if _connected:
			return
		_remote_peer_id = 1
		_connected = true
		_last_ping_sent_msec = 0
		peer_joined.emit()
	elif msg == "PEER_LEFT":
		_connected = false
		close()
		call_deferred("_emit_peer_left", "OPPONENT DISCONNECTED")
	elif msg.begins_with("ERR:"):
		var reason: String = msg.substr(4).strip_edges()
		close()
		call_deferred("_emit_connection_failed", reason if reason != "" else "RELAY ERROR")
	elif msg == "PONG_ROOM":
		pass


## --- Отправка сообщений ---

func send_hello(fighter_index: int, use_alt: bool) -> void:
	var buf: StreamPeerBuffer = StreamPeerBuffer.new()
	buf.put_u8(PacketType.HELLO)
	buf.put_u16(PROTOCOL_VERSION)
	buf.put_u8(fighter_index)
	buf.put_u8(1 if use_alt else 0)
	_send(buf.data_array, true)


func send_start(p1_index: int, p2_index: int, p1_alt: bool, p2_alt: bool, input_delay: int, sim_ping_ms: int, stage_index: int) -> void:
	var buf: StreamPeerBuffer = StreamPeerBuffer.new()
	buf.put_u8(PacketType.START)
	buf.put_u8(p1_index)
	buf.put_u8(p2_index)
	buf.put_u8(1 if p1_alt else 0)
	buf.put_u8(1 if p2_alt else 0)
	buf.put_u8(input_delay)
	buf.put_u16(clampi(sim_ping_ms, 0, 2000))
	buf.put_u8(clampi(stage_index, 0, 255))
	_send(buf.data_array, true)


## Формат INPUT: [type u8][epoch u8][ack s32][sender_frame s32][advantage s8][start_frame s32][count u8][held u16 × count]
func send_inputs(
	epoch: int,
	ack_frame: int,
	sender_frame: int,
	advantage: int,
	start_frame: int,
	helds: PackedInt32Array
) -> void:
	var buf: StreamPeerBuffer = StreamPeerBuffer.new()
	buf.put_u8(PacketType.INPUT)
	buf.put_u8(epoch & 0xFF)
	buf.put_32(ack_frame)
	buf.put_32(sender_frame)
	buf.put_8(clampi(advantage, -127, 127))
	buf.put_32(start_frame)
	buf.put_u8(helds.size())
	for held: int in helds:
		buf.put_u16(held & 0xFFFF)
	_send(buf.data_array, false)


func send_state_hash(epoch: int, frame: int, hash32: int) -> void:
	var buf: StreamPeerBuffer = StreamPeerBuffer.new()
	buf.put_u8(PacketType.STATE_HASH)
	buf.put_u8(epoch & 0xFF)
	buf.put_32(frame)
	buf.put_u32(hash32 & 0xFFFFFFFF)
	_send(buf.data_array, true)


func send_rematch() -> void:
	_send(_build_simple(PacketType.REMATCH), true)


## --- Забор входящих данных (вызывает RollbackNetManager) ---

func take_input_packets() -> Array[InputPacket]:
	var out: Array[InputPacket] = _input_inbox.duplicate()
	_input_inbox.clear()
	return out


func take_hash_reports() -> Array[HashReport]:
	var out: Array[HashReport] = _hash_inbox.duplicate()
	_hash_inbox.clear()
	return out


func take_rematch_requests() -> int:
	var count: int = _rematch_requests
	_rematch_requests = 0
	return count


func clear_game_queues() -> void:
	_input_inbox.clear()
	_hash_inbox.clear()
	_rematch_requests = 0


## --- Внутренняя кухня ---

func _bind_peer_signals() -> void:
	_peer.peer_connected.connect(_on_peer_connected)
	_peer.peer_disconnected.connect(_on_peer_disconnected)


func _on_peer_connected(id: int) -> void:
	if _connected:
		return
	_remote_peer_id = id
	_connected = true
	_last_ping_sent_msec = 0
	peer_joined.emit()


func _on_peer_disconnected(id: int) -> void:
	if id != _remote_peer_id:
		return
	_connected = false
	call_deferred("_emit_peer_left", "OPPONENT DISCONNECTED")


## Сигналы отключения шлем отложенно (call_deferred), чтобы обработчик не закрыл сокет
## прямо посреди цикла poll() или кадра Rollback-симуляции.
func _emit_peer_left(reason: String) -> void:
	peer_left.emit(reason)


func _emit_connection_failed(reason: String) -> void:
	connection_failed.emit(reason)


func _send(bytes: PackedByteArray, reliable: bool) -> void:
	if (_peer == null and _ws == null) or not _connected:
		return
	if simulated_ping_ms <= 0:
		_raw_send(bytes, reliable)
		return

	var one_way: float = float(simulated_ping_ms) * 0.5
	# Джиттер (±20%) только у ненадежных пакетов — они могут прийти не по порядку, Rollback это переживет.
	var jitter: float = 0.0 if reliable else randf_range(-0.2, 0.2) * one_way
	var pkt: DelayedPacket = DelayedPacket.new()
	pkt.deliver_at_msec = Time.get_ticks_msec() + int(one_way + jitter)
	pkt.data = bytes
	pkt.reliable = reliable
	_outbox.append(pkt)


func _flush_outbox() -> void:
	if _outbox.is_empty():
		return
	var now: int = Time.get_ticks_msec()
	var i: int = 0
	while i < _outbox.size():
		var pkt: DelayedPacket = _outbox[i]
		if pkt.deliver_at_msec <= now:
			_raw_send(pkt.data, pkt.reliable)
			_outbox.remove_at(i)
		else:
			i += 1


func _raw_send(bytes: PackedByteArray, reliable: bool) -> void:
	if _ws != null:
		if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_ws.put_packet(bytes)
		return
	if _peer == null:
		return
	_peer.transfer_channel = 0
	_peer.transfer_mode = (
		MultiplayerPeer.TRANSFER_MODE_RELIABLE
		if reliable
		else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	)
	_peer.set_target_peer(_remote_peer_id if _remote_peer_id > 0 else MultiplayerPeer.TARGET_PEER_BROADCAST)
	_peer.put_packet(bytes)


func _build_simple(kind: PacketType) -> PackedByteArray:
	var buf: StreamPeerBuffer = StreamPeerBuffer.new()
	buf.put_u8(kind)
	return buf.data_array


func _handle_packet(sender: int, bytes: PackedByteArray) -> void:
	if bytes.is_empty():
		return
	if _remote_peer_id != 0 and sender != _remote_peer_id:
		return

	var buf: StreamPeerBuffer = StreamPeerBuffer.new()
	buf.data_array = bytes
	var kind: int = buf.get_u8()

	match kind:
		PacketType.HELLO:
			var version: int = buf.get_u16()
			var fighter_index: int = buf.get_u8()
			var use_alt: bool = buf.get_u8() != 0
			if version != PROTOCOL_VERSION:
				_connected = false
				call_deferred("_emit_peer_left", "PROTOCOL MISMATCH (v%d vs v%d)" % [version, PROTOCOL_VERSION])
				return
			hello_received.emit(fighter_index, use_alt)

		PacketType.START:
			var p1_index: int = buf.get_u8()
			var p2_index: int = buf.get_u8()
			var p1_alt: bool = buf.get_u8() != 0
			var p2_alt: bool = buf.get_u8() != 0
			var delay: int = buf.get_u8()
			var sim_ping: int = buf.get_u16()
			var stage_index: int = buf.get_u8() if buf.get_available_bytes() > 0 else 0
			start_received.emit(p1_index, p2_index, p1_alt, p2_alt, delay, sim_ping, stage_index)

		PacketType.INPUT:
			var pkt: InputPacket = InputPacket.new()
			pkt.epoch = buf.get_u8()
			pkt.ack_frame = buf.get_32()
			pkt.sender_frame = buf.get_32()
			pkt.sender_advantage = buf.get_8()
			pkt.start_frame = buf.get_32()
			var count: int = buf.get_u8()
			pkt.helds.resize(count)
			for i: int in range(count):
				pkt.helds[i] = buf.get_u16()
			_input_inbox.append(pkt)
			if _input_inbox.size() > MAX_INBOX_PACKETS:
				_input_inbox.remove_at(0)

		PacketType.STATE_HASH:
			var report: HashReport = HashReport.new()
			report.epoch = buf.get_u8()
			report.frame = buf.get_32()
			report.hash_value = buf.get_u32()
			_hash_inbox.append(report)
			if _hash_inbox.size() > MAX_INBOX_PACKETS:
				_hash_inbox.remove_at(0)

		PacketType.PING:
			var stamp: int = buf.get_u32()
			var reply: StreamPeerBuffer = StreamPeerBuffer.new()
			reply.put_u8(PacketType.PONG)
			reply.put_u32(stamp)
			_send(reply.data_array, false)

		PacketType.PONG:
			var echoed: int = buf.get_u32()
			var now32: int = Time.get_ticks_msec() & 0xFFFFFFFF
			var sample: float = float((now32 - echoed) & 0xFFFFFFFF)
			if sample < 5000.0:
				_rtt_ms = sample if _rtt_ms <= 0.0 else lerpf(_rtt_ms, sample, 0.2)

		PacketType.REMATCH:
			_rematch_requests += 1

		PacketType.BYE:
			_connected = false
			call_deferred("_emit_peer_left", "OPPONENT LEFT THE MATCH")
