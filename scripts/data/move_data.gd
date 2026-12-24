class_name MoveData
extends Resource
## Data-Driven описание одного приема (нормал, спецприем со снарядом/рывком, будущее фаталити).
##
## Хранится в .tres файлах (res://resources/fighters/.../moves/) и настраивается прямо
## в Инспекторе Godot — чтобы поменять урон, фреймы или комбинацию, не нужно править код FSM.

enum MoveCategory {
	NORMAL,
	DIRECTIONAL_NORMAL,
	AIR_NORMAL,
	SPECIAL,
	FATALITY,
	SUPER,
}

enum RequiredStance {
	STANDING,    # Idle / Walk
	CROUCHING,   # Crouch
	AIRBORNE,    # Jump
	ANY_GROUND,  # Idle / Walk / Crouch
}

enum HitLevel {
	HIGH,        # Блокируется стоя; сидящий без блока уклоняется (пролетает над головой!)
	MID,         # Блокируется стоя и сидя; попадает по сидящему без блока
	LOW,         # Пробивает стоячий блок! Блокируется только сидя
	OVERHEAD,    # Пробивает сидячий блок! Блокируется только стоя
	UNBLOCKABLE, # Не блокируется
}

## Токены для описания комбинаций спецприемов и фаталити (направления — относительные к facing_dir!).
enum InputToken {
	NEUTRAL = 0,
	FORWARD = 1,
	BACK = 2,
	UP = 3,
	DOWN = 4,
	DOWN_FORWARD = 5,
	DOWN_BACK = 6,
	UP_FORWARD = 7,
	UP_BACK = 8,
	HP = 10,
	LP = 11,
	HK = 12,
	LK = 13,
	BLK = 14,
}

@export_group("Identity & Input")
@export var move_id: StringName = &""
@export var display_name: String = ""
@export var category: MoveCategory = MoveCategory.NORMAL
@export var required_stance: RequiredStance = RequiredStance.STANDING
## Чем выше priority, тем важнее прием (Special 100 > Directional 50 > Air 20 > Normal 10).
@export var priority: int = 10
## Кнопка-триггер для простых ударов (когда input_sequence пуст).
@export var trigger_button: InputFrame.ButtonFlag = InputFrame.ButtonFlag.HP
## Требуемое относительное направление для простых ударов: 0 = любое, 1 = FORWARD, -1 = BACK.
@export_range(-1, 1) var required_relative_dir: int = 0
## Последовательность для CommandRecognizer (например, [DOWN, FORWARD, LP]).
## Если не пуста — имеет приоритет над trigger_button.
@export var input_sequence: Array[InputToken] = []
## Временное окно поиска комбинации в тиках (15 тиков = 250 мс при 60 FPS).
@export_range(5, 90) var buffer_window_frames: int = 15

@export_group("Frame Data (60 FPS ticks)")
@export_range(1, 120) var startup_frames: int = 5
@export_range(1, 60) var active_frames: int = 3
@export_range(1, 120) var recovery_frames: int = 10

@export_group("Combat")
@export var hit_level: HitLevel = HitLevel.HIGH
@export var damage: int = 50
@export var chip_damage: int = 5
@export var hitstun_frames: int = 14
@export var blockstun_frames: int = 8
@export var hitstop_frames: int = 4
@export var block_hitstop_frames: int = 3
@export var pushback_x: float = 160.0
@export var block_pushback_x: float = 130.0
@export var knockdown: bool = false
## Вертикальный подброс (отрицательное число — вверх). Используется для апперкота и подсечки.
@export var launch_velocity_y: float = 0.0
@export var screen_shake: float = 3.0

@export_group("Hitbox (relative to feet, facing right)")
@export var hitbox_offset: Vector2 = Vector2(22.0, -44.0)
@export var hitbox_size: Vector2 = Vector2(26.0, 12.0)

@export_group("Special: Projectile & Dash")
@export var spawns_projectile: bool = false
@export var projectile_texture: Texture2D
@export var projectile_spawn_offset: Vector2 = Vector2(28.0, -66.0)
@export var projectile_speed: float = 250.0
@export var projectile_size: Vector2 = Vector2(36.0, 20.0)
@export_range(10, 600) var projectile_lifetime_frames: int = 180
@export var projectile_color: Color = Color(1.0, 0.68, 0.15, 1.0)
## Если true — в Active-фазе (до момента попадания) боец летит вперед со скоростью active_velocity_x.
@export var apply_dash_during_active: bool = false
@export var active_velocity_x: float = 0.0

@export_group("Super / Overdrive")
@export var is_super_move: bool = false
@export_range(0, 1000) var meter_cost: int = 0
## Битовая маска одновременного аккорда кнопок (например, HP | LP = 16 | 32 = 48 -> F+G / Num4+5).
@export var chord_buttons_mask: int = 0
@export_range(0, 60) var startup_invincible_frames: int = 0
@export var super_aura_color: Color = Color(1.0, 0.86, 0.24, 1.0)

@export_group("Graybox Phase Colors")
@export var startup_color: Color = Color(1.0, 0.85, 0.25, 0.55)
@export var active_color: Color = Color(1.0, 0.2, 0.2, 0.85)
@export var recovery_color: Color = Color(0.7, 0.7, 0.8, 0.35)


func get_total_frames() -> int:
	return startup_frames + active_frames + recovery_frames


func has_motion_sequence() -> bool:
	return not input_sequence.is_empty()


func has_chord_input() -> bool:
	return chord_buttons_mask != 0


func matches_stance(stance: RequiredStance) -> bool:
	if required_stance == RequiredStance.ANY_GROUND:
		return stance == RequiredStance.STANDING or stance == RequiredStance.CROUCHING
	return required_stance == stance


func get_hit_level_short() -> String:
	match hit_level:
		HitLevel.HIGH:
			return "HI"
		HitLevel.MID:
			return "MID"
		HitLevel.LOW:
			return "LOW"
		HitLevel.OVERHEAD:
			return "OH"
		HitLevel.UNBLOCKABLE:
			return "UNB"
		_:
			return "?"


## Преобразует кнопочный токен InputToken в битовый флаг InputFrame.ButtonFlag (0 для направлений).
static func token_to_button_flag(token: InputToken) -> int:
	match token:
		InputToken.HP:
			return InputFrame.ButtonFlag.HP
		InputToken.LP:
			return InputFrame.ButtonFlag.LP
		InputToken.HK:
			return InputFrame.ButtonFlag.HK
		InputToken.LK:
			return InputFrame.ButtonFlag.LK
		InputToken.BLK:
			return InputFrame.ButtonFlag.BLK
		_:
			return 0
