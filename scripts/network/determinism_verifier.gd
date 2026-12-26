class_name DeterminismVerifier
extends RefCounted
## Автоматический верификатор детерминизма и Rollback-откатов (запускается клавишей [3] в бою).
##
## Прогоняет 3600 тиков симуляции в фоновом режиме (CombatEvents.is_resimulating = true),
## сохраняя и восстанавливая текущий бой игрока без единого звука или мерцания на экране:
## 1. Run A (Эталон): 1200 тиков (20 сек) боя двух ботов SENIOR с записью вводов и хэшей каждого тика.
## 2. Run B (Linear Replay): повтор 1200 тиков с нуля по записанным InputFrame -> сверка хэшей 1:1.
## 3. Run C (Rollback Torture Test): 150 принудительных откатов на 7 кадров назад после заведомо
##    ложных предсказаний ввода (прыжки, блоки, удары) -> сверка хэшей каждого тика с Эталоном!

const TOTAL_TICKS: int = 1200
const ROLLBACK_CHUNK: int = 8
const ROLLBACK_DEPTH: int = 7


static func run_suite(controller: MatchController) -> Dictionary:
	var start_usec: int = Time.get_ticks_usec()
	var live_snap: Dictionary = controller.save_state()
	var session: GameSession = controller.get_current_session()
	var prev_mode: GameSession.GameMode = session.mode
	var prev_resim: bool = CombatEvents.is_resimulating

	CombatEvents.is_resimulating = true
	session.mode = GameSession.GameMode.VERSUS_LOCAL

	controller.prepare_determinism_test_arena()
	var initial_snap: Dictionary = controller.save_state()
	var initial_hash: int = controller.compute_state_hash()

	var rec_p1: Array[InputFrame] = []
	var rec_p2: Array[InputFrame] = []
	var ref_hashes: PackedInt64Array = PackedInt64Array()
	ref_hashes.resize(TOTAL_TICKS)

	# --- RUN A: Эталонная симуляция (2 агрессивных бота SENIOR на решающем раунде) ---
	var bot_p1: AIInputProvider = AIInputProvider.new(
		controller.fighter_p1, controller.fighter_p2, controller, GameSession.AIDifficulty.HARD, 777001
	)
	var bot_p2: AIInputProvider = AIInputProvider.new(
		controller.fighter_p2, controller.fighter_p1, controller, GameSession.AIDifficulty.HARD, 777002
	)

	for i: int in range(TOTAL_TICKS):
		var tick_now: int = controller.get_current_tick()
		var in1: InputFrame = bot_p1.poll(tick_now)
		var in2: InputFrame = bot_p2.poll(tick_now)
		rec_p1.append(InputFrame.new(in1.held, in1.just_pressed, in1.tick))
		rec_p2.append(InputFrame.new(in2.held, in2.just_pressed, in2.tick))
		controller.simulate_tick(in1, in2)
		ref_hashes[i] = controller.compute_state_hash()

	var passed: bool = true
	var error_msg: String = ""
	var rollback_count: int = 0

	# --- RUN B: Линейный Replay с нулевого снапшота ---
	controller.load_state(initial_snap)
	if controller.compute_state_hash() != initial_hash:
		passed = false
		error_msg = "Initial load_state hash mismatch!"

	if passed:
		for i: int in range(TOTAL_TICKS):
			controller.simulate_tick(rec_p1[i], rec_p2[i])
			var h_replay: int = controller.compute_state_hash()
			if h_replay != ref_hashes[i]:
				passed = false
				error_msg = "Linear Replay desync at tick %d (0x%08X != 0x%08X)" % [
					i + 1, h_replay & 0xFFFFFFFF, ref_hashes[i] & 0xFFFFFFFF
				]
				break

	# --- RUN C: Стресс-тест Rollback (150 откатов по 7 кадров с ложным предсказанием P2) ---
	if passed:
		controller.load_state(initial_snap)
		var prev_fake_held: int = 0
		for chunk_start: int in range(0, TOTAL_TICKS, ROLLBACK_CHUNK):
			var chunk_snap: Dictionary = controller.save_state()

			# 1. Прогоняем 7 кадров с заведомо НЕВЕРНЫМ предсказанием (провоцируем ложные прыжки, удары, блоки и Суперы).
			var chunk_idx: int = chunk_start / ROLLBACK_CHUNK
			var fake_held: int = 0
			if (chunk_idx % 3) == 0:
				fake_held = InputFrame.ButtonFlag.UP | InputFrame.ButtonFlag.RIGHT | InputFrame.ButtonFlag.HP
			elif (chunk_idx % 3) == 1:
				fake_held = InputFrame.ButtonFlag.DOWN | InputFrame.ButtonFlag.LEFT | InputFrame.ButtonFlag.LK | InputFrame.ButtonFlag.BLK
			else:
				fake_held = InputFrame.ButtonFlag.HP | InputFrame.ButtonFlag.LP
			var pred_steps: int = mini(ROLLBACK_DEPTH, TOTAL_TICKS - chunk_start)
			for k: int in range(pred_steps):
				var idx: int = chunk_start + k
				var fake_jp: int = fake_held & ~prev_fake_held
				prev_fake_held = fake_held
				var fake_in2: InputFrame = InputFrame.new(fake_held, fake_jp, rec_p2[idx].tick)
				controller.simulate_tick(rec_p1[idx], fake_in2)

			# 2. Откатываем мир на 7 кадров назад и пересчитываем с истинными вводами!
			controller.load_state(chunk_snap)
			rollback_count += 1

			var chunk_end: int = mini(chunk_start + ROLLBACK_CHUNK, TOTAL_TICKS)
			for idx: int in range(chunk_start, chunk_end):
				controller.simulate_tick(rec_p1[idx], rec_p2[idx])
				var h_rb: int = controller.compute_state_hash()
				if h_rb != ref_hashes[idx]:
					passed = false
					error_msg = "Rollback desync at tick %d after RB #%d (0x%08X != 0x%08X)" % [
						idx + 1, rollback_count, h_rb & 0xFFFFFFFF, ref_hashes[idx] & 0xFFFFFFFF
					]
					break
			if not passed:
				break

	var final_hash: int = ref_hashes[TOTAL_TICKS - 1] if TOTAL_TICKS > 0 else initial_hash

	# Восстанавливаем живой матч игрока в точности до пикселя.
	session.mode = prev_mode
	controller.load_state(live_snap)
	CombatEvents.is_resimulating = prev_resim
	controller.sync_hud_state()

	var elapsed_ms: float = float(Time.get_ticks_usec() - start_usec) / 1000.0
	if passed:
		print(
			"[DeterminismVerifier] PASS [OK] | %d ticks x3 | %d x %df rollbacks | Hash: 0x%08X | %.1f ms" % [
				TOTAL_TICKS, rollback_count, ROLLBACK_DEPTH, final_hash & 0xFFFFFFFF, elapsed_ms
			]
		)
	else:
		push_error("[DeterminismVerifier] FAIL [X] | " + error_msg)

	return {
		"passed": passed,
		"ticks": TOTAL_TICKS,
		"rollbacks": rollback_count,
		"final_hash": final_hash,
		"elapsed_ms": elapsed_ms,
		"error": error_msg,
	}
