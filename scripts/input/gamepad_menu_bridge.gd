class_name GamepadMenuBridge
extends Node
## Мост «геймпад -> клавиши меню» (Шаг 11.1).
##
## Все экраны игры (меню, выбор бойца, арены, пауза, экран победителя) уже умеют работать с клавиатурой:
## W/S, A/D, F/Enter, Esc у P1 и стрелки + Numpad у P2. Вместо того чтобы учить каждый экран геймпаду,
## мост переводит нажатие кнопки геймпада в «клавиатурное» событие нужного игрока:
##   крестовина / левый стик -> W A S D (P1) или стрелки (P2)
##   A / ✕ -> F (P1) или Num4 (P2)          — подтвердить
##   B / ○ -> Esc (на выборе бойца: G / Num5) — назад
##   X / □ -> Space (P1) или Num0 (P2)      — сменить цвет бойца
##   START / OPTIONS -> Esc в бою (пауза) и подтверждение в меню
##
## Аналогия с фронтендом: паттерн Adapter, как полифил, превращающий touch-события в click.
## Компоненты продолжают слушать знакомые события и не знают про новое устройство.
##
## Событие отправляется через Viewport.push_input() и проходит обычный путь _input -> _unhandled_input,
## НО не попадает в синглтон Input. Поэтому «нажатая» мостом F не превращается в удар p1_hp в бою.
## Сам бой мост не трогает: там геймпад читается через Input Map (см. GamepadBindings).

signal pads_changed()

enum MenuCommand { NONE, UP, DOWN, LEFT, RIGHT, CONFIRM, BACK, ALT, START }

## Метка искусственного события, чтобы мост не реагировал на собственные клавиши.
const SYNTHETIC_META: StringName = &"from_gamepad_bridge"
## Гистерезис стика: «нажат» после 0.6, «отпущен» ниже 0.35 — без дребезга около порога.
const STICK_PRESS: float = 0.6
const STICK_RELEASE: float = 0.35

const P1_KEYS: Dictionary[MenuCommand, Key] = {
	MenuCommand.UP: KEY_W,
	MenuCommand.DOWN: KEY_S,
	MenuCommand.LEFT: KEY_A,
	MenuCommand.RIGHT: KEY_D,
	MenuCommand.CONFIRM: KEY_F,
	MenuCommand.BACK: KEY_G,
	MenuCommand.ALT: KEY_SPACE,
}
const P2_KEYS: Dictionary[MenuCommand, Key] = {
	MenuCommand.UP: KEY_UP,
	MenuCommand.DOWN: KEY_DOWN,
	MenuCommand.LEFT: KEY_LEFT,
	MenuCommand.RIGHT: KEY_RIGHT,
	MenuCommand.CONFIRM: KEY_KP_4,
	MenuCommand.BACK: KEY_KP_5,
	MenuCommand.ALT: KEY_KP_0,
}

## На экране меню (вне боя или на паузе) геймпад листает пункты. В бою мост пропускает всё, кроме START.
var menu_active: bool = true
## START = Esc (открыть / закрыть паузу) в бою и на паузе; в остальных меню START подтверждает выбор.
var start_is_pause: bool = false
## На экране выбора бойца «назад» у каждого игрока свой (G у P1, Num5 у P2), а не общий Esc:
## иначе P2, нажав B, отменял бы выбор P1.
var per_player_back: bool = false

## Текущее направление левого стика каждого геймпада: device -> (x, y) из {-1, 0, 1}.
var _stick_dirs: Dictionary[int, Vector2i] = {}


func _enter_tree() -> void:
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


## Уборка симметрична _enter_tree: отписываемся от синглтона Input (он живет дольше любой сцены)
## и убираем из Input Map привязки геймпадов, которые без моста некому пересобирать.
func _exit_tree() -> void:
	Input.joy_connection_changed.disconnect(_on_joy_connection_changed)
	GamepadBindings.release()


func _input(event: InputEvent) -> void:
	if event.has_meta(SYNTHETIC_META):
		return
	if event is InputEventKey:
		_track_keyboard(event as InputEventKey)
	elif event is InputEventJoypadButton:
		_on_pad_button(event as InputEventJoypadButton)
	elif event is InputEventJoypadMotion:
		_on_pad_motion(event as InputEventJoypadMotion)


func _on_pad_button(event: InputEventJoypadButton) -> void:
	if not event.pressed:
		return
	var player_id: int = GamepadBindings.menu_player_for_device(event.device)
	GamepadBindings.note_used(player_id, true)
	var command: MenuCommand = _button_to_command(event.button_index)
	if command == MenuCommand.NONE:
		return
	if command == MenuCommand.START:
		_send_key(KEY_ESCAPE if start_is_pause else _key_for(player_id, MenuCommand.CONFIRM))
	elif menu_active:
		_send_key(_key_for(player_id, command))
	else:
		return
	get_viewport().set_input_as_handled()


## Стик в меню работает как крестовина: одно «нажатие» на каждый выход стика за порог.
func _on_pad_motion(event: InputEventJoypadMotion) -> void:
	if event.axis != JOY_AXIS_LEFT_X and event.axis != JOY_AXIS_LEFT_Y:
		return
	var player_id: int = GamepadBindings.menu_player_for_device(event.device)
	var prev: Vector2i = _stick_dirs.get(event.device, Vector2i.ZERO)
	var dir: Vector2i = prev
	var value: float = event.axis_value
	var zone: int = 0
	if absf(value) >= STICK_PRESS:
		zone = int(signf(value))
	elif absf(value) > STICK_RELEASE:
		zone = prev.x if event.axis == JOY_AXIS_LEFT_X else prev.y  # серая зона: держим прежнее
	if event.axis == JOY_AXIS_LEFT_X:
		dir.x = zone
	else:
		dir.y = zone
	_stick_dirs[event.device] = dir
	if dir == prev:
		return
	GamepadBindings.note_used(player_id, true)
	if not menu_active:
		return
	if dir.x != prev.x and dir.x != 0:
		_send_key(_key_for(player_id, MenuCommand.RIGHT if dir.x > 0 else MenuCommand.LEFT))
	if dir.y != prev.y and dir.y != 0:
		_send_key(_key_for(player_id, MenuCommand.DOWN if dir.y > 0 else MenuCommand.UP))
	get_viewport().set_input_as_handled()


## Нажата клавиша раскладки игрока — значит, он снова играет с клавиатуры (иконки вернутся к F G R T).
func _track_keyboard(event: InputEventKey) -> void:
	if not event.pressed or event.echo:
		return
	for player_id: int in [1, 2]:
		if GamepadBindings.is_player_key(event, player_id):
			GamepadBindings.note_used(player_id, false)


func _button_to_command(button: JoyButton) -> MenuCommand:
	match button:
		JOY_BUTTON_DPAD_UP:
			return MenuCommand.UP
		JOY_BUTTON_DPAD_DOWN:
			return MenuCommand.DOWN
		JOY_BUTTON_DPAD_LEFT:
			return MenuCommand.LEFT
		JOY_BUTTON_DPAD_RIGHT:
			return MenuCommand.RIGHT
		JOY_BUTTON_A:
			return MenuCommand.CONFIRM
		JOY_BUTTON_B:
			return MenuCommand.BACK
		JOY_BUTTON_X:
			return MenuCommand.ALT
		JOY_BUTTON_START:
			return MenuCommand.START
		_:
			return MenuCommand.NONE


func _key_for(player_id: int, command: MenuCommand) -> Key:
	if command == MenuCommand.BACK and not per_player_back:
		return KEY_ESCAPE
	var keys: Dictionary[MenuCommand, Key] = P2_KEYS if player_id == 2 else P1_KEYS
	return keys[command] if keys.has(command) else KEY_NONE


## Отложенный push_input: мы сейчас внутри обработки события геймпада, а вложенная доставка
## второго события сбросила бы флаг «обработано» у первого.
func _send_key(keycode: Key) -> void:
	if keycode == KEY_NONE:
		return
	var key: InputEventKey = InputEventKey.new()
	key.keycode = keycode
	key.physical_keycode = keycode
	key.pressed = true
	key.set_meta(SYNTHETIC_META, true)
	get_viewport().push_input.call_deferred(key)


## Геймпад подключили или выдернули: пересобираем привязки (PAD 1 / PAD 2 могли сдвинуться) и сообщаем игроку.
func _on_joy_connection_changed(device: int, connected: bool) -> void:
	_stick_dirs.erase(device)
	GamepadBindings.rebind()
	var pad_name: String = Input.get_joy_name(device) if connected else ""
	if connected:
		CombatEvents.status_toast_requested.emit(
			Loc.tr_pair("GAMEPAD CONNECTED: ", "ГЕЙМПАД ПОДКЛЮЧЕН: ") + pad_name.to_upper(), ""
		)
	else:
		CombatEvents.status_toast_requested.emit(Loc.tr_pair("GAMEPAD DISCONNECTED", "ГЕЙМПАД ОТКЛЮЧЕН"), "")
	pads_changed.emit()
