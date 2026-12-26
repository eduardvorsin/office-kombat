class_name BattleHUD
extends CanvasLayer
## Аркадный интерфейс боя в стиле KOF 2002 UM (вешается на scenes/ui/battle_hud.tscn).
##
## Не содержит НИКАКОЙ игровой логики и не ссылается на Fighter или MatchController —
## только подписывается на CombatEvents и отправляет rematch_requested при клике на REMATCH.
##
## Шаг 9.1: верхний блок (угловые портреты, скошенные HP-шкалы, таймер, ромбы раундов) и нижние шкалы
## OVERDRIVE строятся кодом из кастомных контролов ArcadePortrait / ArcadeGauge / ArcadePlate.
## Из сцены берутся только Root, AnnouncerLabel, SubAnnouncerLabel и RematchButton.

const DAMAGE_HOLD_SECONDS: float = 0.35
const DAMAGE_DRAIN_SPEED: float = 48.0
const LOW_HP_PERCENT: float = 25.0
const TIMER_DANGER_SECONDS: int = 10
const NO_KEYS: int = -1

## Показывать ли кнопки REMATCH / MENU после матча. GameFlowOverlay выключает их,
## потому что вместо них показывает полноценный экран победителя (Шаг 9.2).
## На «голой» арене без меню они остаются единственным способом начать реванш.
var show_post_match_buttons: bool = true

# --- Раскладка (виртуальные пиксели 480x270); правая сторона P2 — зеркало левой ---
const SCREEN_WIDTH: float = 480.0
const PORTRAIT_RECT_P1: Rect2 = Rect2(6.0, 5.0, 34.0, 34.0)
const HP_RECT_P1: Rect2 = Rect2(44.0, 9.0, 170.0, 12.0)
const NAME_RECT_P1: Rect2 = Rect2(45.0, 23.0, 128.0, 11.0)
const ROUNDS_RECT_P1: Rect2 = Rect2(166.0, 23.0, 34.0, 9.0)
const TIMER_RECT: Rect2 = Rect2(218.0, 2.0, 44.0, 31.0)
const METER_RECT_P1: Rect2 = Rect2(12.0, 248.0, 150.0, 9.0)

var _p1_damage_hold: float = 0.0
var _p2_damage_hold: float = 0.0
var _banner_hide_timer: float = 0.0
var _pulse_banner: bool = false
var _pulse_time: float = 0.0
var _blink_time: float = 0.0

var _p1_portrait: ArcadePortrait = null
var _p2_portrait: ArcadePortrait = null
var _p1_hp: ArcadeGauge = null
var _p2_hp: ArcadeGauge = null
var _p1_name: Label = null
var _p2_name: Label = null
var _p1_chip_label: Label = null
var _p2_chip_label: Label = null
var _p1_round_marks: Array[ArcadePlate] = []
var _p2_round_marks: Array[ArcadePlate] = []
var _timer_label: Label = null
var _banner_band: Panel = null

var _char_select_button: Button = null
var _main_menu_button: Button = null
var _hint_bar: Label = null
var _net_stats_label: Label = null

var _finish_box: VBoxContainer = null
var _finish_gauge: ArcadeGauge = null
var _finish_range_label: Label = null
var _finish_hint_row: HBoxContainer = null
var _finish_hint_cache: String = ""

var _p1_combo_title: Label = null
var _p1_combo_sub: Label = null
var _p1_callout: Label = null
var _p2_combo_title: Label = null
var _p2_combo_sub: Label = null
var _p2_callout: Label = null

var _p1_combo_timer: float = 0.0
var _p2_combo_timer: float = 0.0
var _p1_combo_pop: float = 0.0
var _p2_combo_pop: float = 0.0
var _p1_callout_timer: float = 0.0
var _p2_callout_timer: float = 0.0

var _p1_meter: ArcadeGauge = null
var _p2_meter: ArcadeGauge = null
var _p1_meter_title: Label = null
var _p2_meter_title: Label = null
var _p1_meter_pct_label: Label = null
var _p2_meter_pct_label: Label = null
var _p1_meter_keys: HBoxContainer = null
var _p2_meter_keys: HBoxContainer = null
var _p1_meter_keys_set: int = -2
var _p2_meter_keys_set: int = -2
var _p1_meter_pct: int = 0
var _p2_meter_pct: int = 0
var _p1_meter_ready: bool = false
var _p2_meter_ready: bool = false
var _meter_pulse_time: float = 0.0

var _p1_base_name: String = "FIGHTER"
var _p2_base_name: String = "FIGHTER"
var _p1_fighter_data: FighterData = null
var _p2_fighter_data: FighterData = null
var _p2_role_tag: String = "P2"
var _is_training_hud: bool = false
var _is_online_hud: bool = false
var _last_win_quote: String = ""
var _last_winner_data: FighterData = null
var _last_banner_kind: StringName = &""
var _last_banner_round: int = 1
var _last_banner_winner_id: int = 0
var _last_banner_flawless: bool = false
var _last_banner_fatality_flag: bool = false
var _last_banner_reason: String = ""
var _last_banner_fatality_data: FatalityData = null

@onready var _root: Control = $Root
@onready var _announcer_label: Label = $Root/AnnouncerLabel
@onready var _sub_announcer_label: Label = $Root/SubAnnouncerLabel
@onready var _rematch_button: Button = $Root/RematchButton


func _ready() -> void:
	layer = 10
	_remove_legacy_top_bar()
	_setup_root()
	_build_top_bar()
	_build_announcer()
	_build_post_match_buttons()
	_build_hint_and_net_stats()
	_build_meter_widgets()
	_build_combo_callouts()
	_build_finish_box()

	_announcer_label.text = ""
	_sub_announcer_label.text = ""
	_refresh_banner_band()
	_set_post_match_buttons_visible(false)
	_rematch_button.pressed.connect(_on_rematch_pressed)

	CombatEvents.session_configured.connect(_on_session_configured)
	CombatEvents.status_toast_requested.connect(_on_status_toast_requested)
	CombatEvents.fighters_assigned.connect(_on_fighters_assigned)
	CombatEvents.match_started.connect(_on_match_started)
	CombatEvents.round_intro_started.connect(_on_round_intro_started)
	CombatEvents.round_fight_started.connect(_on_round_fight_started)
	CombatEvents.round_timer_updated.connect(_on_round_timer_updated)
	CombatEvents.fighter_health_changed.connect(_on_fighter_health_changed)
	CombatEvents.fighter_meter_changed.connect(_on_fighter_meter_changed)
	CombatEvents.finish_him_triggered.connect(_on_finish_him_triggered)
	CombatEvents.finish_him_status_updated.connect(_on_finish_him_status_updated)
	CombatEvents.fatality_triggered.connect(_on_fatality_triggered)
	CombatEvents.super_activated.connect(_on_super_activated)
	CombatEvents.hit_landed.connect(_on_hit_landed)
	CombatEvents.round_ended.connect(_on_round_ended)
	CombatEvents.win_pose_started.connect(_on_win_pose_started)
	CombatEvents.match_ended.connect(_on_match_ended)
	CombatEvents.round_pips_synced.connect(_on_round_pips_synced)
	CombatEvents.net_stats_updated.connect(_on_net_stats_updated)
	CombatEvents.language_changed.connect(_on_language_changed)


func _process(delta: float) -> void:
	_p1_damage_hold = _step_damage_trail(_p1_hp, _p1_damage_hold, delta)
	_p2_damage_hold = _step_damage_trail(_p2_hp, _p2_damage_hold, delta)
	_step_low_hp_blink(delta)

	if _banner_hide_timer > 0.0:
		_banner_hide_timer -= delta
		if _banner_hide_timer <= 0.0:
			_announcer_label.text = ""
			_sub_announcer_label.text = ""
			_pulse_banner = false
			_refresh_banner_band()

	if _pulse_banner:
		_pulse_time += delta
		var alpha: float = 0.72 + 0.28 * sin(_pulse_time * 12.0)
		_announcer_label.modulate.a = alpha
	else:
		_announcer_label.modulate.a = 1.0

	_step_combo_hud(delta)
	_step_meter_pulse(delta)


## Шлейф урона: сначала держится DAMAGE_HOLD_SECONDS, затем плавно «догоняет» основную заливку.
func _step_damage_trail(gauge: ArcadeGauge, hold: float, delta: float) -> float:
	if gauge.trail_value <= gauge.value:
		gauge.trail_value = gauge.value
		return 0.0
	if hold > 0.0:
		return maxf(hold - delta, 0.0)
	gauge.trail_value = move_toward(gauge.trail_value, gauge.value, DAMAGE_DRAIN_SPEED * delta)
	return 0.0


## Аркадная классика: при низком HP шкала мигает красным, подсказывая «еще удар — и всё».
func _step_low_hp_blink(delta: float) -> void:
	_blink_time += delta
	var wave: float = 0.5 + 0.5 * sin(_blink_time * 10.0)
	for gauge: ArcadeGauge in [_p1_hp, _p2_hp]:
		if gauge.value > 0.0 and gauge.value <= LOW_HP_PERCENT:
			gauge.set_fill_colors(
				ArcadeStyle.HP_TOP.lerp(ArcadeStyle.HP_DANGER_TOP, wave),
				ArcadeStyle.HP_BOTTOM.lerp(ArcadeStyle.HP_DANGER_BOTTOM, wave)
			)
		else:
			gauge.set_fill_colors(ArcadeStyle.HP_TOP, ArcadeStyle.HP_BOTTOM)


func _on_session_configured(p2_role_tag: String, is_training: bool) -> void:
	_p2_role_tag = p2_role_tag if p2_role_tag != "" else "P2"
	_is_training_hud = is_training
	_is_online_hud = (_p2_role_tag == "NET" or _p2_role_tag == "YOU")
	if not _is_online_hud and _net_stats_label != null:
		_net_stats_label.visible = false
		_net_stats_label.text = ""
	if _char_select_button != null:
		_char_select_button.text = Loc.tr_pair("ONLINE LOBBY", "ОНЛАЙН-ЛОББИ") if _is_online_hud else Loc.tr_pair("FIGHTER SELECT", "ВЫБОР БОЙЦА")
	_refresh_names_and_chips()
	_refresh_hint_bar()
	_refresh_meter_visual(1)
	_refresh_meter_visual(2)


func _on_net_stats_updated(status_line: String, is_desynced: bool) -> void:
	if _net_stats_label == null:
		return
	_net_stats_label.visible = _is_online_hud and status_line != ""
	_net_stats_label.text = status_line
	_net_stats_label.add_theme_color_override(
		&"font_color",
		Color(1.0, 0.36, 0.36, 1.0) if is_desynced else Color(0.48, 0.94, 0.72, 0.95)
	)


func _on_status_toast_requested(message: String, p2_role_tag: String) -> void:
	if p2_role_tag != "":
		_p2_role_tag = p2_role_tag
		_refresh_p2_name_label()
		_refresh_meter_visual(2)
	_show_banner("", message, ArcadeStyle.NEON_CYAN, 1.35, false)


func _on_fighters_assigned(p1_data: FighterData, p2_data: FighterData) -> void:
	if CombatEvents.is_resimulating:
		return
	_p1_fighter_data = p1_data
	_p2_fighter_data = p2_data


func _on_match_started(
	p1_name: String,
	p2_name: String,
	p1_portrait: Texture2D,
	p2_portrait: Texture2D
) -> void:
	if CombatEvents.is_resimulating:
		return
	_p1_base_name = p1_name
	_p2_base_name = p2_name
	_refresh_names_and_chips()
	_refresh_hint_bar()
	_refresh_meter_visual(1)
	_refresh_meter_visual(2)
	_p1_portrait.texture = p1_portrait
	_p2_portrait.texture = p2_portrait
	_p1_hp.value = 100.0
	_p1_hp.trail_value = 100.0
	_p2_hp.value = 100.0
	_p2_hp.trail_value = 100.0
	_update_round_pips(0, 0)
	_set_post_match_buttons_visible(false)
	_hide_finish_box()
	_clear_combo_and_callouts()
	_last_win_quote = ""
	_last_winner_data = null
	_last_banner_kind = &""


func _on_round_intro_started(round_number: int) -> void:
	if CombatEvents.is_resimulating:
		return
	_set_post_match_buttons_visible(false)
	_hide_finish_box()
	_clear_combo_and_callouts()
	_last_win_quote = ""
	_last_winner_data = null
	_last_banner_kind = &"round_intro"
	_last_banner_round = round_number
	_show_banner(Loc.tr_pair("ROUND %d", "РАУНД %d") % round_number, "", ArcadeStyle.GOLD, 0.0, false)


func _on_round_fight_started(_round_number: int) -> void:
	if CombatEvents.is_resimulating:
		return
	_hide_finish_box()
	_clear_combo_and_callouts()
	_last_banner_kind = &"fight"
	_show_banner(Loc.tr_pair("FIGHT!", "В БОЙ!"), "", Color(1.0, 0.36, 0.16, 1.0), 0.75, false)


func _on_round_timer_updated(seconds_left: int) -> void:
	if CombatEvents.is_resimulating:
		return
	_timer_label.text = "--" if seconds_left < 0 else "%02d" % seconds_left
	if seconds_left >= 0 and seconds_left <= TIMER_DANGER_SECONDS:
		ArcadeStyle.apply_text_gradient(_timer_label, Color("#ffd0c0"), Color("#ff4a2a"), Color("#a80c0c"))
	else:
		ArcadeStyle.apply_text_gradient(_timer_label)


func _on_fighter_health_changed(player_id: int, current_hp: int, max_hp: int) -> void:
	if CombatEvents.is_resimulating:
		return
	var percent: float = clampf(float(current_hp) / float(maxi(max_hp, 1)) * 100.0, 0.0, 100.0)
	var gauge: ArcadeGauge = _p1_hp if player_id == 1 else _p2_hp
	var took_damage: bool = percent < gauge.value
	gauge.value = percent
	var hold: float = DAMAGE_HOLD_SECONDS
	if not took_damage:
		gauge.trail_value = percent
		hold = 0.0
	if player_id == 1:
		_p1_damage_hold = hold
		if _p1_fighter_data != null and _p1_portrait != null:
			var p1_stage: int = FighterData.compute_damage_stage(current_hp, max_hp)
			_p1_portrait.texture = _p1_fighter_data.get_portrait_for_stage(p1_stage)
	else:
		_p2_damage_hold = hold
		if _p2_fighter_data != null and _p2_portrait != null:
			var p2_stage: int = FighterData.compute_damage_stage(current_hp, max_hp)
			_p2_portrait.texture = _p2_fighter_data.get_portrait_for_stage(p2_stage)


func _on_fighter_meter_changed(player_id: int, current_meter: int, max_meter: int) -> void:
	if CombatEvents.is_resimulating:
		return
	var pct: int = clampi((current_meter * 100) / maxi(max_meter, 1), 0, 100)
	var is_ready: bool = (current_meter >= max_meter)
	if player_id == 1:
		_p1_meter_pct = pct
		_p1_meter_ready = is_ready
	else:
		_p2_meter_pct = pct
		_p2_meter_ready = is_ready
	_refresh_meter_visual(player_id)


func _on_super_activated(player_id: int, move: MoveData, _origin_pos: Vector2) -> void:
	if CombatEvents.is_resimulating or move == null:
		return
	var is_p1: bool = (player_id == 1)
	var callout_lbl: Label = _p1_callout if is_p1 else _p2_callout
	if callout_lbl == null:
		return
	callout_lbl.text = "%s  •  %s" % [Loc.tr_pair("OVERDRIVE!", "ОВЕРДРАЙВ!"), Loc.move_name(move).to_upper()]
	callout_lbl.add_theme_color_override(&"font_color", ArcadeStyle.GOLD)
	callout_lbl.visible = true
	if is_p1:
		_p1_callout_timer = 1.45
	else:
		_p2_callout_timer = 1.45


func _on_finish_him_triggered(winner_id: int, _loser_id: int, _input_hint: String) -> void:
	if CombatEvents.is_resimulating:
		return
	# Саму комбинацию теперь показывает строка иконок под таймером добивания (_update_finish_hint).
	_last_banner_kind = &"finish_him"
	_last_banner_winner_id = winner_id
	var sub: String = Loc.tr_pair("CPU PREPARES FATALITY!", "ИИ ГОТОВИТ ФАТАЛИТИ!") if _key_set_for(winner_id) == NO_KEYS and _is_cpu_tag() else ""
	_show_banner(Loc.tr_pair("FINISH HIM!", "ДОБЕЙ ЕГО!"), sub, Color(1.0, 0.16, 0.14, 1.0), 0.0, true)


func _on_finish_him_status_updated(
	winner_id: int,
	ticks_left: int,
	total_ticks: int,
	in_range: bool,
	range_text: String,
	fatality_data: FatalityData,
	winner_facing_dir: int
) -> void:
	if CombatEvents.is_resimulating or _finish_box == null:
		return
	_finish_box.visible = true
	_finish_gauge.value = clampf(float(ticks_left) / float(maxi(total_ticks, 1)) * 100.0, 0.0, 100.0)
	if winner_id == 2 and _is_cpu_tag():
		_finish_range_label.text = Loc.tr_pair("DANGER! CPU FINISHER", "ОПАСНОСТЬ! ДОБИВАНИЕ ИИ")
		_finish_range_label.add_theme_color_override(&"font_color", Color(1.0, 0.36, 0.32, 1.0))
	else:
		_finish_range_label.text = range_text
		_finish_range_label.add_theme_color_override(
			&"font_color",
			Color(0.32, 1.0, 0.52, 1.0) if in_range else ArcadeStyle.GOLD
		)
	_update_finish_hint(winner_id, fatality_data, winner_facing_dir)


## Подсказка фаталити иконками: стрелки рисуются с учетом того, куда СЕЙЧАС смотрит победитель
## (FORWARD у бойца справа — это ←), и перестраиваются, если он перепрыгнул соперника.
func _update_finish_hint(winner_id: int, fatality_data: FatalityData, facing_dir: int) -> void:
	var key_set: int = _key_set_for(winner_id)
	if key_set == NO_KEYS and _is_online_hud:
		key_set = InputGlyph.KeySet.P1  # удаленный соперник играет со своих WASD + F/G/R/T
	var cache: String = ""
	if fatality_data != null and key_set != NO_KEYS:
		cache = "%s|%d|%d|%d" % [fatality_data.fatality_id, signi(facing_dir), key_set, int(Loc.get_lang())]
	if cache == _finish_hint_cache:
		return
	_finish_hint_cache = cache
	_clear_children(_finish_hint_row)
	_finish_hint_row.visible = (cache != "")
	if cache == "":
		return
	_finish_hint_row.add_child(ArcadeStyle.make_label(Loc.tr_pair("P%d FATALITY", "P%d ФАТАЛИТИ") % winner_id, 7, Color("#ff6a5a"), 2))
	_finish_hint_row.add_child(
		InputGlyph.build_sequence(fatality_data.input_sequence, key_set as InputGlyph.KeySet, facing_dir, 12.0)
	)


func _on_fatality_triggered(_attacker_id: int, fatality_data: FatalityData) -> void:
	if CombatEvents.is_resimulating:
		return
	_hide_finish_box()
	_last_banner_kind = &"fatality"
	_last_banner_fatality_data = fatality_data
	var sub: String = Loc.fatality_name(fatality_data) if fatality_data != null else ""
	_show_banner(Loc.tr_pair("FATALITY!", "ФАТАЛИТИ!"), sub, Color(0.95, 0.08, 0.1, 1.0), 0.0, true)


func _on_hit_landed(hit_info: HitInfo) -> void:
	if CombatEvents.is_resimulating or hit_info == null:
		return
	var is_p1: bool = (hit_info.attacker_id == 1)

	if hit_info.combo_count >= 2:
		var title_lbl: Label = _p1_combo_title if is_p1 else _p2_combo_title
		var sub_lbl: Label = _p1_combo_sub if is_p1 else _p2_combo_sub
		var praise: String = ""
		if hit_info.combo_count >= 4:
			praise = Loc.tr_pair("DEADLINE FURY!  •  ", "ЯРОСТЬ ДЕДЛАЙНА!  •  ")
		elif hit_info.combo_count == 3:
			praise = Loc.tr_pair("GREAT!  •  ", "ОТЛИЧНО!  •  ")
		title_lbl.text = Loc.hits_title(hit_info.combo_count)
		sub_lbl.text = Loc.tr_pair("%s%d DMG", "%s%d УРН") % [praise, hit_info.combo_total_damage]
		title_lbl.visible = true
		sub_lbl.visible = true
		if is_p1:
			_p1_combo_timer = 1.35
			_p1_combo_pop = 1.0
		else:
			_p2_combo_timer = 1.35
			_p2_combo_pop = 1.0

	if hit_info.is_first_attack or hit_info.is_counter:
		var callout_lbl: Label = _p1_callout if is_p1 else _p2_callout
		var call_text: String = ""
		var call_color: Color = Color(1.0, 0.45, 0.2, 1.0)
		if hit_info.is_first_attack and hit_info.is_counter:
			call_text = Loc.tr_pair("FIRST ATTACK! • COUNTER!", "ПЕРВЫЙ УДАР! • КОНТР-УДАР!")
			call_color = ArcadeStyle.GOLD
		elif hit_info.is_first_attack:
			call_text = Loc.tr_pair("FIRST ATTACK!", "ПЕРВЫЙ УДАР!")
			call_color = ArcadeStyle.NEON_CYAN
		else:
			call_text = Loc.tr_pair("COUNTER!", "КОНТР-УДАР!")
			call_color = Color(1.0, 0.42, 0.18, 1.0)
		callout_lbl.text = call_text
		callout_lbl.add_theme_color_override(&"font_color", call_color)
		callout_lbl.visible = true
		if is_p1:
			_p1_callout_timer = 1.2
		else:
			_p2_callout_timer = 1.2


func _on_round_ended(winner_id: int, p1_wins: int, p2_wins: int, is_flawless: bool, reason: String) -> void:
	if CombatEvents.is_resimulating:
		return
	_hide_finish_box()
	_update_round_pips(p1_wins, p2_wins)
	_last_banner_kind = &"round_end"
	_last_banner_winner_id = winner_id
	_last_banner_flawless = is_flawless
	_last_banner_reason = reason
	_render_round_end_banner()


func _render_round_end_banner() -> void:
	if _last_banner_winner_id == 0:
		var title: String = Loc.round_reason(_last_banner_reason) if _last_banner_reason != "" else Loc.tr_pair("DRAW", "НИЧЬЯ")
		_show_banner(title, Loc.tr_pair("NO CONTEST", "БЕЗ ПОБЕДИТЕЛЯ"), Color(0.85, 0.88, 0.95, 1.0), 0.0, false)
		return

	var win_label: String = _winner_title(_last_banner_winner_id, false)
	var is_fat: bool = (_last_banner_reason == "FATALITY")
	var main_text: String = Loc.tr_pair("FATALITY!", "ФАТАЛИТИ!") if is_fat else win_label
	var sub_parts: PackedStringArray = PackedStringArray()
	if is_fat:
		sub_parts.append(win_label)
	elif _last_banner_reason != "":
		sub_parts.append(Loc.round_reason(_last_banner_reason))
	if _last_banner_flawless:
		sub_parts.append(Loc.tr_pair("FLAWLESS VICTORY", "ЧИСТАЯ ПОБЕДА"))

	var main_color: Color = Color(1.0, 0.1, 0.12, 1.0) if is_fat else ArcadeStyle.GOLD
	_show_banner(main_text, "  •  ".join(sub_parts), main_color, 0.0, is_fat)


func _on_win_pose_started(_winner_id: int, fighter_data: FighterData, _winner_pos: Vector2) -> void:
	if CombatEvents.is_resimulating or fighter_data == null or fighter_data.win_quote == "":
		return
	_last_winner_data = fighter_data
	_last_win_quote = fighter_data.win_quote
	var quote_str: String = "\"%s\"" % Loc.fighter_win_quote(fighter_data)
	if _sub_announcer_label.text == "":
		_sub_announcer_label.text = quote_str
	elif not _sub_announcer_label.text.contains(quote_str):
		_sub_announcer_label.text = "%s  •  %s" % [_sub_announcer_label.text, quote_str]
	_refresh_banner_band()


func _on_match_ended(winner_id: int, is_fatality: bool, is_flawless: bool) -> void:
	if CombatEvents.is_resimulating:
		return
	_last_banner_kind = &"match_end"
	_last_banner_winner_id = winner_id
	_last_banner_fatality_flag = is_fatality
	_last_banner_flawless = is_flawless
	_render_match_end_banner()
	_set_post_match_buttons_visible(true)


func _render_match_end_banner() -> void:
	var sub_parts: PackedStringArray = PackedStringArray()
	if _last_banner_fatality_flag:
		sub_parts.append(Loc.tr_pair("FATALITY", "ФАТАЛИТИ"))
	if _last_banner_flawless:
		sub_parts.append(Loc.tr_pair("FLAWLESS VICTORY", "ЧИСТАЯ ПОБЕДА"))
	var quote_text: String = Loc.fighter_win_quote(_last_winner_data) if _last_winner_data != null else Loc.fighter_win_quote_str(_last_win_quote)
	if quote_text != "":
		sub_parts.append("\"%s\"" % quote_text)
	_show_banner(
		_winner_title(_last_banner_winner_id, true),
		"  •  ".join(sub_parts),
		ArcadeStyle.GOLD,
		0.0,
		false
	)


func _winner_title(winner_id: int, is_match: bool) -> String:
	if winner_id == 0:
		return Loc.tr_pair("DRAW GAME", "НИЧЬЯ")
	if winner_id == 2 and _is_cpu_tag():
		return Loc.tr_pair("CPU WINS MATCH!", "ПОБЕДИЛ ИИ!") if is_match else Loc.tr_pair("CPU WINS", "РАУНД ЗА ИИ")
	if is_match:
		return Loc.tr_pair("PLAYER %d WINS MATCH!", "ПОБЕДИЛ ИГРОК %d!") % winner_id
	return Loc.tr_pair("PLAYER %d WINS", "ИГРОК %d ПОБЕДИЛ") % winner_id


func _refresh_names_and_chips() -> void:
	if _p1_chip_label != null:
		if _p2_role_tag == "NET":
			_p1_chip_label.text = Loc.role_tag("YOU")
		elif _p2_role_tag == "YOU":
			_p1_chip_label.text = Loc.role_tag("NET")
		else:
			_p1_chip_label.text = "1P"
	if _p1_name != null:
		_p1_name.text = Loc.fighter_name_str(_p1_base_name)
	_refresh_p2_name_label()


func _refresh_p2_name_label() -> void:
	if _p2_name == null:
		return
	_p2_name.text = Loc.fighter_name_str(_p2_base_name)
	var raw_tag: String = "2P" if _p2_role_tag == "P2" else _p2_role_tag
	_p2_chip_label.text = Loc.role_tag(raw_tag)


func _on_round_pips_synced(p1_wins: int, p2_wins: int, is_match_over: bool) -> void:
	if CombatEvents.is_resimulating:
		return
	_update_round_pips(p1_wins, p2_wins)
	_set_post_match_buttons_visible(is_match_over)


func _refresh_hint_bar() -> void:
	if _hint_bar == null:
		return
	if _is_online_hud:
		_hint_bar.text = Loc.tr_pair(
			"[ESC] Leave / Moves  [F1] Debug  [F4] Bot Pilot  [F9] Music  [F11] Fullscreen",
			"[ESC] Выход / Приёмы  [F1] Отладка  [F4] ИИ-пилот  [F9] Музыка  [F11] Экран"
		)
	elif _is_training_hud:
		_hint_bar.text = Loc.tr_pair(
			"[ESC] Moves  [F1] Debug  [F2/F3] Fighter  [F4] Dummy  [1/2] Save/Load  [3] RB  [F9] Music  [F11] Full",
			"[ESC] Приёмы  [F1] Отладка  [F2/F3] Боец  [F4] Манекен  [1/2] Снимок  [3] Тест  [F9] Музыка  [F11] Экран"
		)
	else:
		_hint_bar.text = Loc.tr_pair(
			"[ESC] Moves  [F1] Debug  [F2/F3] Fighter  [1/2] Save/Load  [3] RB  [F9] Music  [F11] Full",
			"[ESC] Приёмы  [F1] Отладка  [F2/F3] Боец  [1/2] Снимок  [3] Тест  [F9] Музыка  [F11] Экран"
		)


func _on_language_changed(_lang: StringName) -> void:
	_refresh_names_and_chips()
	_refresh_hint_bar()
	_refresh_meter_visual(1)
	_refresh_meter_visual(2)
	if _rematch_button != null:
		_rematch_button.text = Loc.tr_pair("REMATCH", "РЕВАНШ")
	if _char_select_button != null:
		_char_select_button.text = Loc.tr_pair("ONLINE LOBBY", "ОНЛАЙН-ЛОББИ") if _is_online_hud else Loc.tr_pair("FIGHTER SELECT", "ВЫБОР БОЙЦА")
	if _main_menu_button != null:
		_main_menu_button.text = Loc.tr_pair("MAIN MENU", "ГЛАВНОЕ МЕНЮ")
	_finish_hint_cache = ""
	if _banner_band != null and _banner_band.visible:
		match _last_banner_kind:
			&"round_intro":
				_show_banner(Loc.tr_pair("ROUND %d", "РАУНД %d") % _last_banner_round, "", ArcadeStyle.GOLD, _banner_hide_timer, false)
			&"fight":
				_show_banner(Loc.tr_pair("FIGHT!", "В БОЙ!"), "", Color(1.0, 0.36, 0.16, 1.0), _banner_hide_timer, false)
			&"finish_him":
				var sub: String = Loc.tr_pair("CPU PREPARES FATALITY!", "ИИ ГОТОВИТ ФАТАЛИТИ!") if _key_set_for(_last_banner_winner_id) == NO_KEYS and _is_cpu_tag() else ""
				_show_banner(Loc.tr_pair("FINISH HIM!", "ДОБЕЙ ЕГО!"), sub, Color(1.0, 0.16, 0.14, 1.0), 0.0, true)
			&"fatality":
				var fat_sub: String = Loc.fatality_name(_last_banner_fatality_data) if _last_banner_fatality_data != null else ""
				_show_banner(Loc.tr_pair("FATALITY!", "ФАТАЛИТИ!"), fat_sub, Color(0.95, 0.08, 0.1, 1.0), 0.0, true)
			&"round_end":
				_render_round_end_banner()
			&"match_end":
				_render_match_end_banner()


func _on_rematch_pressed() -> void:
	CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
	CombatEvents.rematch_requested.emit()


func _on_char_select_pressed() -> void:
	CombatEvents.ui_sfx_requested.emit(&"ui_confirm")
	CombatEvents.character_select_requested.emit()


func _on_main_menu_pressed() -> void:
	CombatEvents.ui_sfx_requested.emit(&"ui_back")
	CombatEvents.main_menu_requested.emit()


func _set_post_match_buttons_visible(show_buttons: bool) -> void:
	show_buttons = show_buttons and show_post_match_buttons
	_rematch_button.visible = show_buttons
	if _char_select_button != null:
		_char_select_button.visible = show_buttons
	if _main_menu_button != null:
		_main_menu_button.visible = show_buttons


func _show_banner(title: String, subtitle: String, color: Color, duration: float, pulse: bool) -> void:
	_announcer_label.text = title
	if title != "":
		ArcadeStyle.apply_text_gradient_from(_announcer_label, color)
	_sub_announcer_label.text = subtitle
	_banner_hide_timer = duration
	_pulse_banner = pulse
	_pulse_time = 0.0
	_refresh_banner_band()


## Полупрозрачная лента за аннонсером в верхней небесной зоне (не перекрывает победную стойку бойца).
func _refresh_banner_band() -> void:
	if _banner_band == null:
		return
	var has_title: bool = _announcer_label.text != ""
	var has_sub: bool = _sub_announcer_label.text != ""
	_banner_band.visible = has_title or has_sub
	if not _banner_band.visible:
		return
	if has_title and has_sub:
		_banner_band.offset_top = 41.0
		_banner_band.offset_bottom = 77.0
		_announcer_label.offset_top = 42.0
		_announcer_label.offset_bottom = 63.0
		_sub_announcer_label.offset_top = 62.0
		_sub_announcer_label.offset_bottom = 76.0
	elif has_title:
		_banner_band.offset_top = 43.0
		_banner_band.offset_bottom = 69.0
		_announcer_label.offset_top = 43.0
		_announcer_label.offset_bottom = 69.0
	else:
		_banner_band.offset_top = 42.0
		_banner_band.offset_bottom = 60.0
		_sub_announcer_label.offset_top = 42.0
		_sub_announcer_label.offset_bottom = 60.0
	ArcadeStyle.sync_text_gradient(_announcer_label)


## Какими клавишами этот игрок управляет локально (для иконок кнопок) или NO_KEYS для CPU / сетевого соперника.
## Если игрок сейчас играет на геймпаде (Шаг 11.1) — кнопками пада: Y / X / B / A или △ / □ / ○ / ✕.
func _key_set_for(player_id: int) -> int:
	if player_id == 1:
		if _p2_role_tag == "YOU":
			return NO_KEYS
		return InputGlyph.key_set_for(0 if _is_online_hud else 1, InputGlyph.KeySet.P1)
	if _is_cpu_tag() or _p2_role_tag == "NET":
		return NO_KEYS
	# В онлайне локальный игрок всегда играет с клавиш P1 (WASD + F/G/R/T), даже если он P2.
	if _p2_role_tag == "YOU":
		return InputGlyph.key_set_for(0, InputGlyph.KeySet.P1)
	return InputGlyph.key_set_for(2, InputGlyph.KeySet.P2)


func _is_cpu_tag() -> bool:
	return _p2_role_tag.begins_with("CPU")


func _update_round_pips(p1_wins: int, p2_wins: int) -> void:
	for i: int in range(_p1_round_marks.size()):
		# Для P1 заполняем ближе к центру экрана (справа налево).
		var p1_index_from_center: int = _p1_round_marks.size() - 1 - i
		_set_round_mark(_p1_round_marks[i], p1_index_from_center < p1_wins)
		_set_round_mark(_p2_round_marks[i], i < p2_wins)


func _set_round_mark(mark: ArcadePlate, won: bool) -> void:
	if won:
		mark.set_fill(ArcadeStyle.GOLD_LIGHT, ArcadeStyle.GOLD_DEEP, Color(ArcadeStyle.GOLD, 0.45))
	else:
		mark.set_fill(ArcadeStyle.NAVY_PANEL, ArcadeStyle.INK)


# =====================================================================
#  ПОСТРОЕНИЕ ИНТЕРФЕЙСА
# =====================================================================

## Ветка TopBar (ProgressBar-шкалы Этапа 4) больше не нужна: всё верхнее табло рисуют кастомные контролы.
## Если она еще есть в battle_hud.tscn — убираем её на лету (а в редакторе её можно просто удалить).
func _remove_legacy_top_bar() -> void:
	var legacy: Node = get_node_or_null("Root/TopBar")
	if legacy != null:
		legacy.queue_free()


func _setup_root() -> void:
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.offset_left = 0.0
	_root.offset_top = 0.0
	_root.offset_right = 0.0
	_root.offset_bottom = 0.0
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build_top_bar() -> void:
	_p1_portrait = _make_portrait(PORTRAIT_RECT_P1, false, ArcadeStyle.P1_ACCENT)
	_p2_portrait = _make_portrait(_mirror(PORTRAIT_RECT_P1), true, ArcadeStyle.P2_ACCENT)

	# HP «прибита» к центру экрана: P1 теряет полосу с левого края, P2 — с правого.
	_p1_hp = _make_gauge(HP_RECT_P1)
	_p1_hp.configure(true, true, true)
	_p2_hp = _make_gauge(_mirror(HP_RECT_P1))
	_p2_hp.configure(false, false, true)
	for gauge: ArcadeGauge in [_p1_hp, _p2_hp]:
		gauge.value = 100.0
		gauge.trail_value = 100.0

	var p1_row: HBoxContainer = _make_name_row(NAME_RECT_P1, true)
	var p2_row: HBoxContainer = _make_name_row(_mirror(NAME_RECT_P1), false)
	_p1_chip_label = _add_player_chip(p1_row, "1P", ArcadeStyle.P1_ACCENT)
	_p1_name = _add_name_label(p1_row)
	_p2_name = _add_name_label(p2_row)
	_p2_chip_label = _add_player_chip(p2_row, "2P", ArcadeStyle.P2_ACCENT)

	_p1_round_marks = _make_round_marks(ROUNDS_RECT_P1, BoxContainer.ALIGNMENT_END)
	_p2_round_marks = _make_round_marks(_mirror(ROUNDS_RECT_P1), BoxContainer.ALIGNMENT_BEGIN)
	_update_round_pips(0, 0)

	var timer_plate: ArcadePlate = ArcadePlate.new()
	timer_plate.shape = ArcadePlate.Shape.SHIELD
	timer_plate.cut = 8.0
	timer_plate.position = TIMER_RECT.position
	timer_plate.size = TIMER_RECT.size
	_root.add_child(timer_plate)

	_timer_label = ArcadeStyle.make_label("99", 22, Color.WHITE, 3)
	_timer_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_timer_label.offset_top = -2.0
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	timer_plate.add_child(_timer_label)
	ArcadeStyle.apply_text_gradient(_timer_label)


func _build_announcer() -> void:
	_banner_band = Panel.new()
	_banner_band.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_banner_band.offset_left = 48.0
	_banner_band.offset_right = -48.0
	_banner_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var band_style: StyleBoxFlat = StyleBoxFlat.new()
	band_style.bg_color = Color(ArcadeStyle.NAVY_DEEP, 0.50)
	band_style.border_color = Color(ArcadeStyle.GOLD, 0.85)
	band_style.border_width_top = 1
	band_style.border_width_bottom = 1
	band_style.set_corner_radius_all(2)
	_banner_band.add_theme_stylebox_override(&"panel", band_style)
	_root.add_child(_banner_band)
	_root.move_child(_banner_band, 0)

	_announcer_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_announcer_label.offset_left = 52.0
	_announcer_label.offset_right = -52.0
	_announcer_label.offset_top = 42.0
	_announcer_label.offset_bottom = 63.0
	_announcer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_announcer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ArcadeStyle.style_label(_announcer_label, 19, Color.WHITE, 4)
	_announcer_label.add_theme_constant_override(&"shadow_offset_x", 2)
	_announcer_label.add_theme_constant_override(&"shadow_offset_y", 2)

	_sub_announcer_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_sub_announcer_label.offset_left = 56.0
	_sub_announcer_label.offset_right = -56.0
	_sub_announcer_label.offset_top = 62.0
	_sub_announcer_label.offset_bottom = 76.0
	_sub_announcer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_announcer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sub_announcer_label.clip_text = true
	_sub_announcer_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ArcadeStyle.style_label(_sub_announcer_label, 8, ArcadeStyle.TEXT_MAIN, 2)


func _build_post_match_buttons() -> void:
	_rematch_button.text = Loc.tr_pair("REMATCH", "РЕВАНШ")
	_place_post_match_button(_rematch_button, -188.0)
	_char_select_button = _make_post_match_button(Loc.tr_pair("FIGHTER SELECT", "ВЫБОР БОЙЦА"), -61.0, _on_char_select_pressed)
	_main_menu_button = _make_post_match_button(Loc.tr_pair("MAIN MENU", "ГЛАВНОЕ МЕНЮ"), 66.0, _on_main_menu_pressed)


func _build_hint_and_net_stats() -> void:
	_hint_bar = ArcadeStyle.make_label("", 6, Color(ArcadeStyle.TEXT_MAIN, 0.6), 1)
	_hint_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint_bar.offset_left = 0.0
	_hint_bar.offset_right = 0.0
	_hint_bar.offset_top = -11.0
	_hint_bar.offset_bottom = -1.0
	_hint_bar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_hint_bar)
	_refresh_hint_bar()

	_net_stats_label = ArcadeStyle.make_label("", 6, Color(0.48, 0.94, 0.72, 0.95), 2)
	_net_stats_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_net_stats_label.offset_left = 46.0
	_net_stats_label.offset_right = -46.0
	_net_stats_label.offset_top = 34.0
	_net_stats_label.offset_bottom = 43.0
	_net_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_net_stats_label.clip_text = true
	_net_stats_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_net_stats_label.visible = false
	_root.add_child(_net_stats_label)


func _build_meter_widgets() -> void:
	# OVERDRIVE копится от внешнего края к центру, торец под 45° — снизу длиннее (зеркало HP-шкал).
	_p1_meter = _make_gauge(METER_RECT_P1)
	_p1_meter.configure(false, true, false, 4)
	_p2_meter = _make_gauge(_mirror(METER_RECT_P1))
	_p2_meter.configure(true, false, false, 4)
	for gauge: ArcadeGauge in [_p1_meter, _p2_meter]:
		gauge.frame_thickness = 1.2
		gauge.value = 0.0
		gauge.set_fill_colors(ArcadeStyle.METER_TOP, ArcadeStyle.METER_BOTTOM)
	_make_meter_caption(1)
	_make_meter_caption(2)
	_refresh_meter_visual(1)
	_refresh_meter_visual(2)


func _make_meter_caption(player_id: int) -> void:
	var is_p1: bool = (player_id == 1)
	var rect: Rect2 = METER_RECT_P1 if is_p1 else _mirror(METER_RECT_P1)
	var row: HBoxContainer = HBoxContainer.new()
	row.position = Vector2(rect.position.x + (2.0 if is_p1 else -2.0), rect.position.y - 13.0)
	row.size = Vector2(rect.size.x, 12.0)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN if is_p1 else BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override(&"separation", 3)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(row)

	var title: Label = ArcadeStyle.make_label(Loc.tr_pair("OVERDRIVE", "ОВЕРДРАЙВ"), 7, ArcadeStyle.GOLD, 2)
	var pct: Label = ArcadeStyle.make_label("0%", 7, ArcadeStyle.TEXT_MAIN, 2)
	var keys: HBoxContainer = HBoxContainer.new()
	keys.add_theme_constant_override(&"separation", 1)
	keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keys.visible = false
	# У P2 порядок зеркальный: иконки кнопок ближе к центру экрана, заголовок — у края.
	var ordered: Array[Control] = [title, pct, keys]
	if not is_p1:
		ordered.reverse()
	for c: Control in ordered:
		row.add_child(c)

	if is_p1:
		_p1_meter_title = title
		_p1_meter_pct_label = pct
		_p1_meter_keys = keys
	else:
		_p2_meter_title = title
		_p2_meter_pct_label = pct
		_p2_meter_keys = keys


func _refresh_meter_visual(player_id: int) -> void:
	var is_p1: bool = (player_id == 1)
	var gauge: ArcadeGauge = _p1_meter if is_p1 else _p2_meter
	var title: Label = _p1_meter_title if is_p1 else _p2_meter_title
	var pct_label: Label = _p1_meter_pct_label if is_p1 else _p2_meter_pct_label
	var keys: HBoxContainer = _p1_meter_keys if is_p1 else _p2_meter_keys
	if gauge == null or title == null:
		return

	var pct: int = _p1_meter_pct if is_p1 else _p2_meter_pct
	var is_ready: bool = _p1_meter_ready if is_p1 else _p2_meter_ready
	gauge.value = float(pct)

	if not is_ready:
		gauge.set_fill_colors(ArcadeStyle.METER_TOP, ArcadeStyle.METER_BOTTOM)
		gauge.set_glow(Color(0.0, 0.0, 0.0, 0.0))
		title.text = Loc.tr_pair("OVERDRIVE", "ОВЕРДРАЙВ")
		title.modulate.a = 1.0
		pct_label.text = "%d%%" % pct
		pct_label.visible = true
		keys.visible = false
		return

	gauge.set_fill_colors(ArcadeStyle.METER_MAX_TOP, ArcadeStyle.METER_MAX_BOTTOM)
	pct_label.visible = false
	var key_set: int = _key_set_for(player_id)
	if key_set == NO_KEYS:
		title.text = Loc.tr_pair("CPU MAX!", "ИИ МАКС!") if (not is_p1 and _is_cpu_tag()) else Loc.tr_pair("MAX READY!", "МАКС ГОТОВ!")
		keys.visible = false
		return
	title.text = Loc.tr_pair("MAX!", "МАКС!")
	keys.visible = true
	# Иконки аккорда суперудара (HP + LP) перестраиваем, только если сменилась раскладка клавиш.
	var cached: int = _p1_meter_keys_set if is_p1 else _p2_meter_keys_set
	if cached != key_set:
		_clear_children(keys)
		var chord: Array[MoveData.InputToken] = [MoveData.InputToken.HP, MoveData.InputToken.LP]
		keys.add_child(InputGlyph.build_sequence(chord, key_set as InputGlyph.KeySet, 1, 10.0))
		if is_p1:
			_p1_meter_keys_set = key_set
		else:
			_p2_meter_keys_set = key_set


func _step_meter_pulse(delta: float) -> void:
	if not _p1_meter_ready and not _p2_meter_ready:
		_meter_pulse_time = 0.0
		return
	_meter_pulse_time += delta
	var wave: float = 0.5 + 0.5 * sin(_meter_pulse_time * 9.0)
	var glow: Color = Color(ArcadeStyle.GOLD, 0.25 + 0.4 * wave)
	if _p1_meter_ready:
		_p1_meter.set_glow(glow)
		_p1_meter_title.modulate.a = 0.75 + 0.25 * wave
	if _p2_meter_ready:
		_p2_meter.set_glow(glow)
		_p2_meter_title.modulate.a = 0.75 + 0.25 * wave


func _build_combo_callouts() -> void:
	_root.add_child(_make_combo_column(Vector2(12.0, 48.0), HORIZONTAL_ALIGNMENT_LEFT, true))
	_root.add_child(_make_combo_column(Vector2(330.0, 48.0), HORIZONTAL_ALIGNMENT_RIGHT, false))
	_clear_combo_and_callouts()


func _make_combo_column(pos: Vector2, align: HorizontalAlignment, is_left: bool) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.position = pos
	box.size = Vector2(138.0, 58.0)
	box.add_theme_constant_override(&"separation", 1)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var title_lbl: Label = ArcadeStyle.make_label("", 17, Color.WHITE, 3)
	title_lbl.horizontal_alignment = align
	title_lbl.pivot_offset = Vector2(0.0 if is_left else 138.0, 12.0)
	title_lbl.add_theme_color_override(&"font_shadow_color", Color(0.7, 0.1, 0.08, 1.0))
	title_lbl.add_theme_constant_override(&"shadow_offset_x", 2)
	title_lbl.add_theme_constant_override(&"shadow_offset_y", 2)
	box.add_child(title_lbl)
	ArcadeStyle.apply_text_gradient(title_lbl)

	var sub_lbl: Label = ArcadeStyle.make_label("", 7, ArcadeStyle.TEXT_MAIN, 2)
	sub_lbl.horizontal_alignment = align
	box.add_child(sub_lbl)

	var callout_lbl: Label = ArcadeStyle.make_label("", 8, ArcadeStyle.GOLD, 2)
	callout_lbl.horizontal_alignment = align
	box.add_child(callout_lbl)

	if is_left:
		_p1_combo_title = title_lbl
		_p1_combo_sub = sub_lbl
		_p1_callout = callout_lbl
	else:
		_p2_combo_title = title_lbl
		_p2_combo_sub = sub_lbl
		_p2_callout = callout_lbl

	return box


func _build_finish_box() -> void:
	_finish_box = VBoxContainer.new()
	_finish_box.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_finish_box.offset_left = 0.0
	_finish_box.offset_right = 0.0
	_finish_box.offset_top = 79.0
	_finish_box.offset_bottom = 115.0
	_finish_box.add_theme_constant_override(&"separation", 3)
	_finish_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_finish_box.visible = false
	_root.add_child(_finish_box)

	_finish_gauge = ArcadeGauge.new()
	_finish_gauge.custom_minimum_size = Vector2(172.0, 6.0)
	_finish_gauge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_finish_gauge.frame_thickness = 1.0
	_finish_gauge.configure(false, true, true)
	_finish_gauge.set_fill_colors(Color("#ff9a7a"), Color("#c3101a"))
	_finish_box.add_child(_finish_gauge)

	_finish_range_label = ArcadeStyle.make_label("", 8, ArcadeStyle.GOLD, 2)
	_finish_range_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_finish_box.add_child(_finish_range_label)

	_finish_hint_row = HBoxContainer.new()
	_finish_hint_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_finish_hint_row.add_theme_constant_override(&"separation", 4)
	_finish_hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_finish_box.add_child(_finish_hint_row)


func _step_combo_hud(delta: float) -> void:
	if _p1_combo_timer > 0.0:
		_p1_combo_timer -= delta
		_p1_combo_pop = maxf(_p1_combo_pop - delta * 6.0, 0.0)
		var sc1: float = 1.0 + _p1_combo_pop * 0.25
		_p1_combo_title.scale = Vector2(sc1, sc1)
		if _p1_combo_timer <= 0.0:
			_p1_combo_title.visible = false
			_p1_combo_sub.visible = false

	if _p2_combo_timer > 0.0:
		_p2_combo_timer -= delta
		_p2_combo_pop = maxf(_p2_combo_pop - delta * 6.0, 0.0)
		var sc2: float = 1.0 + _p2_combo_pop * 0.25
		_p2_combo_title.scale = Vector2(sc2, sc2)
		if _p2_combo_timer <= 0.0:
			_p2_combo_title.visible = false
			_p2_combo_sub.visible = false

	if _p1_callout_timer > 0.0:
		_p1_callout_timer -= delta
		if _p1_callout_timer <= 0.0:
			_p1_callout.visible = false

	if _p2_callout_timer > 0.0:
		_p2_callout_timer -= delta
		if _p2_callout_timer <= 0.0:
			_p2_callout.visible = false


func _clear_combo_and_callouts() -> void:
	_p1_combo_timer = 0.0
	_p2_combo_timer = 0.0
	_p1_callout_timer = 0.0
	_p2_callout_timer = 0.0
	if _p1_combo_title != null:
		_p1_combo_title.visible = false
		_p1_combo_sub.visible = false
		_p1_callout.visible = false
	if _p2_combo_title != null:
		_p2_combo_title.visible = false
		_p2_combo_sub.visible = false
		_p2_callout.visible = false


func _hide_finish_box() -> void:
	if _finish_box != null:
		_finish_box.visible = false
	_finish_hint_cache = ""
	if _finish_hint_row != null:
		_clear_children(_finish_hint_row)


# =====================================================================
#  ФАБРИКИ ЭЛЕМЕНТОВ
# =====================================================================

## Зеркальное отражение прямоугольника относительно центра экрана (раскладка P2 = зеркало P1).
func _mirror(rect: Rect2) -> Rect2:
	return Rect2(SCREEN_WIDTH - rect.end.x, rect.position.y, rect.size.x, rect.size.y)


func _make_portrait(rect: Rect2, mirrored: bool, accent: Color) -> ArcadePortrait:
	var portrait: ArcadePortrait = ArcadePortrait.new()
	portrait.mirrored = mirrored
	portrait.accent = accent
	portrait.position = rect.position
	portrait.size = rect.size
	portrait.visible = false
	_root.add_child(portrait)
	return portrait


func _make_gauge(rect: Rect2) -> ArcadeGauge:
	var gauge: ArcadeGauge = ArcadeGauge.new()
	gauge.position = rect.position
	gauge.size = rect.size
	_root.add_child(gauge)
	return gauge


func _make_name_row(rect: Rect2, is_left: bool) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.position = rect.position
	row.size = rect.size
	row.alignment = BoxContainer.ALIGNMENT_BEGIN if is_left else BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override(&"separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(row)
	return row


func _add_player_chip(row: HBoxContainer, text: String, accent: Color) -> Label:
	var chip: PanelContainer = ArcadeStyle.make_chip(text, accent.darkened(0.25), 7)
	row.add_child(chip)
	return chip.get_child(0) as Label


func _add_name_label(row: HBoxContainer) -> Label:
	var lbl: Label = ArcadeStyle.make_label("", 9, ArcadeStyle.GOLD_LIGHT, 2)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)
	return lbl


func _make_round_marks(rect: Rect2, align: BoxContainer.AlignmentMode) -> Array[ArcadePlate]:
	var box: HBoxContainer = HBoxContainer.new()
	box.position = rect.position
	box.size = rect.size
	box.alignment = align
	box.add_theme_constant_override(&"separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(box)

	var marks: Array[ArcadePlate] = []
	for i: int in range(CombatConstants.ROUNDS_TO_WIN):
		var mark: ArcadePlate = ArcadePlate.new()
		mark.shape = ArcadePlate.Shape.DIAMOND
		mark.frame_thickness = 0.9
		mark.custom_minimum_size = Vector2(8.0, 8.0)
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.add_child(mark)
		marks.append(mark)
	return marks


func _make_post_match_button(title: String, left_offset: float, callback: Callable) -> Button:
	var btn: Button = Button.new()
	btn.text = title
	btn.visible = false
	btn.pressed.connect(callback)
	_root.add_child(btn)
	_place_post_match_button(btn, left_offset)
	return btn


func _place_post_match_button(btn: Button, left_offset: float) -> void:
	btn.set_anchors_preset(Control.PRESET_CENTER_TOP)
	btn.offset_left = left_offset
	btn.offset_top = 208.0
	btn.offset_right = left_offset + 122.0
	btn.offset_bottom = 227.0
	ArcadeStyle.style_button(btn, false, 8, 0.28)
	btn.mouse_entered.connect(func() -> void: ArcadeStyle.style_button(btn, true, 8, 0.28))
	btn.mouse_exited.connect(func() -> void: ArcadeStyle.style_button(btn, false, 8, 0.28))


func _clear_children(node: Node) -> void:
	# remove_child + queue_free: старые иконки исчезают сразу, а не в конце кадра (иначе мигнут дубли).
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()
