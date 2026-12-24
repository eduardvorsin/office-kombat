# 02. Event Bus & Signals — Связь Боя, Камеры, UI и Аудио

В Godot паттерн **Observer** встроен на уровне движка через `signal`. Чтобы UI, камера и звук не создавали жестких ссылок на бойцов (и наоборот), мы используем двухуровневую систему сигналов.

> *Аналогия с фронтендом:* локальные сигналы нод — это `props.onChange` / Vue `$emit` для прямого родителя, а глобальный Autoload `CombatEvents` — это типизированный Event Bus (как `mitt` или RxJS `Subject`), на который подписываются независимые виджеты (`HUD`, `Camera`, `AudioManager`).

---

## 1. Золотое правило сигналов в Godot

> **«Call Down, Signal Up»** (Вызывай вниз по дереву, сигнализируй вверх).
> - Родитель (`MatchController`) вызывает методы дочерних объектов (`fighter.step(input)`).
> - Ребенок (`Fighter` или `Hitbox`) **никогда** не вызывает методы родителя или соседних веток (например, `HUD.update_hp()`). Вместо этого он излучает сигнал.

---

## 2. Глобальная шина `CombatEvents` (Autoload)

Файл: `res://scripts/autoload/combat_events.gd` (зарегистрирован в Project Settings → Autoload как `CombatEvents`).

### Карта сигналов `CombatEvents`

#### А. Жизненный цикл матча и раундов (излучает `MatchController`)
| Сигнал | Аргументы | Подписчики |
|---|---|---|
| `match_started` | `p1_name: String, p2_name: String, p1_portrait: Texture2D, p2_portrait: Texture2D` | `BattleHUD` (имена, портреты), `GameFlowOverlay` (реванш начался — спрятать экран победителя), `MusicManager` (боевая тема) |
| `round_intro_started` | `round_number: int` | `BattleHUD` (баннер `"ROUND X"`), `AnnouncerAudio` |
| `round_fight_started` | `round_number: int` | `BattleHUD` (`"FIGHT!"`), `AnnouncerAudio` |
| `round_timer_updated` | `seconds_left: int` | `BattleHUD` (обновляется только при смене целой секунды!) |
| `finish_him_triggered` | `winner_id: int, loser_id: int, input_hint: String` | `BattleHUD` (`"FINISH HIM!"`), `AudioManager`, `MusicManager` (гул `finish_him_drone`) |
| `finish_him_status_updated` | `winner_id: int, ticks_left: int, total_ticks: int, in_range: bool, range_text: String, fatality_data: FatalityData, winner_facing_dir: int` | `BattleHUD` (полоска таймера добивания, `STEP CLOSER` / `IN RANGE ✓` и подсказка фаталити **иконками стрелок** в реальную сторону победителя). Излучается каждый тик фазы `FINISH_HIM` |
| `fatality_triggered` | `attacker_id: int, fatality_data: FatalityData` | `BattleHUD` (`"FATALITY!"`), `ArenaCamera` (зум), `ArenaVisuals` (темный фон) |
| `round_ended` | `winner_id: int, p1_wins: int, p2_wins: int, is_flawless: bool` | `BattleHUD` (индикаторы побед, `"FLAWLESS VICTORY"`), `AnnouncerAudio` |
| `match_ended` | `winner_id: int, is_fatality: bool, is_flawless: bool` | `BattleHUD` (баннер `"PLAYER X WINS MATCH!"`), `GameFlowOverlay` (через 2.4 сек — экран победителя `WinnerScreenPanel`), `MusicManager` (фанфара → тема меню) |

#### Б. Боевые события (излучает `Fighter` / `MatchController`)
| Сигнал | Аргументы | Подписчики |
|---|---|---|
| `fighter_health_changed` | `player_id: int, current_hp: int, max_hp: int` | `BattleHUD` (полоска HP + «догоняющий» красный бар) |
| `fighter_state_changed` | `player_id: int, prev_state: StringName, new_state: StringName` | `DebugOverlay` (отображение FSM в реальном времени) |
| `hit_landed` | `hit_info: HitInfo` | `ArenaCamera` (Screen Shake), `VfxManager` (искры удара в `hit_info.contact_point`), `SfxManager` (звук удара) |
| `hit_blocked` | `hit_info: HitInfo` | `ArenaCamera` (легкая тряска), `VfxManager` (синяя искра блока), `SfxManager` (глухой звук блока) |
| `hitstop_requested` | `frames: int` | `MatchController` (замораживает боевые тики на `frames` кадров) |

---

## 3. Архитектурная схема потоков

```mermaid
flowchart LR
    MC[MatchController] -->|round_*, finish_him| BUS((CombatEvents))
    F1[Fighter P1] -->|health_changed, hit_landed| BUS
    F2[Fighter P2] -->|health_changed, hit_landed| BUS

    BUS --> HUD[BattleHUD]
    BUS --> CAM[ArenaCamera]
    BUS --> VFX[VFX / Particles]
    BUS --> SFX[Audio / Announcer]
    BUS --> DBG[DebugOverlay]
```

### Преимущества такого подхода
1. **Тестируемость:** можно запустить сцену арены вообще без `BattleHUD` и без `AudioManager` — ни один скрипт боя не упадет с `NullReference`.
2. **Готовность к Rollback-сети:** если при сетевом откате (Rollback) мы пересчитываем прошлые тики (`resimulation`), мы просто ставим флаг `CombatEvents.is_resimulating = true`, и косметические эффекты (звуки, частицы, тряска камеры) не дублируются во время пересчета!
3. **Чистота кода:** добавление нового эффекта (например, вспышка экрана при апперкоте) — это просто новая подписка на `CombatEvents.hit_landed`, без единой строчки в `AttackState` или `Fighter`.

---

## 4. Пример подписки в UI (GDScript 4)

```gdscript
class_name BattleHUD
extends CanvasLayer

func _ready() -> void:
	CombatEvents.fighter_health_changed.connect(_on_fighter_health_changed)
	CombatEvents.round_timer_updated.connect(_on_round_timer_updated)
	CombatEvents.finish_him_triggered.connect(_on_finish_him_triggered)

func _on_fighter_health_changed(player_id: int, current_hp: int, max_hp: int) -> void:
	if CombatEvents.is_resimulating:
		return  # во время Rollback-пересчета HUD не трогаем
	var percent: float = clampf(float(current_hp) / float(max_hp) * 100.0, 0.0, 100.0)
	var gauge: ArcadeGauge = _p1_hp if player_id == 1 else _p2_hp  # скошенные шкалы Шага 9.1
	gauge.value = percent
```
