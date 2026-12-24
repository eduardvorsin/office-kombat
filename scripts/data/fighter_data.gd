class_name FighterData
extends Resource
## Data-Driven профиль бойца: статы движения, габариты, графика (спрайтшит 4x5, стадии ранений и портрет),
## палитра для зеркального матча, нормалы, спецприемы и фаталити.

@export var fighter_id: StringName = &"coder"
@export var display_name: String = "FIGHTER"
@export var win_quote: String = ""
@export var max_hp: int = CombatConstants.DEFAULT_MAX_HP

@export_group("Visuals")
## Основной спрайтшит 4x5 (20 кадров: Idle..Knockdown + Row 5: WON POSE, WALK_3, CROUCH_ATTACK, SUPER_CHARGE).
@export var sprite_sheet: Texture2D
## Портрет 128x128 для верхней полосы BattleHUD.
@export var portrait: Texture2D
## Цвет сдвига одежды для P2 в зеркальном матче (когда оба выбрали одного бойца).
@export var mirror_shift_color: Color = Color(0.35, 0.72, 1.0, 1.0)

@export_group("Battle Damage Visuals")
## Стадия 1 (65%–34% HP): ссадины, синяки и потертости одежды.
@export var sprite_sheet_dmg1: Texture2D
## Стадия 2 (<= 33% HP): рассечённая бровь/губа с кровью, глубокие ссадины и рваная одежда.
@export var sprite_sheet_dmg2: Texture2D
## Побитый портрет стадии 1 для BattleHUD (65%–34% HP).
@export var portrait_dmg1: Texture2D
## Сильно побитый портрет стадии 2 для BattleHUD и экрана победителя (<= 33% HP).
@export var portrait_dmg2: Texture2D

@export_group("Body Dimensions (logical px)")
@export var body_width: float = 34.0
@export var standing_height: float = 88.0
@export var crouching_height: float = 56.0

@export_group("Movement")
@export var walk_forward_speed: float = 165.0
@export var walk_backward_speed: float = 130.0
@export var jump_velocity_y: float = -610.0
@export var jump_velocity_x: float = 195.0
@export var gravity: float = 1650.0

@export_group("Moveset")
@export var normal_moves: Array[MoveData] = []
@export var special_moves: Array[MoveData] = []
@export var super_moves: Array[MoveData] = []
@export var fatalities: Array[FatalityData] = []

@export_group("Win Screen Banter")
## Дружеские подколки на экране победителя (Шаг 9.2): ключ — fighter_id ПРОИГРАВШЕГО,
## значение — фраза победителя. Свой же fighter_id — реплика для зеркального матча.
## Если для пары фразы нет, показывается коронная win_quote.
@export var rival_taunts: Dictionary[StringName, String] = {}


## Реплика победителя, адресованная конкретному сопернику (или коронная цитата, если подколки нет).
func get_taunt_against(opponent_id: StringName) -> String:
	var taunt: String = rival_taunts.get(opponent_id, "")
	return taunt if taunt != "" else win_quote


## Детерминированная стадия боевых повреждений по целочисленному отношению HP (0: >65%, 1: 65%..34%, 2: <=33%).
static func compute_damage_stage(current_hp: int, max_hp_val: int) -> int:
	var safe_max: int = maxi(max_hp_val, 1)
	var clamped_hp: int = clampi(current_hp, 0, safe_max)
	var scaled_hp: int = clamped_hp * 100
	if scaled_hp > 65 * safe_max:
		return 0
	if scaled_hp > 33 * safe_max:
		return 1
	return 2


## Возвращает спрайтшит бойца для указанной стадии ранений (с откатом на базовый лист).
func get_sprite_sheet_for_stage(stage: int) -> Texture2D:
	if stage == 1:
		if sprite_sheet_dmg1 == null:
			sprite_sheet_dmg1 = _resolve_variant_texture(sprite_sheet, "_dmg1")
		return sprite_sheet_dmg1 if sprite_sheet_dmg1 != null else sprite_sheet
	if stage >= 2:
		if sprite_sheet_dmg2 == null:
			sprite_sheet_dmg2 = _resolve_variant_texture(sprite_sheet, "_dmg2")
		return sprite_sheet_dmg2 if sprite_sheet_dmg2 != null else get_sprite_sheet_for_stage(1)
	return sprite_sheet


## Возвращает портрет бойца для указанной стадии ранений (для HUD и экрана победителя).
func get_portrait_for_stage(stage: int) -> Texture2D:
	if stage == 1:
		if portrait_dmg1 == null:
			portrait_dmg1 = _resolve_variant_texture(portrait, "_dmg1")
		return portrait_dmg1 if portrait_dmg1 != null else portrait
	if stage >= 2:
		if portrait_dmg2 == null:
			portrait_dmg2 = _resolve_variant_texture(portrait, "_dmg2")
		return portrait_dmg2 if portrait_dmg2 != null else get_portrait_for_stage(1)
	return portrait


func _resolve_variant_texture(base_tex: Texture2D, suffix: String) -> Texture2D:
	if base_tex == null or base_tex.resource_path == "":
		return null
	var base_path: String = base_tex.resource_path
	var dot_idx: int = base_path.rfind(".")
	if dot_idx <= 0:
		return null
	var variant_path: String = base_path.substr(0, dot_idx) + suffix + base_path.substr(dot_idx)
	if not ResourceLoader.exists(variant_path):
		return null
	return load(variant_path) as Texture2D


## Возвращает объединенный список всех обычных, спец- и суперприемов (для CommandRecognizer).
func get_all_combat_moves() -> Array[MoveData]:
	var all_moves: Array[MoveData] = []
	all_moves.append_array(super_moves)
	all_moves.append_array(special_moves)
	all_moves.append_array(normal_moves)
	return all_moves
