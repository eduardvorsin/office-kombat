class_name GameSession
extends RefCounted
## Конфигурация текущего матча, формируемая в Main Menu и Character Select
## и передаваемая в MatchController.start_session().

enum GameMode {
	VERSUS_CPU,
	VERSUS_LOCAL,
	ONLINE_VERSUS,
	TRAINING,
}

enum AIDifficulty {
	EASY,    # Intern: медленная реакция, редко блокирует и почти не делает фаталити
	MEDIUM,  # Middle: сбалансированный аркадный соперник
	HARD,    # Senior: анти-эйр апперкотом, умный блок LOW/OVERHEAD, комбо и фаталити!
}

var mode: GameMode = GameMode.VERSUS_CPU
var ai_difficulty: AIDifficulty = AIDifficulty.MEDIUM
var p1_fighter: FighterData = null
var p2_fighter: FighterData = null
var p1_use_alt_palette: bool = false
var p2_use_alt_palette: bool = false
## Арена (Шаг 10.2): выбирается на экране STAGE SELECT, в онлайне приходит от хоста.
var stage: StageData = null
## Сетевые параметры для режима ONLINE_VERSUS (1 = Host/P1, 2 = Client/P2).
var local_player_id: int = 1
var online_input_delay: int = 2
var simulated_ping_ms: int = 0


func is_training() -> bool:
	return mode == GameMode.TRAINING


func is_vs_cpu() -> bool:
	return mode == GameMode.VERSUS_CPU


func is_online() -> bool:
	return mode == GameMode.ONLINE_VERSUS


func get_mode_title() -> String:
	return Loc.mode_title(mode)


static func get_difficulty_title(diff: AIDifficulty) -> String:
	return Loc.difficulty_title(diff)
