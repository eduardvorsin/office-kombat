class_name CombatConstants
extends RefCounted
## Глобальные константы боевого ядра (тикрейт, размеры арены, тайминги раундов, слои коллизий).
## Держим их в одном файле, чтобы в коде не было «магических чисел».

## Фазы матча на уровне MatchController (docs/01_game_design/core_loop.md).
enum MatchPhase {
	ROUND_INTRO,
	FIGHTING,
	FINISH_HIM,
	FATALITY_CINEMATIC,
	ROUND_END,
	MATCH_END,
}

## Фиксированный тикрейт симуляции (совпадает с Project Settings -> Physics Ticks per Second).
const PHYSICS_FPS: int = 60
const FIXED_DT: float = 1.0 / float(PHYSICS_FPS)

## Геометрия тестовой арены (в пикселях, viewport 480x270).
const ARENA_LEFT: float = 0.0
const ARENA_RIGHT: float = 480.0
const CORNER_EPSILON: float = 0.5
const PROJECTILE_DESPAWN_MARGIN: float = 32.0
const FLOOR_Y: float = 230.0
const P1_START_POS: Vector2 = Vector2(140.0, FLOOR_Y)
const P2_START_POS: Vector2 = Vector2(340.0, FLOOR_Y)

## Правила и таймеры матча (строго в целочисленных тиках!).
const ROUNDS_TO_WIN: int = 2
const ROUND_DURATION_SECONDS: int = 99
const ROUND_DURATION_TICKS: int = ROUND_DURATION_SECONDS * PHYSICS_FPS  # 5940 тиков
const ROUND_INTRO_TICKS: int = 90       # 1.5 сек ("ROUND X")
const FINISH_HIM_TICKS: int = 510       # 8.5 сек ("FINISH HIM!")
const ROUND_END_TICKS: int = 170        # 2.83 сек (победная стойка и наезд камеры)
const KO_HITSTOP_FRAMES: int = 18       # 0.3 сек (драматичный стоп-кадр на KO)

## Уровни затемнения фона арены (косметика).
const ARENA_DIM_FINISH_HIM: float = 0.4
const ARENA_DIM_FATALITY: float = 0.85

## Базовые параметры боя (в пикселях и тиках).
const DEFAULT_MAX_HP: int = 1200
const COUNTER_BONUS_HITSTUN_FRAMES: int = 3
const GROUND_FRICTION: float = 1100.0
const KNOCKDOWN_GROUND_FRAMES: int = 24
const WAKEUP_INVINCIBLE_FRAMES: int = 12
const HIT_FLASH_FRAMES: int = 4
const MAX_PROJECTILES_PER_FIGHTER: int = 1
const PROJECTILE_CLASH_SHAKE: float = 3.0
const FATALITY_IMPACT_SHAKE: float = 14.0

## Шкала «КОФЕИН / OVERDRIVE» (0..1000 = 0..100%, строго int для детерминизма).
const MAX_SUPER_METER: int = 1000
const SUPER_GAIN_ON_WHIFF: int = 18
const SUPER_GAIN_ON_HIT_ATTACKER: int = 120
const SUPER_GAIN_ON_HIT_DEFENDER: int = 85
const SUPER_GAIN_ON_BLOCK_ATTACKER: int = 55
const SUPER_GAIN_ON_BLOCK_DEFENDER: int = 65
const SUPER_FLASH_HITSTOP_FRAMES: int = 20
const SUPER_ACTIVATE_SHAKE: float = 5.5

## Битовые маски слоев 2D-физики (Layer 1..7 -> 2^(n-1)).
## Подробная матрица: docs/03_gamedev_cookbook/hitboxes_hurtboxes.md
const LAYER_WORLD: int = 1 << 0       # Layer 1 (1)
const LAYER_P1_PUSHBOX: int = 1 << 1  # Layer 2 (2)
const LAYER_P2_PUSHBOX: int = 1 << 2  # Layer 3 (4)
const LAYER_P1_HURTBOX: int = 1 << 3  # Layer 4 (8)
const LAYER_P2_HURTBOX: int = 1 << 4  # Layer 5 (16)
const LAYER_P1_HITBOX: int = 1 << 5   # Layer 6 (32)
const LAYER_P2_HITBOX: int = 1 << 6   # Layer 7 (64)

## Все 9 базовых состояний FSM (StringName быстрее сравнивается, чем String).
const STATE_IDLE: StringName = &"idle"
const STATE_WALK: StringName = &"walk"
const STATE_CROUCH: StringName = &"crouch"
const STATE_JUMP: StringName = &"jump"
const STATE_ATTACK: StringName = &"attack"
const STATE_BLOCK: StringName = &"block"
const STATE_HITSTUN: StringName = &"hitstun"
const STATE_DIZZY: StringName = &"dizzy"
const STATE_DEAD: StringName = &"dead"
const STATE_WIN: StringName = &"win"
