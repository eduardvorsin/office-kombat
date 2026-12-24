class_name HitInfo
extends RefCounted
## DTO (объект передачи данных) с описанием одного зарегистрированного попадания.
## Создается в MatchController._resolve_combat_hits() и рассылается через CombatEvents.

var attacker_id: int = 0
var defender_id: int = 0
var move: MoveData = null
## Направление удара (+1 вправо, -1 влево) — в эту сторону отбрасывает защищающегося.
var attack_dir: int = 1
## Мировая точка центра пересечения Hitbox и Hurtbox (позже здесь будут спавниться искры VFX).
var contact_point: Vector2 = Vector2.ZERO
var was_blocked: bool = false
var damage_dealt: int = 0
var is_counter: bool = false
var is_first_attack: bool = false
var combo_count: int = 1
var combo_total_damage: int = 0


func save_state() -> Dictionary:
	return {
		"attacker_id": attacker_id,
		"defender_id": defender_id,
		"move": move,
		"attack_dir": attack_dir,
		"contact_point": contact_point,
		"was_blocked": was_blocked,
		"damage_dealt": damage_dealt,
		"is_counter": is_counter,
		"is_first_attack": is_first_attack,
		"combo_count": combo_count,
		"combo_total_damage": combo_total_damage,
	}


static func from_state(state: Variant) -> HitInfo:
	if not (state is Dictionary):
		return null
	var d: Dictionary = state as Dictionary
	var info: HitInfo = HitInfo.new()
	info.attacker_id = int(d["attacker_id"])
	info.defender_id = int(d["defender_id"])
	info.move = d["move"] as MoveData
	info.attack_dir = int(d["attack_dir"])
	info.contact_point = d["contact_point"] as Vector2
	info.was_blocked = bool(d["was_blocked"])
	info.damage_dealt = int(d["damage_dealt"])
	info.is_counter = bool(d.get("is_counter", false))
	info.is_first_attack = bool(d.get("is_first_attack", false))
	info.combo_count = int(d.get("combo_count", 1))
	info.combo_total_damage = int(d.get("combo_total_damage", 0))
	return info
