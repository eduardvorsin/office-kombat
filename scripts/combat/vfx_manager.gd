class_name VfxManager
extends Node2D
## Косметический менеджер пиксельных эффектов (подписан на CombatEvents).
##
## Стиль «Офисный KOF 2002»:
## - Яркие аркадные искры-звезды при ударе.
## - Голубой щит-кольцо и искры при блоке.
## - Порхающие листы A4, разноцветные папки и капли кофе (особенно при апперкоте и фаталити!).
## - Пыль у ног при приземлении.
##
## Работает в _process(delta) через _draw() — не требует лишних .tscn сцен частиц
## и никак не влияет на детерминированную боевую симуляцию.

enum ParticleKind {
	SPARK,
	PAPER,
	FOLDER,
	DROPLET,
	DUST,
	RING,
	STARBURST,
}

class VfxParticle:
	var kind: ParticleKind
	var pos: Vector2
	var vel: Vector2
	var size: Vector2
	var color: Color
	var rot: float = 0.0
	var rot_speed: float = 0.0
	var age: float = 0.0
	var lifetime: float = 0.4
	var gravity: float = 0.0
	var flutter_phase: float = 0.0
	var max_radius: float = 16.0

var _particles: Array[VfxParticle] = []
var _fatality_vfx: FatalityVfxRenderer = FatalityVfxRenderer.new()
var _folder_palette: Array[Color] = [
	Color(0.95, 0.78, 0.22, 1.0),
	Color(0.28, 0.62, 0.92, 1.0),
	Color(0.90, 0.34, 0.32, 1.0),
	Color(0.35, 0.78, 0.48, 1.0),
]


func _ready() -> void:
	CombatEvents.hit_landed.connect(_on_hit_landed)
	CombatEvents.hit_blocked.connect(_on_hit_blocked)
	CombatEvents.projectiles_clashed.connect(_on_projectiles_clashed)
	CombatEvents.fighter_landed.connect(_on_fighter_landed)
	CombatEvents.super_activated.connect(_on_super_activated)
	CombatEvents.fatality_cinematic_started.connect(_on_fatality_cinematic_started)
	CombatEvents.fatality_impacted.connect(_on_fatality_impacted)
	CombatEvents.win_pose_started.connect(_on_win_pose_started)
	CombatEvents.projectile_spawn_requested.connect(_on_projectile_spawned)
	CombatEvents.round_intro_started.connect(_on_round_intro_started)
	CombatEvents.round_fight_started.connect(_on_round_fight_started)
	CombatEvents.match_started.connect(_on_match_started)


func _process(delta: float) -> void:
	var fatality_dirty: bool = _fatality_vfx.process(delta)
	if _particles.is_empty() and not fatality_dirty:
		return

	for i: int in range(_particles.size() - 1, -1, -1):
		var p: VfxParticle = _particles[i]
		p.age += delta
		if p.age >= p.lifetime:
			_particles.remove_at(i)
			continue

		p.vel.y += p.gravity * delta
		if p.kind == ParticleKind.PAPER:
			# Характерное плавное покачивание падающего листа бумаги A4.
			p.vel.x = move_toward(p.vel.x, 0.0, 120.0 * delta)
			p.vel.y = minf(p.vel.y, 48.0)
			p.pos.x += (p.vel.x + sin(p.age * 7.5 + p.flutter_phase) * 34.0) * delta
			p.pos.y += p.vel.y * delta
			p.rot += sin(p.age * 6.0 + p.flutter_phase) * 4.5 * delta
		else:
			p.pos += p.vel * delta
			p.rot += p.rot_speed * delta

	queue_redraw()


func _on_hit_landed(hit_info: HitInfo) -> void:
	if CombatEvents.is_resimulating or hit_info.move == null:
		return
	var pos: Vector2 = hit_info.contact_point
	var dir: float = float(hit_info.attack_dir)
	var is_heavy: bool = hit_info.damage_dealt >= 90 or hit_info.move.knockdown

	_spawn_starburst(pos, Color(1.0, 0.96, 0.65, 1.0), 22.0 if is_heavy else 13.0, 0.16)
	_spawn_ring(pos, Color(1.0, 0.62, 0.2, 0.9), 26.0 if is_heavy else 15.0, 0.18)
	_spawn_sparks(pos, dir, 12 if is_heavy else 7, Color(1.0, 0.88, 0.35, 1.0), Color(1.0, 0.42, 0.15, 1.0))

	# Офисный хаос: листы A4 на каждом ударе, папки и капли кофе — на тяжелых!
	_spawn_papers(pos, dir, 5 if is_heavy else 2)
	if is_heavy:
		_spawn_folders(pos, dir, 2)
		_spawn_droplets(pos, dir, 6, Color(0.36, 0.20, 0.10, 1.0))
	elif hit_info.move.spawns_projectile:
		_spawn_droplets(pos, dir, 8, hit_info.move.projectile_color)


func _on_hit_blocked(hit_info: HitInfo) -> void:
	if CombatEvents.is_resimulating:
		return
	var pos: Vector2 = hit_info.contact_point
	var dir: float = float(hit_info.attack_dir)
	_spawn_ring(pos, Color(0.45, 0.88, 1.0, 0.95), 18.0, 0.15)
	_spawn_sparks(pos, -dir * 0.5, 6, Color(0.75, 0.96, 1.0, 1.0), Color(0.28, 0.68, 1.0, 1.0))


func _on_projectiles_clashed(contact_point: Vector2) -> void:
	if CombatEvents.is_resimulating:
		return
	_spawn_starburst(contact_point, Color(1.0, 1.0, 0.85, 1.0), 28.0, 0.22)
	_spawn_ring(contact_point, Color(0.45, 0.92, 1.0, 0.95), 34.0, 0.24)
	_spawn_sparks(contact_point, 0.0, 14, Color(1.0, 0.82, 0.3, 1.0), Color(0.35, 0.85, 1.0, 1.0))
	_spawn_papers(contact_point, 0.0, 4)


func _on_projectile_spawned(_owner_id: int, move: MoveData, direction: int, spawn_pos: Vector2) -> void:
	if CombatEvents.is_resimulating or move == null:
		return
	_spawn_ring(spawn_pos, move.projectile_color, 14.0, 0.14)
	_spawn_sparks(spawn_pos, float(direction), 5, Color.WHITE, move.projectile_color)


func _on_fighter_landed(_player_id: int, foot_pos: Vector2) -> void:
	if CombatEvents.is_resimulating:
		return
	for i: int in range(6):
		var side: float = -1.0 if (i % 2 == 0) else 1.0
		var p: VfxParticle = VfxParticle.new()
		p.kind = ParticleKind.DUST
		p.pos = foot_pos + Vector2(side * randf_range(2.0, 8.0), -2.0)
		p.vel = Vector2(side * randf_range(24.0, 62.0), randf_range(-24.0, -6.0))
		p.size = Vector2.ONE * randf_range(2.5, 4.5)
		p.color = Color(0.76, 0.72, 0.66, 0.75)
		p.lifetime = randf_range(0.18, 0.30)
		_particles.append(p)


func _on_super_activated(_player_id: int, move: MoveData, origin_pos: Vector2) -> void:
	if CombatEvents.is_resimulating:
		return
	var aura: Color = move.super_aura_color if move != null else Color(1.0, 0.86, 0.24, 1.0)
	_spawn_starburst(origin_pos, Color.WHITE, 46.0, 0.34)
	_spawn_starburst(origin_pos, aura, 34.0, 0.28)
	_spawn_ring(origin_pos, aura, 64.0, 0.36)
	_spawn_ring(origin_pos, Color(1.0, 0.96, 0.7, 0.95), 40.0, 0.26)
	_spawn_sparks(origin_pos, 0.0, 18, Color(1.0, 0.95, 0.6, 1.0), aura)
	_spawn_droplets(origin_pos, 0.0, 8, Color(0.36, 0.20, 0.10, 1.0))


func _on_fatality_cinematic_started(
	_attacker_id: int,
	fatality_data: FatalityData,
	attacker_pos: Vector2,
	victim_pos: Vector2
) -> void:
	if CombatEvents.is_resimulating:
		return
	_fatality_vfx.start_fatality(fatality_data, attacker_pos, victim_pos)
	queue_redraw()


func _on_fatality_impacted(_attacker_id: int, fatality_data: FatalityData, impact_pos: Vector2) -> void:
	if CombatEvents.is_resimulating:
		return
	_fatality_vfx.trigger_impact(fatality_data, impact_pos)
	var accent: Color = fatality_data.theme_color if fatality_data != null else Color(1.0, 0.25, 0.2, 1.0)
	_spawn_starburst(impact_pos, Color(1.0, 0.95, 0.6, 1.0), 54.0, 0.35)
	_spawn_ring(impact_pos, accent, 70.0, 0.4)
	_spawn_ring(impact_pos, Color(1.0, 0.88, 0.3, 0.95), 46.0, 0.3)
	_spawn_sparks(impact_pos, 0.0, 24, Color(1.0, 0.92, 0.4, 1.0), accent)
	# Взрыв офисной бюрократии!
	_spawn_papers(impact_pos, 0.0, 18)
	_spawn_folders(impact_pos, 0.0, 6)
	_spawn_droplets(impact_pos, 0.0, 12, Color(0.36, 0.20, 0.10, 1.0))


func _on_win_pose_started(_winner_id: int, fighter_data: FighterData, winner_pos: Vector2) -> void:
	if CombatEvents.is_resimulating:
		return
	_fatality_vfx.start_win_pose(fighter_data, winner_pos)
	queue_redraw()


func _on_round_intro_started(_round_number: int) -> void:
	if CombatEvents.is_resimulating:
		return
	_particles.clear()
	_fatality_vfx.clear()
	queue_redraw()


func _on_round_fight_started(_round_number: int) -> void:
	if CombatEvents.is_resimulating:
		return
	_fatality_vfx.clear()
	queue_redraw()


func _on_match_started(
	_p1_name: String,
	_p2_name: String,
	_p1_portrait: Texture2D,
	_p2_portrait: Texture2D
) -> void:
	if CombatEvents.is_resimulating:
		return
	_particles.clear()
	_fatality_vfx.clear()
	queue_redraw()


func _spawn_starburst(pos: Vector2, color: Color, radius: float, lifetime: float) -> void:
	var p: VfxParticle = VfxParticle.new()
	p.kind = ParticleKind.STARBURST
	p.pos = pos
	p.color = color
	p.max_radius = radius
	p.lifetime = lifetime
	p.rot = randf_range(0.0, PI * 0.5)
	_particles.append(p)


func _spawn_ring(pos: Vector2, color: Color, radius: float, lifetime: float) -> void:
	var p: VfxParticle = VfxParticle.new()
	p.kind = ParticleKind.RING
	p.pos = pos
	p.color = color
	p.max_radius = radius
	p.lifetime = lifetime
	_particles.append(p)


func _spawn_sparks(pos: Vector2, dir_bias: float, count: int, col_a: Color, col_b: Color) -> void:
	for i: int in range(count):
		var angle: float
		if absf(dir_bias) > 0.1:
			var base: float = 0.0 if dir_bias > 0.0 else PI
			angle = base + randf_range(-1.25, 1.25)
		else:
			angle = randf_range(0.0, TAU)
		var speed: float = randf_range(80.0, 230.0)
		var p: VfxParticle = VfxParticle.new()
		p.kind = ParticleKind.SPARK
		p.pos = pos
		p.vel = Vector2(cos(angle), sin(angle)) * speed
		p.size = Vector2(randf_range(4.0, 9.0), 1.5)
		p.color = col_a if (i % 2 == 0) else col_b
		p.rot = angle
		p.lifetime = randf_range(0.12, 0.24)
		p.gravity = 180.0
		_particles.append(p)


func _spawn_papers(pos: Vector2, dir_bias: float, count: int) -> void:
	for i: int in range(count):
		var p: VfxParticle = VfxParticle.new()
		p.kind = ParticleKind.PAPER
		p.pos = pos + Vector2(randf_range(-6.0, 6.0), randf_range(-10.0, 10.0))
		p.vel = Vector2(dir_bias * randf_range(40.0, 140.0) + randf_range(-90.0, 90.0), randf_range(-170.0, -70.0))
		p.size = Vector2(randf_range(5.0, 7.0), randf_range(7.0, 9.0))
		p.color = Color(0.97, 0.96, 0.92, 1.0)
		p.rot = randf_range(0.0, TAU)
		p.flutter_phase = randf_range(0.0, TAU)
		p.gravity = 260.0
		p.lifetime = randf_range(1.1, 1.9)
		_particles.append(p)


func _spawn_folders(pos: Vector2, dir_bias: float, count: int) -> void:
	for i: int in range(count):
		var p: VfxParticle = VfxParticle.new()
		p.kind = ParticleKind.FOLDER
		p.pos = pos + Vector2(randf_range(-6.0, 6.0), randf_range(-8.0, 8.0))
		p.vel = Vector2(dir_bias * randf_range(50.0, 150.0) + randf_range(-100.0, 100.0), randf_range(-210.0, -110.0))
		p.size = Vector2(9.0, 7.0)
		p.color = _folder_palette[i % _folder_palette.size()]
		p.rot = randf_range(0.0, TAU)
		p.rot_speed = randf_range(-9.0, 9.0)
		p.gravity = 480.0
		p.lifetime = randf_range(0.75, 1.25)
		_particles.append(p)


func _spawn_droplets(pos: Vector2, dir_bias: float, count: int, color: Color) -> void:
	for i: int in range(count):
		var p: VfxParticle = VfxParticle.new()
		p.kind = ParticleKind.DROPLET
		p.pos = pos
		p.vel = Vector2(dir_bias * randf_range(40.0, 130.0) + randf_range(-80.0, 80.0), randf_range(-160.0, -50.0))
		p.size = Vector2.ONE * randf_range(2.0, 3.5)
		p.color = color
		p.gravity = 520.0
		p.lifetime = randf_range(0.3, 0.55)
		_particles.append(p)


func _draw() -> void:
	for p: VfxParticle in _particles:
		var t: float = clampf(p.age / p.lifetime, 0.0, 1.0)
		var alpha: float = 1.0 - t
		var col: Color = Color(p.color.r, p.color.g, p.color.b, p.color.a * alpha)

		match p.kind:
			ParticleKind.SPARK:
				draw_set_transform(p.pos, p.rot, Vector2.ONE)
				draw_rect(Rect2(-p.size.x * 0.5, -p.size.y * 0.5, p.size.x * (1.0 - t * 0.4), p.size.y), col)
			ParticleKind.PAPER:
				draw_set_transform(p.pos, p.rot, Vector2.ONE)
				var half: Vector2 = p.size * 0.5
				draw_rect(Rect2(-half - Vector2.ONE * 0.5, p.size + Vector2.ONE), Color(0.25, 0.25, 0.3, alpha * 0.6))
				draw_rect(Rect2(-half, p.size), col)
				# Имитация строчек текста на листе A4.
				draw_line(Vector2(-half.x + 1.0, -1.0), Vector2(half.x - 1.0, -1.0), Color(0.55, 0.6, 0.7, alpha * 0.7), 1.0)
				draw_line(Vector2(-half.x + 1.0, 1.0), Vector2(half.x - 2.0, 1.0), Color(0.55, 0.6, 0.7, alpha * 0.7), 1.0)
			ParticleKind.FOLDER:
				draw_set_transform(p.pos, p.rot, Vector2.ONE)
				var half_f: Vector2 = p.size * 0.5
				draw_rect(Rect2(-half_f, p.size), col)
				draw_rect(Rect2(-half_f.x, -half_f.y - 1.5, 4.0, 1.5), col)
			ParticleKind.DROPLET, ParticleKind.DUST:
				draw_set_transform(p.pos, 0.0, Vector2.ONE)
				var s: Vector2 = p.size * (1.0 - t * 0.35)
				draw_rect(Rect2(-s * 0.5, s), col)
			ParticleKind.RING:
				draw_set_transform(p.pos, 0.0, Vector2.ONE)
				var r: float = lerpf(3.0, p.max_radius, t)
				draw_arc(Vector2.ZERO, r, 0.0, TAU, 16, col, maxf(1.0, (1.0 - t) * 2.5))
			ParticleKind.STARBURST:
				draw_set_transform(p.pos, p.rot, Vector2.ONE)
				var r_star: float = lerpf(p.max_radius * 0.35, p.max_radius, t)
				var w: float = maxf(1.0, (1.0 - t) * 3.0)
				draw_line(Vector2(-r_star, 0.0), Vector2(r_star, 0.0), col, w)
				draw_line(Vector2(0.0, -r_star), Vector2(0.0, r_star), col, w)
				var diag: float = r_star * 0.65
				draw_line(Vector2(-diag, -diag), Vector2(diag, diag), col, maxf(1.0, w * 0.7))
				draw_line(Vector2(-diag, diag), Vector2(diag, -diag), col, maxf(1.0, w * 0.7))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_fatality_vfx.draw(self)
