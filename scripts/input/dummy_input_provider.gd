class_name DummyInputProvider
extends InputProvider
## Умный тренировочный манекен для TRAINING MODE (переключается клавишей F4).
##
## Наглядно демонстрирует паттерн Strategy / Composite: один провайдер может
## сам эмулировать стойку, присед, умный авто-блок, прыжки или делегировать ввод
## в AIInputProvider (спарринг) и LocalInputProvider (второй игрок на клавиатуре)!

enum DummyMode {
	STAND,
	CROUCH,
	AUTO_BLOCK,
	JUMP,
	CPU_SPARRING,
	P2_KEYBOARD,
}

var mode: DummyMode = DummyMode.STAND

var _self_fighter: Fighter
var _opponent: Fighter
var _ai_provider: AIInputProvider
var _keyboard_provider: LocalInputProvider
var _prev_held: int = InputFrame.ButtonFlag.NONE


func _init(
	self_fighter: Fighter,
	opponent: Fighter,
	ai_provider: AIInputProvider,
	keyboard_provider: LocalInputProvider
) -> void:
	_self_fighter = self_fighter
	_opponent = opponent
	_ai_provider = ai_provider
	_keyboard_provider = keyboard_provider


func cycle_mode() -> DummyMode:
	mode = ((int(mode) + 1) % DummyMode.size()) as DummyMode
	_prev_held = InputFrame.ButtonFlag.NONE
	return mode


func get_mode_label() -> String:
	match mode:
		DummyMode.STAND:
			return "STAND"
		DummyMode.CROUCH:
			return "CROUCH"
		DummyMode.AUTO_BLOCK:
			return "AUTO-BLOCK"
		DummyMode.JUMP:
			return "JUMP"
		DummyMode.CPU_SPARRING:
			return "CPU SPARRING"
		DummyMode.P2_KEYBOARD:
			return "P2 KEYBOARD"
		_:
			return "STAND"


func poll(tick: int) -> InputFrame:
	if mode == DummyMode.CPU_SPARRING and _ai_provider != null:
		return _ai_provider.poll(tick)
	if mode == DummyMode.P2_KEYBOARD and _keyboard_provider != null:
		return _keyboard_provider.poll(tick)

	var held: int = InputFrame.ButtonFlag.NONE
	match mode:
		DummyMode.STAND:
			held = InputFrame.ButtonFlag.NONE
		DummyMode.CROUCH:
			held = InputFrame.ButtonFlag.DOWN
		DummyMode.JUMP:
			held = InputFrame.ButtonFlag.UP
		DummyMode.AUTO_BLOCK:
			held = InputFrame.ButtonFlag.BLK
			# Автоматически садимся в нижний блок против Sweep и встаем против Jump Kick!
			if _opponent != null:
				if _opponent.get_active_move_id() == &"sweep":
					held |= InputFrame.ButtonFlag.DOWN
				elif _opponent.is_crouching() and _opponent.is_grounded():
					held |= InputFrame.ButtonFlag.DOWN

	var just_pressed: int = held & ~_prev_held
	_prev_held = held
	return InputFrame.new(held, just_pressed, tick)
