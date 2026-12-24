class_name GamepadBindings
extends RefCounted
## Геймпады в Input Map (Шаг 11.1): кнопки XInput / DualSense добавляются КОДОМ в те же действия p1_* / p2_*,
## что и клавиатура. LocalInputProvider ничего не знает о геймпадах — он спрашивает Input Map
## «нажато ли p1_hp?», а Input Map отвечает «да», если нажата F ИЛИ кнопка Y геймпада игрока P1.
##
## Почему кодом, а не в редакторе (Project Settings -> Input Map)?
## Событие геймпада в Input Map хранит номер устройства (device). Какой геймпад чей, решает игрок в SETTINGS
## и меняется на лету при подключении/отключении — поэтому привязки собираются при старте и пересобираются
## по сигналу Input.joy_connection_changed. Клавиатурные привязки из project.godot мы не трогаем.
##
## Раскладка — классическая для MK на геймпаде: руки на левой/верхней кнопке ромба, ноги на нижней/правой,
## блок на правом бампере и курке, а OVERDRIVE (HP + LP) вынесен «макросом» на левый бампер.

enum PadFamily { XBOX, PLAYSTATION }

## Суффикс необязательного действия-макроса: одна кнопка = HP + LP (суперудар OVERDRIVE).
const SUPER_SUFFIX: String = "super"
## Порог стика и курка: стик засчитывается как «вправо», только если отклонен больше чем наполовину.
## Иначе при ходьбе вправо легкий наклон стика вверх давал бы случайный прыжок.
const AXIS_DEADZONE: float = 0.5
## USB Vendor ID компании Sony — запасной способ узнать DualShock / DualSense, если имя пада нестандартное.
const SONY_VENDOR_ID: int = 0x054C

## Кнопки (названия Godot по позиции на ромбе: A — нижняя, B — правая, X — левая, Y — верхняя).
## Для DualSense это ✕ (A), ○ (B), □ (X), △ (Y): Godot сам приводит все пады к одной схеме.
const BUTTONS: Dictionary[String, int] = {
	"up": JOY_BUTTON_DPAD_UP,
	"down": JOY_BUTTON_DPAD_DOWN,
	"left": JOY_BUTTON_DPAD_LEFT,
	"right": JOY_BUTTON_DPAD_RIGHT,
	"hp": JOY_BUTTON_Y,
	"lp": JOY_BUTTON_X,
	"hk": JOY_BUTTON_B,
	"lk": JOY_BUTTON_A,
	"blk": JOY_BUTTON_RIGHT_SHOULDER,
	SUPER_SUFFIX: JOY_BUTTON_LEFT_SHOULDER,
}

## Оси: x = номер оси, y = направление (-1 / +1). Левый стик дублирует крестовину, правый курок — блок.
const AXES: Dictionary[String, Vector2i] = {
	"up": Vector2i(JOY_AXIS_LEFT_Y, -1),
	"down": Vector2i(JOY_AXIS_LEFT_Y, 1),
	"left": Vector2i(JOY_AXIS_LEFT_X, -1),
	"right": Vector2i(JOY_AXIS_LEFT_X, 1),
	"blk": Vector2i(JOY_AXIS_TRIGGER_RIGHT, 1),
}

## Какие действия и события мы добавили в Input Map (чтобы при пересборке убрать только свои).
static var _bound_actions: Array[StringName] = []
static var _bound_events: Array[InputEvent] = []
## Последнее устройство, которым пользовался игрок (для иконок кнопок: клавиши или кнопки геймпада).
static var _last_used_pad: PackedByteArray = PackedByteArray([0, 0])


## Пересобирает привязки по текущим настройкам и списку подключенных геймпадов.
static func rebind() -> void:
	_unbind_all()
	for player_id: int in [1, 2]:
		var device: int = device_for_player(player_id)
		if device >= 0:
			_bind_player(player_id, device)


## Убирает все наши привязки из Input Map (мост геймпада вызывает это, уходя из дерева сцены).
static func release() -> void:
	_unbind_all()


## Подключенные геймпады по порядку. «PAD 1» в настройках — первый из них, «PAD 2» — второй.
static func connected_pads() -> Array[int]:
	var pads: Array[int] = Input.get_connected_joypads()
	pads.sort()
	return pads


## Номер устройства геймпада игрока или -1 (геймпад выключен в настройках или не подключен).
static func device_for_player(player_id: int) -> int:
	return device_for_slot(GameSettings.get_pad_slot(player_id))


static func device_for_slot(slot: int) -> int:
	var pads: Array[int] = connected_pads()
	if slot < 0 or slot >= pads.size():
		return -1
	return pads[slot]


## Чей это геймпад в меню. Ничейный геймпад листает меню за P1 — так до SETTINGS всегда можно добраться.
static func menu_player_for_device(device: int) -> int:
	if device == device_for_player(2) and device != device_for_player(1):
		return 2
	return 1


static func pad_name_for_slot(slot: int) -> String:
	var device: int = device_for_slot(slot)
	return Input.get_joy_name(device) if device >= 0 else ""


static func pad_family(device: int) -> PadFamily:
	if device < 0:
		return PadFamily.XBOX
	var lower_name: String = Input.get_joy_name(device).to_lower()
	for marker: String in ["playstation", "dualsense", "dualshock", "ps3", "ps4", "ps5", "sony"]:
		if lower_name.contains(marker):
			return PadFamily.PLAYSTATION
	var info: Dictionary = Input.get_joy_info(device)
	if int(info.get("vendor_id", 0)) == SONY_VENDOR_ID:
		return PadFamily.PLAYSTATION
	return PadFamily.XBOX


## Семейство «главного» геймпада для подсказок управления (по умолчанию — подписи Xbox).
static func primary_family() -> PadFamily:
	for player_id: int in [1, 2]:
		var device: int = device_for_player(player_id)
		if device >= 0:
			return pad_family(device)
	var pads: Array[int] = connected_pads()
	return pad_family(pads[0]) if not pads.is_empty() else PadFamily.XBOX


# =====================================================================
#  ПОСЛЕДНЕЕ УСТРОЙСТВО ИГРОКА (иконки кнопок как в современных играх)
# =====================================================================

static func note_used(player_id: int, is_pad: bool) -> void:
	_last_used_pad[clampi(player_id - 1, 0, 1)] = 1 if is_pad else 0


## true — игрок последним нажимал кнопку своего геймпада: подсказки рисуем кнопками Y / X / B / A.
static func is_using_pad(player_id: int) -> bool:
	return _last_used_pad[clampi(player_id - 1, 0, 1)] == 1 and device_for_player(player_id) >= 0


## Относится ли клавиша к раскладке игрока (WASD + F G R T Space у P1, стрелки + Numpad у P2).
static func is_player_key(event: InputEvent, player_id: int) -> bool:
	var prefix: String = "p%d_" % player_id
	for suffix: String in BUTTONS.keys():
		var action: StringName = StringName(prefix + suffix)
		if InputMap.has_action(action) and event.is_action(action, true):
			return true
	return false


# =====================================================================
#  ВНУТРЕННЕЕ
# =====================================================================

static func _bind_player(player_id: int, device: int) -> void:
	var prefix: String = "p%d_" % player_id
	for suffix: String in BUTTONS.keys():
		var action: StringName = StringName(prefix + suffix)
		if not InputMap.has_action(action):
			if suffix != SUPER_SUFFIX:
				continue  # основные действия должны быть в project.godot; молча не создаем опечатки
			InputMap.add_action(action, AXIS_DEADZONE)
		var button: InputEventJoypadButton = InputEventJoypadButton.new()
		button.device = device
		button.button_index = BUTTONS[suffix] as JoyButton
		_add(action, button)
		if AXES.has(suffix):
			var axis_def: Vector2i = AXES[suffix]
			var motion: InputEventJoypadMotion = InputEventJoypadMotion.new()
			motion.device = device
			motion.axis = axis_def.x as JoyAxis
			motion.axis_value = float(axis_def.y)
			_add(action, motion)
			InputMap.action_set_deadzone(action, AXIS_DEADZONE)


static func _add(action: StringName, event: InputEvent) -> void:
	InputMap.action_add_event(action, event)
	_bound_actions.append(action)
	_bound_events.append(event)


static func _unbind_all() -> void:
	for i: int in range(_bound_events.size()):
		if InputMap.has_action(_bound_actions[i]):
			InputMap.action_erase_event(_bound_actions[i], _bound_events[i])
	_bound_actions.clear()
	_bound_events.clear()
