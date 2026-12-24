class_name Loc
extends RefCounted
## Централизованная система локализации UI (EN / RU) с сохранением в user://settings.cfg.
##
## Правило детерминизма соблюдено: Loc используется ТОЛЬКО в UI и косметических тостах.
## Боевое ядро, физика, FSM, роллбек и хэши работают исключительно на канонических ID.

enum Lang { EN, RU }

const SETTINGS_PATH: String = "user://settings.cfg"

const _FIGHTER_NAMES_RU: Dictionary[String, String] = {
	"EDUARD": "ЭДУАРД",
	"RUSLAN": "РУСЛАН",
	"STASIE": "СТАСИ",
	"ASANALI": "АСАНАЛИ",
	"YAROSLAV": "ЯРОСЛАВ",
}

const _FIGHTER_IDS_RU: Dictionary[StringName, String] = {
	&"coder": "ЭДУАРД",
	&"bass": "РУСЛАН",
	&"phantom": "СТАСИ",
	&"tiger": "АСАНАЛИ",
	&"nova": "ЯРОСЛАВ",
}

const _WIN_QUOTES_ID_RU: Dictionary[StringName, String] = {
	&"coder": "Без сожалений — только в бой!",
	&"bass": "Прибавим громкости!",
	&"phantom": "Тсс... теперь моя очередь.",
	&"tiger": "Не эмобой, а настоящий мужик!",
	&"nova": "Думай, прежде чем бить.",
}

const _WIN_QUOTES_RAW_RU: Dictionary[String, String] = {
	"No regrets, just fight!": "Без сожалений — только в бой!",
	"Let's turn up the volume!": "Прибавим громкости!",
	"Shh... now it's my turn.": "Тсс... теперь моя очередь.",
	"Not an emoboy, just a real man!": "Не эмобой, а настоящий мужик!",
	"Think before you strike.": "Думай, прежде чем бить.",
}

const _TAUNTS_RU: Dictionary[String, String] = {
	"coder|bass": "Приглуши громкость, Руслан. Я дебажу твоё поражение.",
	"coder|phantom": "Тихая атака? Твой блок тоже молчал. Ноль блоков.",
	"coder|tiger": "Милые котики. Жаль, мой файрвол всех их заблокировал.",
	"coder|nova": "Ты всё ещё думал перед ударом, а я уже задеплоил.",
	"coder|coder": "Двое меня в одном офисе? Конфликт слияния решён.",

	"bass|coder": "Твой код компилируется. А вот защита — нет.",
	"bass|phantom": "Тсс? Извини, не расслышал за басами!",
	"bass|tiger": "Твои коты разбежались. Оказывается, они боятся сабвуферов.",
	"bass|nova": "Тушить свет? Не-а, включаем колонки НА ПОЛНУЮ!",
	"bass|bass": "Громче всех может быть только один. Угадай кто.",

	"phantom|coder": "Твой дедлайн? Тсс... он был вчера.",
	"phantom|bass": "Столько шума, а проиграл всё равно тихо.",
	"phantom|tiger": "Даже твои коты поняли, когда пора помолчать.",
	"phantom|nova": "Ты всё ещё обдумывал. А я уже ударила.",
	"phantom|phantom": "Тсс... тихая буря здесь может быть только одна.",

	"tiger|coder": "Мой кот прошёлся по твоей клавиатуре. Запушено в прод!",
	"tiger|bass": "Мои коты мурлычут громче твоего баса, бро.",
	"tiger|phantom": "Девять жизней, Стаси. А ты взяла только одну.",
	"tiger|nova": "Классные очки. Но коты в темноте видят лучше.",
	"tiger|tiger": "В этом переулке место только для одного настоящего кота.",

	"nova|coder": "Надо было подумать, прежде чем пушить в прод.",
	"nova|bass": "Громкая атака. Тихое поражение.",
	"nova|phantom": "Ты бьёшь быстро. Я бью один раз. Этого хватило.",
	"nova|tiger": "Тушите свет, котёнок. Марш обратно в переулок.",
	"nova|nova": "Две звезды, одно небо. Подумай об этом.",
}

const _MOVES_RU: Dictionary[String, String] = {
	"High Punch": "Высокий удар рукой",
	"Quick Jab": "Быстрый джеб",
	"Long Straight": "Длинный прямой",
	"Low Punch": "Низкий удар рукой",
	"High Kick": "Высокий удар ногой",
	"Low Kick": "Низкий удар ногой",
	"Uppercut": "Апперкот",
	"Sweep": "Подсечка",
	"Jump Kick": "Удар в прыжке",
	"Deadline Dash": "Рывок к дедлайну",
	"Coffee Toss": "Бросок кофе",
	"Matrix Strike": "Удар Матрицы",
	"Hotfix to Prod": "Хотфикс в прод",
	"Sonic Smash": "Звуковой удар",
	"1000dB Bass Drop": "Бас-дроп 1000 дБ",
	"Silent Break": "Тихий пролом",
	"Flash Rush": "Молниеносный натиск",
	"Silent Termination": "Тихое увольнение",
	"Feline Rage": "Кошачья ярость",
	"Alley Pounce": "Прыжок из переулка",
	"Apex Cat Blitz": "Кошачий блиц",
	"Starry Impact": "Звёздный импульс",
	"Cyber Cross": "Кибер-кросс",
	"Supernova Protocol": "Протокол Сверхновой",
}

const _SHORT_MOVES_RU: Dictionary[String, String] = {
	"High Punch": "В.РУКА",
	"Quick Jab": "Б.ДЖЕБ",
	"Long Straight": "ПРЯМОЙ",
	"Low Punch": "Н.РУКА",
	"High Kick": "В.НОГА",
	"Low Kick": "Н.НОГА",
}

const _FATALITIES_RU: Dictionary[StringName, String] = {
	&"blue_screen": "ФАТАЛЬНЫЙ СБОЙ: BSOD!",
	&"subwoofer_drop": "САБВУФЕР-АПОКАЛИПСИС!",
	&"silent_dismissal": "ТИХИЙ ВЫГОВОР!",
	&"cat_scratch_fever": "КОШАЧИЙ РАЗНОС!",
	&"lights_out": "ТУШИТЕ СВЕТ!",
	&"overtime": "ПЕРЕРАБОТКА!",
}

const _STAGES_RU: Dictionary[StringName, String] = {
	&"office": "IT-ОФИС",
	&"open_space": "ОПЕНСПЕЙС",
	&"bc_porch": "КРЫЛЬЦО БЦ",
	&"bc_corridor": "КОРИДОР БЦ",
	&"bc_lobby": "ХОЛЛ БЦ",
	&"supermarket": "СУПЕРМАРКЕТ",
}

const _STAGE_LOCATIONS_RU: Dictionary[StringName, String] = {
	&"office": "ЭТАЖ РАЗРАБОТКИ  •  ЗОЛОТОЙ ЧАС",
	&"open_space": "ЗАЛ РАЗРАБОТКИ  •  ЗЕЛЁНЫЕ ПЕРЕГОРОДКИ",
	&"bc_porch": "ЗИМНИЙ ВХОД  •  ГРАНИТНЫЕ СТУПЕНИ",
	&"bc_corridor": "МРАМОРНЫЙ ХОЛЛ  •  ЗОНА ПРИНТЕРОВ",
	&"bc_lobby": "СТЕКЛЯННЫЙ ВЕСТИБЮЛЬ  •  ГЛАВНЫЙ ВЫХОД",
	&"supermarket": "КАССА №3  •  ЧАЙНЫЙ РЯД",
}

static var _lang: Lang = Lang.EN
static var _loaded: bool = false


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		var code: String = String(cfg.get_value("ui", "language", "en")).to_lower()
		_lang = Lang.RU if code == "ru" else Lang.EN
	TranslationServer.set_locale("ru" if _lang == Lang.RU else "en")


static func get_lang() -> Lang:
	_ensure_loaded()
	return _lang


static func is_ru() -> bool:
	return get_lang() == Lang.RU


static func set_lang(new_lang: Lang) -> void:
	_ensure_loaded()
	var changed: bool = (_lang != new_lang)
	_lang = new_lang
	var code_str: String = "ru" if _lang == Lang.RU else "en"
	TranslationServer.set_locale(code_str)
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("ui", "language", code_str)
	cfg.save(SETTINGS_PATH)
	if changed:
		var tree: SceneTree = Engine.get_main_loop() as SceneTree
		var bus: Node = tree.root.get_node_or_null("CombatEvents") if tree != null else null
		if bus != null:
			bus.emit_signal(&"language_changed", &"ru" if _lang == Lang.RU else &"en")


static func toggle_lang() -> Lang:
	set_lang(Lang.EN if is_ru() else Lang.RU)
	return _lang


static func tr_pair(en: String, ru: String) -> String:
	return ru if is_ru() else en


static func lang_badge() -> String:
	return tr_pair("LANG: EN", "ЯЗЫК: RU")


static func lang_menu_item() -> String:
	return tr_pair("LANGUAGE: ENGLISH  ◀ ▶", "ЯЗЫК: РУССКИЙ  ◀ ▶")


static func mode_title(mode: GameSession.GameMode) -> String:
	match mode:
		GameSession.GameMode.VERSUS_CPU:
			return tr_pair("1P VS CPU", "1P ПРОТИВ ИИ")
		GameSession.GameMode.VERSUS_LOCAL:
			return tr_pair("2P LOCAL VERSUS", "2 ИГРОКА (ЛОКАЛЬНО)")
		GameSession.GameMode.ONLINE_VERSUS:
			return tr_pair("ONLINE VERSUS (P2P)", "ОНЛАЙН-БОЙ (P2P)")
		GameSession.GameMode.TRAINING:
			return tr_pair("TRAINING MODE", "ТРЕНИРОВКА")
		_:
			return tr_pair("VERSUS", "БОЙ")


static func difficulty_title(diff: GameSession.AIDifficulty) -> String:
	match diff:
		GameSession.AIDifficulty.EASY:
			return tr_pair("INTERN (EASY)", "СТАЖЁР (ЛЕГКО)")
		GameSession.AIDifficulty.MEDIUM:
			return tr_pair("MIDDLE (NORMAL)", "МИДДЛ (НОРМА)")
		GameSession.AIDifficulty.HARD:
			return tr_pair("SENIOR (HARD)", "СЕНЬОР (СЛОЖНО)")
		_:
			return tr_pair("NORMAL", "НОРМА")


static func difficulty_short(diff: GameSession.AIDifficulty) -> String:
	match diff:
		GameSession.AIDifficulty.EASY:
			return tr_pair("INTERN", "СТАЖЁР")
		GameSession.AIDifficulty.MEDIUM:
			return tr_pair("MIDDLE", "МИДДЛ")
		GameSession.AIDifficulty.HARD:
			return tr_pair("SENIOR", "СЕНЬОР")
		_:
			return tr_pair("MIDDLE", "МИДДЛ")


static func role_tag(tag: String) -> String:
	if not is_ru():
		return tag
	match tag:
		"CPU":
			return "ИИ"
		"DUMMY":
			return "МАНЕКЕН"
		"DMY":
			return "МНК"
		"YOU":
			return "ВЫ"
		"NET":
			return "СЕТЬ"
		"STAND":
			return "СТОЙКА"
		"CROUCH":
			return "ПРИСЕД"
		"AUTO-BLOCK":
			return "АВТОБЛОК"
		"JUMP":
			return "ПРЫЖОК"
		"CPU SPARRING":
			return "СПАРРИНГ ИИ"
		"P2 KEYBOARD":
			return "КЛАВИАТУРА P2"
		_:
			return tag


static func hit_level_title(level: MoveData.HitLevel) -> String:
	match level:
		MoveData.HitLevel.HIGH:
			return tr_pair("HIGH", "ВЕРХ")
		MoveData.HitLevel.MID:
			return tr_pair("MID", "СРЕД")
		MoveData.HitLevel.LOW:
			return tr_pair("LOW", "НИЗ")
		MoveData.HitLevel.OVERHEAD:
			return tr_pair("OVERHEAD", "СВЕРХУ")
		_:
			return tr_pair("UNBLOCK", "НЕБЛОК")


static func fatality_range_title(max_dist: float) -> String:
	if max_dist <= 170.0:
		return tr_pair("CLOSE", "ВБЛИЗИ")
	if max_dist <= 260.0:
		return tr_pair("SWEEP", "СРЕДНЯЯ")
	return tr_pair("FAR", "ДАЛЬНЯЯ")


static func round_reason(reason: String) -> String:
	if not is_ru():
		return reason
	match reason:
		"DOUBLE KO":
			return "ДВОЙНОЙ НОКАУТ"
		"DRAW":
			return "НИЧЬЯ"
		"TIME OVER":
			return "ВРЕМЯ ВЫШЛО"
		"FATALITY":
			return "ФАТАЛИТИ"
		_:
			return reason


static func hits_title(count: int) -> String:
	if not is_ru():
		return "%d HITS!" % count
	var mod10: int = count % 10
	var mod100: int = count % 100
	if mod10 >= 2 and mod10 <= 4 and not (mod100 >= 12 and mod100 <= 14):
		return "%d УДАРА!" % count
	return "%d УДАРОВ!" % count


static func fighter_name(data: FighterData) -> String:
	if data == null:
		return "???"
	if not is_ru():
		return data.display_name
	return _FIGHTER_IDS_RU.get(data.fighter_id, _FIGHTER_NAMES_RU.get(data.display_name.to_upper(), data.display_name))


static func fighter_name_str(raw: String) -> String:
	if not is_ru():
		return raw
	return _FIGHTER_NAMES_RU.get(raw.to_upper(), raw)


static func fighter_win_quote(data: FighterData) -> String:
	if data == null:
		return ""
	if not is_ru():
		return data.win_quote
	if _WIN_QUOTES_ID_RU.has(data.fighter_id):
		return _WIN_QUOTES_ID_RU[data.fighter_id]
	return fighter_win_quote_str(data.win_quote)


static func fighter_win_quote_str(raw: String) -> String:
	if not is_ru():
		return raw
	return _WIN_QUOTES_RAW_RU.get(raw, raw)


static func fighter_taunt(winner: FighterData, opponent_id: StringName) -> String:
	if winner == null:
		return ""
	if not is_ru():
		return winner.get_taunt_against(opponent_id)
	var key: String = "%s|%s" % [String(winner.fighter_id), String(opponent_id)]
	if _TAUNTS_RU.has(key):
		return _TAUNTS_RU[key]
	return fighter_win_quote(winner)


static func move_name(move: MoveData) -> String:
	if move == null:
		return "-"
	if not is_ru():
		return move.display_name
	return _MOVES_RU.get(move.display_name, move.display_name)


static func move_short_name(move: MoveData) -> String:
	if move == null:
		return "-"
	if is_ru():
		if _SHORT_MOVES_RU.has(move.display_name):
			return _SHORT_MOVES_RU[move.display_name]
		return move_name(move).to_upper()
	var words: PackedStringArray = move.display_name.to_upper().split(" ", false)
	if words.size() < 2:
		return move.display_name.to_upper()
	return words[0].left(1) + "." + " ".join(words.slice(1))


static func fatality_name(fat: FatalityData) -> String:
	if fat == null:
		return "-"
	if not is_ru():
		return fat.display_name
	return _FATALITIES_RU.get(fat.fatality_id, fat.display_name)


static func stage_name(stage: StageData) -> String:
	if stage == null:
		return ""
	if not is_ru():
		return stage.display_name
	return _STAGES_RU.get(stage.stage_id, stage.display_name)


static func stage_location(stage: StageData) -> String:
	if stage == null:
		return ""
	if not is_ru():
		return stage.location
	return _STAGE_LOCATIONS_RU.get(stage.stage_id, stage.location)
