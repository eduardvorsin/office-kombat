class_name StageData
extends Resource
## Data-Driven описание арены (Шаг 10.2): фон, подпись места, освещение и музыка.
##
## Арена — чистая косметика: границы боя (ARENA_LEFT..ARENA_RIGHT, FLOOR_Y) одинаковы для всех карт,
## поэтому выбор арены не влияет на детерминизм и Rollback. В онлайне хост лишь сообщает клиенту
## индекс арены, чтобы оба видели одну и ту же картинку.

@export var stage_id: StringName = &"office"
@export var display_name: String = "IT OFFICE"
## Короткая подпись «где это» для экрана выбора арены и VS-заставки.
@export var location: String = ""

@export_group("Visuals")
## Фон 960×540 (ровно 2× от логических 480×270). Ступни бойцов стоят на высоте 460 px (85 % кадра).
## Картинка другого размера растянется с сохранением пропорций, чтобы закрыть весь экран.
@export var background: Texture2D
## Отдельная картинка для карточки STAGE SELECT (если пусто — показывается сам фон).
@export var preview: Texture2D
## Общий оттенок «освещения» сцены (CanvasModulate): белый — без изменений.
## Слегка подкрашивает и бойцов, чтобы они «сидели» в свете арены, а не выглядели вклеенными.
@export var light_tint: Color = Color.WHITE

@export_group("Audio")
## ID трека в assets/audio/music/ (например, &"stage_supermarket"). Если такого файла нет —
## тихо играет общая battle_theme. Достаточно положить stage_supermarket.ogg — и у арены своя музыка.
@export var music_track: StringName = &""


## Картинка для карточки выбора арены.
func get_preview() -> Texture2D:
	return preview if preview != null else background
