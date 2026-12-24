# 02. State Machine (FSM) — Архитектура поведения бойца

Конечный автомат (Finite State Machine, FSM) — сердце любого 2D-файтинга. Вместо десятков булевых флагов (`is_jumping`, `is_attacking`, `can_move`, `is_stunned`) боец в каждый конкретный тик находится **ровно в одном** состоянии, которое полностью контролирует его физику, обработку ввода, хитбоксы и допустимые переходы.

> *Аналогия с фронтендом:* это ровно та же идея, что **XState** или строгий конечный автомат в TypeScript с discriminated unions (`type State = Idle | Walk | Attack | ...`), только каждое состояние оформлено как отдельный класс со своим lifecycle (`enter`, `physics_step`, `exit`).

---

## 1. Композиция компонентов FSM

```text
Fighter (CharacterBody2D)
├── StateMachine (Node)
│   ├── IdleState (Node -> idle_state.gd)
│   ├── WalkState (Node -> walk_state.gd)
│   ├── CrouchState (Node -> crouch_state.gd)
│   ├── JumpState (Node -> jump_state.gd)
│   ├── AttackState (Node -> attack_state.gd)
│   ├── BlockState (Node -> block_state.gd)
│   ├── HitstunState (Node -> hitstun_state.gd)
│   ├── DizzyState (Node -> dizzy_state.gd)
│   ├── DeadState (Node -> dead_state.gd)
│   └── WinState (Node -> win_state.gd, добавляется в StateMachine.setup())
├── Hitbox (Area2D)
├── Hurtbox (Area2D)
└── Visuals (Node2D / AnimatedSprite2D)
```

### Почему состояния — это дочерние `Node` внутри `StateMachine`?
1. **Прозрачность в Godot Editor:** в дереве сцены сразу видны все состояния бойца и их `@export`-параметры.
2. **Нулевые аллокации в бою:** все экземпляры состояний создаются один раз при загрузке сцены (`_ready`), а при переходе мы не делаем `new()` каждый кадр — просто вызываем `exit()` у старого и `enter(payload)` у нового.
3. **Удобство для отладки и будущего Rollback:** `StateMachine` хранит `current_state_id: StringName` и `state_frame: int` (номер тика внутри текущего состояния).

---

## 2. Базовый интерфейс `FighterState`

Каждое состояние наследуется от `FighterState` и реализует строгий контракт:

```gdscript
class_name FighterState
extends Node

## Уникальный ID состояния (например, &"idle", &"attack").
@export var state_id: StringName = &""

var fighter: Fighter
var state_machine: StateMachine

## Вызывается один раз при входе в состояние.
## payload — опциональный Dictionary или типизированный объект (например, MoveData или HitInfo).
func enter(_payload: Variant = null) -> void:
	pass

## Вызывается один раз при выходе из состояния (очистка хитбоксов, сброс флагов).
func exit() -> void:
	pass

## Основной детерминированный шаг (ровно 1 раз за физический тик).
## Возвращает StringName следующего состояния, либо &"" чтобы остаться в текущем.
func physics_step(_input: InputFrame, _state_frame: int) -> StringName:
	return &""

## Может ли боец автоматически разворачиваться лицом к сопернику в этом состоянии.
func allows_auto_facing() -> bool:
	return false

## Может ли боец блокировать входящий удар в этом состоянии.
func is_blocking() -> bool:
	return false
```

### Принцип работы `StateMachine.step(input: InputFrame)`
1. `StateMachine` увеличивает счетчик `state_frame += 1` (начинается с `0` в первый тик после `enter`).
2. Вызывает `var next_state := current_state.physics_step(input, state_frame)`.
3. Если `next_state != &""`, вызывает `transition_to(next_state)`.
4. **Принудительные переходы извне (`force_transition`):** получение удара (`Hitstun`), переход в блок (`Block`), фаза «Finish Him!» (`Dizzy`), смерть (`Dead`) или сброс раунда (`Idle`) вызываются напрямую методом `state_machine.transition_to(&"hitstun", hit_info)` — это гарантирует, что урон прерывает любую атаку или прыжок в тот же тик.

---

## 3. Полный реестр состояний (10 состояний FSM)

| Состояние (`state_id`) | Роль | `allows_auto_facing` | Физика / Хитбоксы | Выход из состояния |
|---|---|---|---|---|
| **`idle`** | Нейтральная стойка | Да | `velocity.x = 0`, полный `Hurtbox` | `walk`, `crouch`, `jump`, `block`, `attack` |
| **`walk`** | Движение вперед / назад | Да | `velocity.x = dir * speed` | `idle` (нет направления), `crouch`, `jump`, `block`, `attack` |
| **`crouch`** | Присед | Да | `velocity.x = 0`, уменьшенный `Hurtbox` (уклон от `HIGH`) | `idle` (отпущен `DOWN`), `block` (сидя), `attack` (Uppercut / Crouch Kick) |
| **`jump`** | Прыжок (вверх / вперед / назад) | Нет | Фиксированный `velocity.x` на старте + гравитация каждый тик | `idle` (при касании пола), `attack` (воздушный удар — 1 раз за прыжок) |
| **`attack`** | Исполнение `MoveData` (Normal / Special / Air / Fatality) | Нет | Фазы по `state_frame`: Startup → Active (включается `Hitbox`) → Recovery | `idle` (или `jump` для воздушных, или `crouch` если удержан `DOWN`) по истечении `total_frames` |
| **`block`** | Блок стоя или сидя + отбывание `blockstun` | Нет (во время stun) | `velocity.x` с затуханием от `pushback`, снижает урон до `chip_damage` | `idle` / `crouch` (когда `blockstun == 0` и отпущена кнопка `BLK`) |
| **`hitstun`** | Реакция на пропущенный удар / нокдаун / подброс | Нет | Отбрасывание `pushback_x`, гравитация при `knockdown`/`launch` | `idle` (когда `hitstun_frames` истек и боец на земле) |
| **`dizzy`** | Пошатывание в фазе «Finish Him!» | Нет | Ввод полностью игнорируется, `velocity.x = 0`, `Hurtbox` открыт | `dead` (при любом ударе, фаталити или истечении таймера) |
| **`dead`** | Повержен / конец раунда | Нет | Ввод игнорируется, `Hurtbox` и `Hitbox` выключены | `idle` (только по команде `MatchController` при старте нового раунда) |
| **`win`** | Победная стойка (`WON POSE`) в конце раунда / матча | Нет | Ввод игнорируется, `Hurtbox` и `Hitbox` выключены, анимация триумфа | `idle` (только при старте нового раунда в `MatchController`) |

---

## 4. Граф переходов между состояниями

```mermaid
stateDiagram-v2
    [*] --> Idle

    %% Базовое перемещение
    Idle --> Walk : LEFT / RIGHT
    Walk --> Idle : нет LEFT / RIGHT
    Idle --> Crouch : DOWN
    Walk --> Crouch : DOWN
    Crouch --> Idle : отпущен DOWN

    %% Прыжок
    Idle --> Jump : UP
    Walk --> Jump : UP (+ импульс X)
    Jump --> Idle : приземление (on_floor)

    %% Блок (кнопка BLK)
    Idle --> Block : BLK (Standing Block)
    Walk --> Block : BLK (Standing Block)
    Crouch --> Block : BLK (Crouching Block)
    Block --> Idle : отпущен BLK и blockstun == 0
    Block --> Crouch : отпущен BLK, удержан DOWN, blockstun == 0

    %% Атаки (из CommandRecognizer)
    Idle --> Attack : Normal / Special / Fatality
    Walk --> Attack : Normal / Special / Fatality
    Crouch --> Attack : Uppercut / Crouch Kick / Special
    Jump --> Attack : Air Normal (если еще не бил в прыжке)
    Attack --> Idle : state_frame >= total_frames (на земле)
    Attack --> Crouch : state_frame >= total_frames и удержан DOWN
    Attack --> Jump : воздушная атака завершена в воздухе

    %% Входящий урон (принудительные переходы)
    Idle --> Hitstun : получен удар
    Walk --> Hitstun : получен удар
    Crouch --> Hitstun : получен удар
    Jump --> Hitstun : получен удар
    Attack --> Hitstun : получен удар (Counter Hit)
    Block --> Hitstun : удар пробил блок (LOW по стоячему / OVERHEAD по сидячему)
    Hitstun --> Idle : stun == 0 и на земле (подъем)

    %% Завершение раунда и Finish Him!
    Hitstun --> Dizzy : HP == 0 в решающем раунде (MatchController)
    Block --> Dizzy : HP == 0 от chip damage в решающем раунде
    Hitstun --> Dead : HP == 0 в обычном раунде
    Block --> Dead : HP == 0 от chip damage в обычном раунде
    Dizzy --> Dead : получен удар / фаталити / таймер истек
    Idle --> Win : победа в раунде / матче (MatchController)
    Win --> Idle : MatchController.reset_round()
    Dead --> Idle : MatchController.reset_round()
```

---

## 5. Приоритет проверок внутри одного тика (`physics_step`)

Чтобы управление ощущалось «отзывчивым и аркадным», в нейтральных состояниях (`Idle`, `Walk`, `Crouch`) проверки выполняются строго в следующем порядке приоритета:

1. **Команды из `CommandRecognizer` (Атаки):**
   - Сначала `Fatality` (если `match_phase == FINISH_HIM` и дистанция подходит).
   - Затем `Special Moves` (самый высокий приоритет, например `↓ → + LP` сработает вместо обычного `LP`).
   - Затем `Directional Normals` (`DOWN + HP` = Uppercut, `BACK + LK` = Sweep).
   - Затем `Base Normals` (`HP`, `LP`, `HK`, `LK`).
2. **Блок (`BLK`):** мгновенная постановка блока (в MK блок почти инстантный — 0–1 кадр).
3. **Прыжок (`UP`):** отрыв от земли.
4. **Присед (`DOWN`):** переход в `Crouch`.
5. **Ходьба (`LEFT` / `RIGHT`):** переход в `Walk`.

---

## 6. Детали реализации критических состояний

### `AttackState` — жизненный цикл приема по кадрам
В `enter(move: MoveData)` запоминаем текущий `MoveData` и сбрасываем `has_hit_target = false` (один удар не должен наносить урон каждый кадр активной фазы!).

```gdscript
# Псевдокод логики фаз внутри AttackState.physics_step(input, state_frame):
var active_start: int = current_move.startup_frames
var active_end: int = active_start + current_move.active_frames
var total_frames: int = active_end + current_move.recovery_frames

if state_frame == active_start:
	fighter.activate_hitbox(current_move) # Включаем Area2D с параметрами MoveData
	if current_move.spawns_projectile:
		fighter.spawn_projectile(current_move)
elif state_frame == active_end:
	fighter.deactivate_hitbox()           # Выключаем Area2D

if state_frame >= total_frames:
	return &"crouch" if input.is_down() else &"idle"
```

### `exit()` как страховка инвариантов
В `AttackState.exit()` мы **всегда** вызываем `fighter.deactivate_hitbox()`. Если атака была прервана встречным ударом (переход `Attack → Hitstun` посередине `Active`-фазы), `exit()` гарантированно выключит хитбокс — баг «зависшего активного хитбокса» становится архитектурно невозможен.

### `BlockState` — стоячий и сидячий блок
`BlockState` хранит внутреннее подсостояние `is_crouching: bool` (обновляется по `input.is_down()`, если `blockstun_remaining == 0`).
- При попадании удара `Fighter.receive_hit(hit_info)` проверяет `state_machine.current_state.can_block(hit_info.hit_level)`:
  - `Standing Block` блокирует `HIGH`, `MID`, `OVERHEAD` (пропускает `LOW`).
  - `Crouching Block` блокирует `HIGH`, `MID`, `LOW` (пропускает `OVERHEAD`).
- Если блок успешен: снимается `chip_damage`, выставляется `blockstun_remaining = hit_info.blockstun_frames`, применяется `pushback`, боец остается в `BlockState`.
- Если блок пробит: немедленный `transition_to(&"hitstun", hit_info)`.

### `HitstunState` — обычный хитстан и Нокдаун (Knockdown)
- При обычном ударе (`knockdown == false`): боец отъезжает назад (`pushback_x`), счетчик `stun_remaining` тикает до `0` → возврат в `Idle`.
- При апперкоте / подсечке (`knockdown == true`): боец получает импульс (`pushback_x`, `launch_velocity_y`), летит по дуге с гравитацией, при касании пола проигрывает `knockdown_ground_frames` (лежание + подъем с временной неуязвимостью `invincible_frames`) → возврат в `Idle`.
