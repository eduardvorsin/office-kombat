class_name InputFrame
extends RefCounted
## Детерминированный снимок ввода одного игрока за ровно 1 физический тик.
##
## Почему битовая маска (int), а не 9 булевых полей?
## Все нажатия помещаются в 2 байта — в будущем их удобно отправлять по сети
## и хранить в кольцевом буфере истории (InputBuffer) для спецприемов и фаталити.

enum ButtonFlag {
	NONE = 0,
	UP = 1 << 0,
	DOWN = 1 << 1,
	LEFT = 1 << 2,
	RIGHT = 1 << 3,
	HP = 1 << 4,   # High Punch
	LP = 1 << 5,   # Low Punch
	HK = 1 << 6,   # High Kick
	LK = 1 << 7,   # Low Kick
	BLK = 1 << 8,  # Block
}

## Маска кнопок, удерживаемых на текущем тике (уже после SOCD-очистки).
var held: int = ButtonFlag.NONE

## Маска кнопок, нажатых ИМЕННО на этом тике (held & ~prev_held).
var just_pressed: int = ButtonFlag.NONE

## Номер физического тика матча, которому принадлежит этот кадр ввода.
var tick: int = 0


func _init(p_held: int = ButtonFlag.NONE, p_just_pressed: int = ButtonFlag.NONE, p_tick: int = 0) -> void:
	held = p_held
	just_pressed = p_just_pressed
	tick = p_tick


## Проверяет, удерживается ли кнопка на этом тике.
func is_held(flag: ButtonFlag) -> bool:
	return (held & flag) != 0


## Проверяет, была ли кнопка нажата именно на этом тике.
func is_just_pressed(flag: ButtonFlag) -> bool:
	return (just_pressed & flag) != 0


func is_up() -> bool:
	return is_held(ButtonFlag.UP)


func is_down() -> bool:
	return is_held(ButtonFlag.DOWN)


func is_left() -> bool:
	return is_held(ButtonFlag.LEFT)


func is_right() -> bool:
	return is_held(ButtonFlag.RIGHT)


## Возвращает горизонтальное направление в мировых координатах: -1, 0 или 1.
func get_horizontal() -> int:
	return int(is_right()) - int(is_left())


## Возвращает направление относительно стороны взгляда бойца (facing_dir: 1 или -1):
## +1 = вперед (к врагу), -1 = назад (от врага), 0 = нейтраль.
func get_relative_horizontal(facing_dir: int) -> int:
	return get_horizontal() * facing_dir


## Удобное строковое представление для DebugOverlay.
func format_debug() -> String:
	var parts: PackedStringArray = PackedStringArray()
	if is_left():
		parts.append("L")
	if is_right():
		parts.append("R")
	if is_up():
		parts.append("U")
	if is_down():
		parts.append("D")
	if is_held(ButtonFlag.HP):
		parts.append("HP")
	if is_held(ButtonFlag.LP):
		parts.append("LP")
	if is_held(ButtonFlag.HK):
		parts.append("HK")
	if is_held(ButtonFlag.LK):
		parts.append("LK")
	if is_held(ButtonFlag.BLK):
		parts.append("BLK")
	return " ".join(parts) if not parts.is_empty() else "-"
