class_name FighterState
extends Node
## Базовый абстрактный класс одного состояния бойца в FSM.
##
## Аналогия с фронтендом: узел состояния в XState с lifecycle-хуками enter / exit / physics_step.
## Все конкретные состояния наследуются от этого класса и никогда не читают Input напрямую —
## только переданный InputFrame.

var fighter: Fighter
var state_machine: StateMachine


## Уникальный идентификатор состояния (переопределяется в каждом наследнике).
func get_state_id() -> StringName:
	return &""


## Вызывается один раз при входе в состояние.
## payload — опциональные данные перехода (InputFrame, MoveData, HitInfo или StringName).
func enter(_payload: Variant = null) -> void:
	pass


## Вызывается один раз при выходе из состояния (сброс визуала, хитбоксов, флагов).
func exit() -> void:
	pass


## Основной детерминированный шаг (ровно 1 раз за физический тик).
## Возвращает StringName следующего состояния, либо &"" чтобы остаться в текущем.
func physics_step(_input: InputFrame, _state_frame: int) -> StringName:
	return &""


## Может ли боец автоматически поворачиваться лицом к сопернику в этом состоянии.
func allows_auto_facing() -> bool:
	return false


func is_crouching() -> bool:
	return false


func is_blocking() -> bool:
	return false


## Может ли состояние заблокировать удар указанного уровня (переопределяется в BlockState).
func can_block(_hit_level: MoveData.HitLevel) -> bool:
	return false


## Сериализация внутренних полей состояния для Rollback Netcode / Save State.
func save_state() -> Dictionary:
	return {}


func load_state(_state: Dictionary) -> void:
	pass


func reset_internal_state() -> void:
	pass
