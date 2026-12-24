class_name FatalityData
extends Resource
## Data-Driven описание добивания (Фаталити).
## Проверяется в CommandRecognizer ТОЛЬКО во время фазы FINISH_HIM при соблюдении дистанции.

@export var fatality_id: StringName = &""
@export var display_name: String = "FATALITY"
## Текстовая подсказка, которая показывается в HUD во время "FINISH HIM!".
@export var input_hint: String = "B, B, D + HP (Close/Sweep)"
## Последовательность относительных токенов (например, [BACK, BACK, DOWN, HP]).
@export var input_sequence: Array[MoveData.InputToken] = []
## Окно ввода длиннее, чем у спецприемов (96 тиков = 1.6 сек при 60 FPS).
@export_range(20, 180) var buffer_window_frames: int = 96

@export_group("Distance (pixels between fighter centers)")
@export var min_distance: float = 0.0
@export var max_distance: float = 140.0

@export_group("Cinematic Timing (60 FPS ticks)")
@export_range(30, 360) var sequence_duration_frames: int = 120
@export_range(5, 300) var impact_frame: int = 45
## Разрешает удерживать кнопку Block во время ввода комбинации (классика MK!).
@export var ignore_block_held: bool = true

@export_group("Visual Theme")
@export var visual_style: StringName = &"office_explosion"
@export var theme_color: Color = Color(1.0, 0.25, 0.2, 1.0)


func is_in_range(distance: float) -> bool:
	return distance >= min_distance and distance <= max_distance
