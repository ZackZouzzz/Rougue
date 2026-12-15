extends RefCounted

const Lang = preload("res://game/ui/language.gd")
## One authoritative trail per run, shared by all casters. Resolve deaths after combat
## so every candidate has already taken this tick's direct and splash damage.
const Config = preload("res://game/content/combat_config.gd")
const Chaser = preload("res://game/world/chaser.gd")
const Combat = preload("res://game/combat/spell_combat.gd")

const FireTree = Config.FireTree
const Progress = preload("res://game/progression/run_progression.gd")
var _skills: Dictionary = {}
var _growth := false
var _secondary := false
var _nova_due := -1
var novas := 0
var fields: Array[Dictionary] = []
var transfers := 0
var ember_kills := 0
var field_scale := 1.0
var created := 0
var first_field_tick := -1
var _pending: Array[Chaser] = []
var _rng := RandomNumberGenerator.new()
var _spread: Dictionary
var _embers: Dictionary
var _duration: int
var _interval: int
var _burn_duration: int
var _burn_interval: int
var _feedback_ready := 0


func _init(seed_value: int, progress: Progress = null) -> void:
	if progress != null and progress.fire_growth:
		_growth = true
		_skills = progress.upgrade_stacks
	var rule := Config.spell(Config.FIRE)
	_rng.seed = hash([seed_value, &"fire_spread"])
	_spread = rule.spread
	_embers = rule.embers
	var hz := Engine.physics_ticks_per_second
	_duration = roundi(float(_embers.duration) * hz)
	_interval = roundi(float(_embers.tickInterval) * hz)
	_burn_duration = roundi(float(rule.burnDuration) * hz)
	_burn_interval = roundi(float(rule.burnInterval) * hz)


func on_death(enemy: Chaser) -> void:
	if _secondary or (_growth and not _skills.has(FireTree.EMBERS) and not _skills.has(FireTree.SPREAD)):
		return
	if enemy.status.burn_ticks > 0 or enemy.status.burn_last_tick:
		_pending.append(enemy)


func advance(tick: int, enemies: Array[Node], combat: Combat) -> void:
	for index in range(fields.size() - 1, -1, -1):
		var field := fields[index]
		var age := tick - int(field.start)
		if age > 0 and age % _interval == 0:
			_scorch(field.point, field.radius, tick, enemies, combat)
		if tick >= field.end:
			if is_instance_valid(field.mesh):
				field.mesh.queue_free()
			fields.remove_at(index)
		elif is_instance_valid(field.mesh):
			field.mesh.mesh.material.set_shader_parameter("age", 2.0 - visual_time(field, tick))

	if _skills.has(FireTree.ULT):
		if _nova_due < 0:
			_nova_due = tick + 5 * Engine.physics_ticks_per_second
		if tick >= _nova_due and not fields.is_empty():
			_nova_due = tick + 5 * Engine.physics_ticks_per_second
			novas += 1
			var hit := {}
			for field in fields:
				_blast(field.point, field.radius * 1.5, 36, enemies, combat, hit, true)
	if _pending.is_empty():
		return
	var eligible: Array[Chaser] = []
	var points := PackedVector3Array()
	var scanned := false
	var flashes := {}
	var limit := 1 if _growth and not _skills.has(FireTree.CHAIN) else int(_spread.generations)
	for source in _pending:
		if not is_instance_valid(source):
			continue
		var status := source.status
		if status.burn_generation == 0 and (not _growth or _skills.has(FireTree.EMBERS)):
			_leave_field(source.position, tick, combat)
		if status.burn_generation >= limit or (_growth and not _skills.has(FireTree.SPREAD)):
			continue
		if not _growth and _rng.randf() >= float(_spread.chance):
			continue
		if not scanned:
			for enemy: Chaser in enemies:
				if enemy.health > 0 and enemy.status.burn_ticks == 0 and not enemy.is_queued_for_deletion():
					eligible.append(enemy)
					points.append(enemy.position)
			scanned = true
		var before := transfers
		_pass_fire(source, eligible, points, tick, combat)
		if transfers > before and _skills.has(FireTree.FLASH):
			_blast(source.position, 3.25, 18, enemies, combat, flashes, false)
	_pending.clear()


func _pass_fire(source: Chaser, eligible: Array[Chaser], points: PackedVector3Array,
		tick: int, combat: Combat) -> void:
	var radius := float(_spread.radius) if not _growth else (4.0 if _skills.has(FireTree.CHAIN) else 3.25)
	var radius_sq := radius * radius
	var center := source.position
	for i in range(int(_spread.targets) + int(_skills.has(&"book_spread"))):
		var best: Chaser
		var nearest := radius_sq
		for index in points.size():
			var distance := center.distance_squared_to(points[index])
			if distance > nearest:
				continue
			var target := eligible[index]
			if target.health <= 0 or target.status.burn_ticks > 0 or (distance == nearest and best != null and target.entity_id > best.entity_id):
				continue
			if target.blocks_spell_from(source.position):
				continue
			best = target
			nearest = distance
		if best == null:
			break
		best.status.ignite(_burn_duration + (Engine.physics_ticks_per_second if _skills.has(FireTree.DEEP) else 0), _burn_interval, source.status.burn_damage * float(_spread.damageRatio),
			source.status.burn_generation + 1)
		combat.elemental.skills.count_ignite(best)
		best.update_status_marks()
		transfers += 1
		if tick >= _feedback_ready:
			combat.show_combat_ring(best.position, 0.48, Color("#ff8335"), 0.32, Lang.t("传火"))
			_feedback_ready = tick + _interval


func _leave_field(point: Vector3, tick: int, combat: Combat) -> void:
	var radius := float(_embers.radius) * field_scale * (1.5 if _skills.has(FireTree.EXPAND) else 1.0)
	var lifetime := _duration + (2 * Engine.physics_ticks_per_second if _skills.has(FireTree.EXPAND) else 0)
	if _skills.has(&"chapter_coals"):
		lifetime += Engine.physics_ticks_per_second
	for field in fields:
		if point.distance_squared_to(field.point) <= radius * radius * 0.25:
			if field_scale != 1.0 and field.radius != radius:
				if is_instance_valid(field.mesh):
					field.mesh.queue_free()
				field.radius = radius
				field.mesh = combat.elemental._ember_field(field.point, radius)
			field.end = tick + lifetime
			field.lifetime = lifetime
			return
	if fields.size() >= int(_embers.maxFields):
		return
	if created == 0:
		first_field_tick = tick
	created += 1
	fields.append({"uid": created, "point": point, "radius": radius, "start": tick,
		"end": tick + lifetime, "lifetime": lifetime, "mesh": combat.elemental._ember_field(point, radius)})


# The existing expedition field shader uses a two-second animation timeline.
func visual_time(field: Dictionary, tick: int) -> float:
	return 2.0 * float(field.end - tick) / int(field.get("lifetime", _duration))


func _scorch(point: Vector3, radius: float, tick: int, enemies: Array[Node], combat: Combat) -> void:
	var radius_sq := radius * radius
	for target: Chaser in enemies:
		if target.health <= 0 or target.status.ember_ready > tick or target.is_queued_for_deletion():
			continue
		if target.position.distance_squared_to(point) > radius_sq or target.blocks_spell_from(point):
			continue
		target.status.ember_ready = tick + _interval
		if _skills.has(FireTree.LAVA):
			target.status.lava_ticks = _interval + 1 + (2 * Engine.physics_ticks_per_second if _skills.has(&"book_lava") else 0)
		combat._resolve_hit(target, int(_embers.damage) + (3 if _skills.has(&"chapter_coals") else 0))
		if target.health == 0:
			ember_kills += 1


func _blast(point: Vector3, radius: float, damage: int, enemies: Array[Node], combat: Combat,
		hit: Dictionary, ultimate: bool) -> void:
	# Resolve overlapping circles once per wave. Blast kills never enqueue another spread.
	_secondary = true
	for target: Chaser in enemies:
		if target.health <= 0 or hit.has(target) or target.is_queued_for_deletion():
			continue
		if target.position.distance_squared_to(point) > radius * radius or target.blocks_spell_from(point):
			continue
		hit[target] = true
		combat._resolve_hit(target, damage)
	_secondary = false
	combat.show_combat_ring(point, radius, Color("#ffd778"), 0.4, "", &"solar_gold" if ultimate else &"solar")
