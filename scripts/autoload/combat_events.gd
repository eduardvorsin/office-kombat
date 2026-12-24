extends Node
## Глобальная шина сигналов боя и навигации экранов (паттерн Observer / Event Bus).
##
## ВАЖНО: У скрипта Autoload НЕ пишем `class_name CombatEvents` — иначе Godot выдаст
## ошибку конфликта имен, так как Autoload сам регистрирует глобальную переменную CombatEvents.

## --- Жизненный цикл матча и раундов (излучает MatchController) ---
signal fighters_assigned(p1_data: FighterData, p2_data: FighterData)
signal match_started(p1_name: String, p2_name: String, p1_portrait: Texture2D, p2_portrait: Texture2D)
signal round_intro_started(round_number: int)
signal round_fight_started(round_number: int)
signal round_timer_updated(seconds_left: int)
signal finish_him_triggered(winner_id: int, loser_id: int, input_hint: String)
## fatality_data + winner_facing_dir нужны HUD, чтобы нарисовать подсказку фаталити иконками стрелок
## в реальную сторону (FORWARD у бойца, смотрящего влево, — это ←).
signal finish_him_status_updated(winner_id: int, ticks_left: int, total_ticks: int, in_range: bool, range_text: String, fatality_data: FatalityData, winner_facing_dir: int)
signal fatality_triggered(attacker_id: int, fatality_data: FatalityData)
signal fatality_cinematic_started(attacker_id: int, fatality_data: FatalityData, attacker_pos: Vector2, victim_pos: Vector2)
signal fatality_impacted(attacker_id: int, fatality_data: FatalityData, impact_pos: Vector2)
signal round_ended(winner_id: int, p1_wins: int, p2_wins: int, is_flawless: bool, reason: String)
signal win_pose_started(winner_id: int, fighter_data: FighterData, winner_pos: Vector2)
signal match_ended(winner_id: int, is_fatality: bool, is_flawless: bool)
signal rematch_requested()

## --- Навигация меню и звук интерфейса ---
signal character_select_requested()
signal main_menu_requested()
signal language_changed(lang: StringName)
signal ui_sfx_requested(sfx_id: StringName)
signal session_configured(p2_role_tag: String, is_training: bool)
signal status_toast_requested(message: String, p2_role_tag: String)
signal round_pips_synced(p1_wins: int, p2_wins: int, is_match_over: bool)
signal net_stats_updated(status_line: String, is_desynced: bool)

## --- Боевые события ---
signal fighter_health_changed(player_id: int, current_hp: int, max_hp: int)
signal fighter_meter_changed(player_id: int, current_meter: int, max_meter: int)
signal fighter_state_changed(player_id: int, prev_state: StringName, new_state: StringName)
signal fighter_jumped(player_id: int)
signal fighter_landed(player_id: int, foot_pos: Vector2)
signal attack_started(player_id: int, move: MoveData)
signal super_activated(player_id: int, move: MoveData, origin_pos: Vector2)
signal hit_landed(hit_info: HitInfo)
signal hit_blocked(hit_info: HitInfo)
signal hitstop_requested(frames: int)
signal projectile_spawn_requested(owner_id: int, move: MoveData, direction: int, spawn_pos: Vector2)
signal projectiles_clashed(contact_point: Vector2)

## --- UI / Отладка ---
signal debug_toggled(enabled: bool)

## Задел под Этап 7 (Rollback-сеть): во время пересчета прошлых тиков выставляется в true,
## чтобы косметические подписчики (тряска камеры, звуки, частицы) не срабатывали повторно.
var is_resimulating: bool = false
