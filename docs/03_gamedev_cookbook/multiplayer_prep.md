# 03. Multiplayer Prep — Детерминизм и подготовка к онлайну

В сетевых файтингах стандартом индустрии является **Rollback Netcode** (GGPO-подход) или на первых порах **Input Delay Lockstep**. Оба подхода требуют одного и того же фундамента: **детерминированной симуляции по тикам**, полностью отделенной от рендера и локальной клавиатуры.

Этот документ фиксирует чеклист правил, соблюдая которые мы сможем подключить сетевую игру на Этапе 2 **без переписывания бойцов, FSM и боевки**.

---

## 1. Главная формула детерминизма

$$State_{t+1} = F(State_t,\; Input_{P1, t},\; Input_{P2, t})$$

Если на двух компьютерах (Клиент A и Клиент B) стартовое состояние $State_0$ одинаково и на каждый тик $t$ приходят одинаковые пары $(Input_{P1, t}, Input_{P2, t})$, то состояние бойцов на тике $t = 10000$ должно совпасть **до пикселя и до единицы HP**.

---

## 2. Чеклист правил детерминизма (Делай / Не делай)

| Нельзя (ломает синхронизацию) | Нужно (детерминированно) |
|---|---|
| `await get_tree().create_timer(0.5).timeout` | Счетчик кадров: `_remaining_ticks -= 1` внутри `step()` |
| Использование `delta` для таймеров (`t += delta`) | Фиксированный `FIXED_DT: float = 1.0 / 60.0` и целочисленные тики `int` |
| Чтение `Input.is_action_pressed()` внутри `Fighter` | Получение `InputFrame` аргументом метода `fighter.step(input_frame)` |
| Глобальный `randf()` / `randi()` в боевой логике | Никакой случайности в боевке (или единый `RandomNumberGenerator` с общим сидом) |
| Логика в `_process(delta)` (зависит от FPS монитора) | Вся боевая логика строго в `MatchController.simulate_tick()` из `_physics_process` |
| Порядок выполнения зависит от порядка узлов в сцене | `MatchController` сам вызывает `p1.step()`, `p2.step()`, затем `resolve_collisions()` в фиксированном порядке |
| Анимация управляет хитбоксами через `AnimationPlayer` keyframe-вызовы | **Логика управляет анимацией**, а не наоборот! Хитбокс включается по `state_frame` из `MoveData`, а `AnimationPlayer` лишь синхронизируется с кадром. |

> **Почему правило «Логика управляет анимацией» так важно?**
> `AnimationPlayer` в Godot работает на вещественном времени (`float` секунды) и зависит от `delta`. Если хитбокс включает `AnimationPlayer`, на одном ПК он может сработать на 5-м тике, а на другом на 6-м. Если же `AttackState` сам считает `state_frame == startup_frames` и принудительно выставляет кадр спрайта — рассинхрон невозможен!

---

## 3. Архитектура «Единого Тика» (`MatchController`)

Бойцы **не используют** собственный `_physics_process`! Вместо этого единственный цикл живет в `MatchController`:

```gdscript
# MatchController._physics_process(_delta: float) -> void:
func _physics_process(_delta: float) -> void:
	var p1_input: InputFrame = _p1_provider.get_input(_current_tick)
	var p2_input: InputFrame = _p2_provider.get_input(_current_tick)
	simulate_tick(p1_input, p2_input)

func simulate_tick(p1_input: InputFrame, p2_input: InputFrame) -> void:
	_current_tick += 1
	# 1. Записываем вводы в буферы (даже во время Hitstop!)
	fighter_p1.record_input(p1_input)
	fighter_p2.record_input(p2_input)

	# 2. Проверяем Hitstop
	if _hitstop_frames > 0:
		_hitstop_frames -= 1
		return

	# 3. Шаг обоих бойцов (FSM + движение)
	fighter_p1.step(p1_input, _match_phase)
	fighter_p2.step(p2_input, _match_phase)

	# 4. Шаг снарядов
	_step_projectiles()

	# 5. Разрешение Pushbox (раздвижение тел + границы арены)
	_resolve_pushboxes()

	# 6. Автоповорот лицом друг к другу
	_update_auto_facing()

	# 7. Симметричная проверка Hitbox <-> Hurtbox (честный Trade!)
	_resolve_combat_hits()

	# 8. Проверка таймера раунда, KO и "Finish Him!"
	_step_match_rules()
```

### Посмотри, насколько чистой становится эта архитектура!
- **Локальный PvP (Этап 1):** `_p1_provider` и `_p2_provider` — два экземпляра `LocalInputProvider` с разными префиксами (`p1_`, `p2_`).
- **Режим Тренировки / Боты:** `_p2_provider` заменяется на `DummyInputProvider` или `AIInputProvider` — `MatchController` и `Fighter` не меняются ни на строчку!
- **Реплеи (Запись боев):** достаточно сохранить массив пар `(p1_input.held, p2_input.held)` за каждый тик (~4 байта/тик = **14 КБ на минуту боя!**) и скормить их `ReplayInputProvider`.
- **Сетевой мультиплеер (Этап 2):** `_p2_provider` заменяется на `NetworkInputProvider` (WebRTC / ENet / Godot MultiplayerAPI).

---

## 4. Подготовка к Rollback: Снапшоты состояния (State Serialization)

Чтобы в будущем добавить Rollback (откат на 2–7 тиков назад, если сетевой пакет соперника пришел с задержкой), каждый ключевой объект должен уметь сохранять и восстанавливать свой «чистый стейт»:

```gdscript
# Контракт, который мы заложим в Fighter и MatchController на Этапе 2:
func save_state() -> Dictionary
func load_state(state: Dictionary) -> void
```

Что входит в снапшот одного бойца (~15 полей, никаких ссылок на ноды):
- `position: Vector2`, `velocity: Vector2`, `facing_dir: int`
- `current_hp: int`
- `state_id: StringName`, `state_frame: int`
- `active_move_id: StringName`, `has_hit_current_attack: bool`
- `stun_remaining: int`, `is_blocking_low: bool`, `air_attack_used: bool`
- Кольцевой буфер ввода (последние 15–90 записей)

Если соблюдать правила из раздела 2, внедрение `save_state()` / `load_state()` займет пару вечеров, потому что в бойце нет скрытых `Timer`-нод и асинхронных `await`-корутин!

---

## 5. Проверка детерминизма (Determinism Smoke Test)

Когда будет готов базовый бой, мы сможем написать простой тест:
1. Записать 600 тиков (10 секунд) локального боя в массив `InputFrame`.
2. Дважды прогнать `simulate_tick()` с нуля на этой записи.
3. Сравнить финальные `position`, `current_hp`, `state_id`, `state_frame` обоих бойцов — они должны совпасть **абсолютно идентично**.

*(В Шаге 7.1 этот тест реализован в [`scripts/network/determinism_verifier.gd`](../../scripts/network/determinism_verifier.gd) — запускается в бою клавишей `[3]`.)*

---

## 6. Как устроен наш Rollback Netcode (Шаг 7.2)

На Этапе 7.2 реализована классическая GGPO-подобная архитектура без серверной авторитарности (чистый P2P между двумя клиентами: Host = `P1`, Client = `P2`):

### 6.1. Бинарный протокол `ENetTransport`
Вместо высокоуровневых `@rpc` и `MultiplayerSynchronizer` мы передаем по сети **только битовые маски ввода (`held: uint16`)**, упакованные вручную через `StreamPeerBuffer`:
- **`HELLO` / `START` (Reliable):** рукопожатие в лобби (`OnlineLobbyPanel`). Хост — источник правды о составе матча, настройке `input_delay`, пресете симулируемого пинга и **арене** (с Шага 10.2 последний байт `START` — индекс арены; `RANDOM` хост разыгрывает сам до отправки). Версия протокола поднята до `2`: при несовпадении версий клиенты честно пишут `PROTOCOL MISMATCH`.
- **`INPUT` (Unreliable, 60 раз/сек):** содержит `epoch`, `ack_frame` (до какого кадра мы подтвердили ввод соперника), `sender_frame`, `sender_advantage` и массив **всех еще не подтвержденных** локальных `held`-масок. Даже если 2–3 UDP-пакета потеряются подряд, следующий пакет закроет дыру целиком!
- **`STATE_HASH` (Reliable):** раз в 30 подтвержденных кадров (`HASH_CHECK_INTERVAL`) обе стороны сверяют младшие 32 бита `compute_state_hash()`. При расхождении HUD немедленно загорится красным (`DESYNC @frame`).
- **`PING` / `PONG` / `REMATCH` / `BYE`:** замер RTT и взаимное подтверждение реванша.

### 6.2. Цикл `RollbackNetManager`: Delay + Prediction + Rollback
1. **Input Delay (`input_delay` = 2 кадра ≈ 33 мс):** локальное нажатие в кадре `F` записывается в буфер на кадр `F + input_delay`. На локальном соединении или LAN этого достаточно, чтобы ввод соперника приходил *раньше*, чем потребуется симуляции.
2. **Prediction:** если реальный ввод соперника для кадра `F` еще не дошел, `_predict_remote(F)` берет его **последний подтвержденный ввод** — большинство нажатий (ходьба, блок, присед) тянутся по 5–20 кадров подряд, поэтому прогноз чаще всего верный.
3. **Rollback Resimulation:** если в пришедшем `INPUT`-пакете оказалось, что в прошлом кадре `F_past < F_now` соперник нажал другую кнопку, менеджер:
   - выставляет `CombatEvents.is_resimulating = true` (молчат звуки, VFX, `DamageOverlay` и аннонсер);
   - загружает снапшот мира из кольцевого буфера `_snapshots[F_past % 32]`;
   - пересчитывает `simulate_tick()` подряд с `F_past` до `F_now - 1` уже с правильными вводами;
   - выключает `is_resimulating` и вызывает `MatchController.present_after_rollback(prev_phase)`, чтобы HUD и баннеры мгновенно догнали пересчитанную реальность.

### 6.3. Синхронизация часов (`Frame Advantage`)
Чтобы один клиент не убежал далеко в будущее, каждую пару тиков сравнивается преимущество по кадрам с учетом половины RTT:
$$\text{local\_adv} = \text{frame}_{\text{local}} - \left(\text{frame}_{\text{remote\_reported}} + \text{round}\left(\frac{\text{RTT}}{2 \cdot 16.67\text{ мс}}\right)\right)$$
Если $\text{local\_adv} - \text{remote\_reported\_adv} \ge 3$ (`TIME_SYNC_THRESHOLD`), более быстрый клиент пропускает ровно `1` физический тик с кулдауном `12` тиков (`_needs_time_sync_pause()`), плавно выравнивая темп обеих машин без видимых лагов. Если задержка превышает `MAX_PREDICTION_FRAMES = 8` (133 мс сверх `input_delay`), симуляция ставится на ожидание (`WAITING FOR OPPONENT...`).
