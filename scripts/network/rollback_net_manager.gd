class_name RollbackNetManager
extends RefCounted
## Rollback Netcode в стиле GGPO для ONLINE VERSUS (создается MatchController на время онлайн-матча).
##
## Главная идея (см. docs/03_gamedev_cookbook/multiplayer_prep.md, раздел 6):
## 1. Input Delay: свой ввод с кадра T применяется на кадре T + input_delay (2 кадра ≈ 33 мс)
##    — у пакета есть фора, и на LAN откатов почти не бывает.
## 2. Prediction: если ввод соперника для кадра еще не пришел — считаем, что он держит те же кнопки,
##    что и в последнем подтвержденном кадре, и симулируем дальше БЕЗ ожидания.
## 3. Rollback: когда реальный ввод пришел и он отличается от предсказанного —
##    загружаем снапшот того кадра и тихо (CombatEvents.is_resimulating = true) пересчитываем
##    все кадры до текущего за один _physics_process.
## 4. Stall + Time Sync: если предсказываем дальше MAX_PREDICTION_FRAMES — ждем; если мы
##    обгоняем соперника по кадрам — изредка пропускаем 1 кадр, чтобы выровнять часы.
## 5. Desync Detection: раз в 30 подтвержденных кадров обмениваемся хэшами состояния мира.

const INPUT_RING: int = 256
const SNAPSHOT_RING: int = 64
const MAX_PREDICTION_FRAMES: int = 20
const MAX_INPUTS_PER_PACKET: int = 64
const HASH_CHECK_INTERVAL: int = 30
const STATS_INTERVAL: int = 15
const TIME_SYNC_THRESHOLD: float = 4.0
const TIME_SYNC_COOLDOWN: int = 24
const WAITING_STALL_TICKS: int = 20
const NO_ROLLBACK: int = 1 << 30

var local_player_id: int = 1
var input_delay: int = 2
## Номер «эпохи» матча: растет на каждом реванше, чтобы старые пакеты прошлого матча игнорировались.
var epoch: int = 0

var _controller: MatchController
var _transport: ENetTransport

var _frame: int = 0
var _latest_local_frame: int = -1
var _remote_confirmed_frame: int = -1
var _local_acked_frame: int = -1
var _rollback_from: int = NO_ROLLBACK

## Кольцевые буферы на 256 кадров (тег = номер кадра, -1 = пусто).
var _local_held: PackedInt32Array = PackedInt32Array()
var _local_tag: PackedInt32Array = PackedInt32Array()
var _remote_held: PackedInt32Array = PackedInt32Array()
var _remote_tag: PackedInt32Array = PackedInt32Array()
var _used_remote_held: PackedInt32Array = PackedInt32Array()
var _used_remote_tag: PackedInt32Array = PackedInt32Array()
var _hashes: PackedInt64Array = PackedInt64Array()
var _hash_tag: PackedInt32Array = PackedInt32Array()
## Снапшоты мира за последние 32 кадра (откат глубже 8 кадров невозможен по построению).
var _snapshots: Array[Dictionary] = []
var _snapshot_tag: PackedInt32Array = PackedInt32Array()

var _final_hashes: Dictionary[int, int] = {}
var _pending_remote_hashes: Dictionary[int, int] = {}
var _last_hash_sent_frame: int = 0
var _hash_checks_passed: int = 0
var _desynced: bool = false
var _desync_frame: int = -1

var _remote_reported_frame: int = 0
var _remote_reported_adv: int = 0
var _local_adv: int = 0
var _smoothed_diff_adv: float = 0.0
var _time_sync_cooldown: int = 0
var _last_ws_sent_frame: int = -1

var _last_rollback_depth: int = 0
var _max_rollback_depth: int = 0
var _total_rollbacks: int = 0
var _stall_streak: int = 0
var _stats_counter: int = 0

var _local_rematch: bool = false
var _remote_rematch: bool = false


func _init(controller: MatchController, transport: ENetTransport, p_local_player_id: int, p_input_delay: int) -> void:
	_controller = controller
	_transport = transport
	local_player_id = p_local_player_id
	input_delay = clampi(p_input_delay, 0, 10)

	_local_held.resize(INPUT_RING)
	_local_tag.resize(INPUT_RING)
	_remote_held.resize(INPUT_RING)
	_remote_tag.resize(INPUT_RING)
	_used_remote_held.resize(INPUT_RING)
	_used_remote_tag.resize(INPUT_RING)
	_hashes.resize(INPUT_RING)
	_hash_tag.resize(INPUT_RING)
	_snapshots.resize(SNAPSHOT_RING)
	_snapshot_tag.resize(SNAPSHOT_RING)
	reset_for_match()


## Сбрасывает все буферы к кадру 0 (старт матча или реванш). Эпоха сохраняется.
func reset_for_match() -> void:
	_frame = 0
	_remote_confirmed_frame = -1
	_local_acked_frame = -1
	_rollback_from = NO_ROLLBACK
	_local_tag.fill(-1)
	_remote_tag.fill(-1)
	_used_remote_tag.fill(-1)
	_hash_tag.fill(-1)
	_snapshot_tag.fill(-1)
	_final_hashes.clear()
	_pending_remote_hashes.clear()
	_last_hash_sent_frame = 0
	_hash_checks_passed = 0
	_desynced = false
	_desync_frame = -1
	_remote_reported_frame = 0
	_remote_reported_adv = 0
	_local_adv = 0
	_smoothed_diff_adv = 0.0
	_time_sync_cooldown = 0
	_last_ws_sent_frame = -1
	_last_rollback_depth = 0
	_max_rollback_depth = 0
	_total_rollbacks = 0
	_stall_streak = 0
	_stats_counter = STATS_INTERVAL - 1
	_local_rematch = false
	_remote_rematch = false

	# Первые input_delay кадров у обеих сторон — «пустой» ввод (боец просто стоит).
	for f: int in range(input_delay):
		_store_local(f, InputFrame.ButtonFlag.NONE)
	_latest_local_frame = input_delay - 1


## Главный цикл: вызывается из MatchController._physics_process ровно 1 раз за тик (60 Гц).
func advance(local_raw_held: int) -> void:
	_transport.poll()
	if _consume_incoming():
		return

	_apply_pending_rollback()

	var can_advance: bool = (_frame - _remote_confirmed_frame) <= MAX_PREDICTION_FRAMES
	_update_frame_advantage()
	if can_advance and _needs_time_sync_pause():
		can_advance = false

	if can_advance:
		_stall_streak = 0
		var local_frame: int = _frame + input_delay
		_store_local(local_frame, local_raw_held)
		_latest_local_frame = local_frame
		_simulate_frame(_frame)
		_frame += 1
	else:
		_stall_streak += 1

	_send_local_inputs()
	_exchange_state_hashes()
	_emit_stats()


func request_rematch() -> void:
	if _local_rematch:
		return
	_local_rematch = true
	_transport.send_rematch()
	CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
	CombatEvents.status_toast_requested.emit("REMATCH REQUESTED  •  WAITING FOR OPPONENT...", "")


func is_desynced() -> bool:
	return _desynced


## --- Прием данных ---

func _consume_incoming() -> bool:
	for pkt: ENetTransport.InputPacket in _transport.take_input_packets():
		_ingest_input_packet(pkt)
	for report: ENetTransport.HashReport in _transport.take_hash_reports():
		_ingest_hash_report(report)

	if _transport.take_rematch_requests() > 0 and not _remote_rematch:
		_remote_rematch = true
		if not _local_rematch:
			CombatEvents.status_toast_requested.emit("OPPONENT WANTS A REMATCH!  •  PRESS REMATCH", "")

	if _local_rematch and _remote_rematch:
		epoch = (epoch + 1) % 256
		# restart_match() сам вызовет reset_for_match() у этого менеджера.
		_controller.restart_match()
		CombatEvents.status_toast_requested.emit("REMATCH!  •  ROUND 1", "")
		return true
	return false


func _ingest_input_packet(pkt: ENetTransport.InputPacket) -> void:
	if pkt.epoch != epoch:
		return
	if pkt.ack_frame > _local_acked_frame:
		_local_acked_frame = pkt.ack_frame
	if pkt.sender_frame >= _remote_reported_frame:
		_remote_reported_frame = pkt.sender_frame
		_remote_reported_adv = pkt.sender_advantage

	for i: int in range(pkt.helds.size()):
		var f: int = pkt.start_frame + i
		if f <= _remote_confirmed_frame:
			continue
		if f >= _frame + INPUT_RING - MAX_INPUTS_PER_PACKET:
			break
		var idx: int = f % INPUT_RING
		if _remote_tag[idx] == f:
			continue
		var held: int = pkt.helds[i]
		_remote_tag[idx] = f
		_remote_held[idx] = held
		# Этот кадр уже был просчитан с предсказанием — если угадали неверно, планируем откат!
		if f < _frame and (_used_remote_tag[idx] != f or _used_remote_held[idx] != held):
			_rollback_from = mini(_rollback_from, f)

	while true:
		var next: int = _remote_confirmed_frame + 1
		if _remote_tag[next % INPUT_RING] != next:
			break
		_remote_confirmed_frame = next


func _ingest_hash_report(report: ENetTransport.HashReport) -> void:
	if report.epoch != epoch:
		return
	if _final_hashes.has(report.frame):
		_compare_hash(report.frame, report.hash_value)
	else:
		_pending_remote_hashes[report.frame] = report.hash_value
		if _pending_remote_hashes.size() > 64:
			var oldest_key: int = int(_pending_remote_hashes.keys()[0])
			_pending_remote_hashes.erase(oldest_key)


## --- Симуляция и откат ---

func _apply_pending_rollback() -> void:
	if _rollback_from >= _frame:
		_rollback_from = NO_ROLLBACK
		return

	var start: int = _rollback_from
	_rollback_from = NO_ROLLBACK
	var sidx: int = start % SNAPSHOT_RING
	if _snapshot_tag[sidx] != start:
		_flag_desync(start, "snapshot for rollback is lost")
		return

	var prev_phase: CombatConstants.MatchPhase = _controller.get_phase()
	var prev_resim: bool = CombatEvents.is_resimulating
	CombatEvents.is_resimulating = true
	_controller.load_state(_snapshots[sidx])
	for f: int in range(start, _frame):
		_simulate_frame(f)
	CombatEvents.is_resimulating = prev_resim

	var depth: int = _frame - start
	_last_rollback_depth = depth
	_max_rollback_depth = maxi(_max_rollback_depth, depth)
	_total_rollbacks += 1
	# HP-бары, таймер и баннеры фаз могли измениться внутри тихого пересчета — синхронизируем HUD.
	_controller.present_after_rollback(prev_phase)


func _simulate_frame(f: int) -> void:
	var sidx: int = f % SNAPSHOT_RING
	_snapshots[sidx] = _controller.save_state()
	_snapshot_tag[sidx] = f

	var idx: int = f % INPUT_RING
	_hashes[idx] = _controller.compute_state_hash()
	_hash_tag[idx] = f

	var local_now: int = _get_local(f)
	var local_prev: int = _get_local(f - 1)
	var remote_now: int = _predict_remote(f)
	var remote_prev: int = _get_used_remote(f - 1)
	_used_remote_held[idx] = remote_now
	_used_remote_tag[idx] = f

	# just_pressed выводим из последовательности held — на обеих машинах он получится одинаковым.
	var tick: int = _controller.get_current_tick()
	var local_in: InputFrame = InputFrame.new(local_now, local_now & ~local_prev, tick)
	var remote_in: InputFrame = InputFrame.new(remote_now, remote_now & ~remote_prev, tick)
	if local_player_id == 1:
		_controller.simulate_tick(local_in, remote_in)
	else:
		_controller.simulate_tick(remote_in, local_in)


func _store_local(f: int, held: int) -> void:
	var idx: int = f % INPUT_RING
	_local_held[idx] = held
	_local_tag[idx] = f


func _get_local(f: int) -> int:
	if f < 0:
		return InputFrame.ButtonFlag.NONE
	var idx: int = f % INPUT_RING
	return _local_held[idx] if _local_tag[idx] == f else InputFrame.ButtonFlag.NONE


## Предсказание: реальный ввод, если он уже пришел, иначе — кнопки последнего подтвержденного кадра.
func _predict_remote(f: int) -> int:
	var idx: int = f % INPUT_RING
	if _remote_tag[idx] == f:
		return _remote_held[idx]
	if _remote_confirmed_frame >= 0:
		var cidx: int = _remote_confirmed_frame % INPUT_RING
		if _remote_tag[cidx] == _remote_confirmed_frame:
			return _remote_held[cidx]
	return InputFrame.ButtonFlag.NONE


func _get_used_remote(f: int) -> int:
	if f < 0:
		return InputFrame.ButtonFlag.NONE
	var idx: int = f % INPUT_RING
	return _used_remote_held[idx] if _used_remote_tag[idx] == f else InputFrame.ButtonFlag.NONE


## --- Синхронизация часов (Frame Advantage) ---

func _update_frame_advantage() -> void:
	var frame_ms: float = 1000.0 / float(CombatConstants.PHYSICS_FPS)
	var half_rtt_frames: int = int(round(_transport.get_rtt_ms() * 0.5 / frame_ms))
	var remote_estimate: int = _remote_reported_frame + half_rtt_frames
	_local_adv = _frame - remote_estimate
	_smoothed_diff_adv = lerpf(_smoothed_diff_adv, float(_local_adv - _remote_reported_adv), 0.2)


func _needs_time_sync_pause() -> bool:
	if _time_sync_cooldown > 0:
		_time_sync_cooldown -= 1
		return false
	if _remote_confirmed_frame < 0 or _frame <= 30:
		return false
	# Если мы стабильно впереди соперника (со сглаживанием TCP-джиттера) — пропускаем 1 кадр.
	if _smoothed_diff_adv >= TIME_SYNC_THRESHOLD:
		_time_sync_cooldown = TIME_SYNC_COOLDOWN
		_smoothed_diff_adv *= 0.5
		return true
	return false


## --- Отправка ---

func _send_local_inputs() -> void:
	if not _transport.is_peer_connected():
		return
	var use_stream: bool = _transport.is_reliable_stream()
	var start: int = (
		(maxi(_last_ws_sent_frame, 0) if _last_ws_sent_frame >= 0 else 0)
		if use_stream
		else maxi(_local_acked_frame + 1, 0)
	)
	var count: int = clampi(_latest_local_frame - start + 1, 0, MAX_INPUTS_PER_PACKET)
	var helds: PackedInt32Array = PackedInt32Array()
	helds.resize(count)
	for i: int in range(count):
		helds[i] = _get_local(start + i)
	if use_stream:
		_last_ws_sent_frame = _latest_local_frame
	_transport.send_inputs(epoch, _remote_confirmed_frame, _frame, _local_adv, start, helds)


func _exchange_state_hashes() -> void:
	# Кадр f «окончательный», когда все вводы соперника до f - 1 подтверждены.
	var final_limit: int = mini(_remote_confirmed_frame + 1, _frame - 1)
	if final_limit < HASH_CHECK_INTERVAL:
		return
	var check_frame: int = final_limit - (final_limit % HASH_CHECK_INTERVAL)
	if check_frame <= _last_hash_sent_frame:
		return
	var idx: int = check_frame % INPUT_RING
	if _hash_tag[idx] != check_frame:
		return

	_last_hash_sent_frame = check_frame
	var hash32: int = _hashes[idx] & 0xFFFFFFFF
	_final_hashes[check_frame] = hash32
	_transport.send_state_hash(epoch, check_frame, hash32)

	if _pending_remote_hashes.has(check_frame):
		_compare_hash(check_frame, _pending_remote_hashes[check_frame])
		_pending_remote_hashes.erase(check_frame)

	var oldest_allowed: int = check_frame - HASH_CHECK_INTERVAL * 20
	for raw_key: Variant in _final_hashes.keys():
		var key: int = int(raw_key)
		if key < oldest_allowed:
			_final_hashes.erase(key)


func _compare_hash(frame: int, remote_hash: int) -> void:
	var mine: int = int(_final_hashes.get(frame, -1))
	if mine == remote_hash:
		_hash_checks_passed += 1
	else:
		_flag_desync(frame, "hash 0x%08X != remote 0x%08X" % [mine, remote_hash])


func _flag_desync(frame: int, reason: String) -> void:
	if _desynced:
		return
	_desynced = true
	_desync_frame = frame
	push_error("[RollbackNetManager] DESYNC at frame %d: %s" % [frame, reason])
	CombatEvents.status_toast_requested.emit("DESYNC DETECTED @ FRAME %d" % frame, "")


func _emit_stats() -> void:
	_stats_counter += 1
	if _stats_counter < STATS_INTERVAL:
		return
	_stats_counter = 0

	var sync_text: String = (
		"DESYNC @%d" % _desync_frame
		if _desynced
		else "SYNC OK %d" % _hash_checks_passed
	)
	var wait_text: String = "  •  WAITING..." if _stall_streak > WAITING_STALL_TICKS else ""
	var line: String = "P%d  •  PING %d ms  •  DELAY %df  •  RB %df (MAX %d)  •  ADV %+d  •  %s%s" % [
		local_player_id,
		int(round(_transport.get_rtt_ms())),
		input_delay,
		_last_rollback_depth,
		_max_rollback_depth,
		_local_adv,
		sync_text,
		wait_text,
	]
	CombatEvents.net_stats_updated.emit(line, _desynced)
