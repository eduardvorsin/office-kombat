class_name LocalInputProvider
extends InputProvider
## Читает действия локальной клавиатуры/геймпада из Input Map по префиксу ("p1_" или "p2_")
## и упаковывает их в детерминированный InputFrame.
##
## Это ЕДИНСТВЕННОЕ место в проекте, которое обращается к глобальному синглтону Input.
##
## Геймпады (Шаг 11.1) читаются здесь же и без единой проверки «это клавиатура или пад?»:
## GamepadBindings кладет кнопки и стик геймпада игрока в те же действия p1_* / p2_*.
## Крестовина + стик + клавиатура сводятся в одну маску, и SOCD ниже чистит ее одинаково для всех.

var _action_up: StringName
var _action_down: StringName
var _action_left: StringName
var _action_right: StringName
var _action_hp: StringName
var _action_lp: StringName
var _action_hk: StringName
var _action_lk: StringName
var _action_blk: StringName
## Необязательный макрос OVERDRIVE: одна кнопка (LB / L1 геймпада) = HP + LP одновременно.
var _action_super: StringName

## Предыдущая маска held нужна, чтобы вычислять just_pressed детерминированно (held & ~prev_held),
## а не через Input.is_action_just_pressed(), который завязан на локальный кадр движка.
var _prev_held: int = InputFrame.ButtonFlag.NONE


func _init(action_prefix: String) -> void:
	_action_up = StringName(action_prefix + "up")
	_action_down = StringName(action_prefix + "down")
	_action_left = StringName(action_prefix + "left")
	_action_right = StringName(action_prefix + "right")
	_action_hp = StringName(action_prefix + "hp")
	_action_lp = StringName(action_prefix + "lp")
	_action_hk = StringName(action_prefix + "hk")
	_action_lk = StringName(action_prefix + "lk")
	_action_blk = StringName(action_prefix + "blk")
	_action_super = StringName(action_prefix + GamepadBindings.SUPER_SUFFIX)

	_validate_actions()


func poll(tick: int) -> InputFrame:
	var held: int = InputFrame.ButtonFlag.NONE

	if _is_action_down(_action_up):
		held |= InputFrame.ButtonFlag.UP
	if _is_action_down(_action_down):
		held |= InputFrame.ButtonFlag.DOWN
	if _is_action_down(_action_left):
		held |= InputFrame.ButtonFlag.LEFT
	if _is_action_down(_action_right):
		held |= InputFrame.ButtonFlag.RIGHT
	if _is_action_down(_action_hp):
		held |= InputFrame.ButtonFlag.HP
	if _is_action_down(_action_lp):
		held |= InputFrame.ButtonFlag.LP
	if _is_action_down(_action_hk):
		held |= InputFrame.ButtonFlag.HK
	if _is_action_down(_action_lk):
		held |= InputFrame.ButtonFlag.LK
	if _is_action_down(_action_blk):
		held |= InputFrame.ButtonFlag.BLK
	# Макрос нажимает обе кнопки в одном тике — для распознавателя это идеально одновременные F + G.
	if _is_action_down(_action_super):
		held |= InputFrame.ButtonFlag.HP | InputFrame.ButtonFlag.LP

	# SOCD Neutral (турнирный стандарт для клавиатур):
	# одновременное нажатие противоположных направлений взаимно гасится.
	const LR_MASK: int = InputFrame.ButtonFlag.LEFT | InputFrame.ButtonFlag.RIGHT
	if (held & LR_MASK) == LR_MASK:
		held &= ~LR_MASK

	const UD_MASK: int = InputFrame.ButtonFlag.UP | InputFrame.ButtonFlag.DOWN
	if (held & UD_MASK) == UD_MASK:
		held &= ~UD_MASK

	var just_pressed: int = held & ~_prev_held
	_prev_held = held

	return InputFrame.new(held, just_pressed, tick)


func _is_action_down(action_name: StringName) -> bool:
	return InputMap.has_action(action_name) and Input.is_action_pressed(action_name)


func _validate_actions() -> void:
	var required: Array[StringName] = [
		_action_up, _action_down, _action_left, _action_right,
		_action_hp, _action_lp, _action_hk, _action_lk, _action_blk,
	]
	for action_name: StringName in required:
		if not InputMap.has_action(action_name):
			push_warning("LocalInputProvider: в Input Map отсутствует действие '%s'." % action_name)
