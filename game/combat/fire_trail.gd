extends RefCounted
## One authoritative trail per run, shared by all casters. Resolve deaths after combat
## so every candidate has already taken this tick's direct and splash damage.
const Config = preload("res://game/content/combat_config.gd")
const Chaser = preload("res://game/world/chaser.gd")
const Combat = preload("res://game/combat/spell_combat.gd")

var fields: Array[Dictionary] = []
var transfers := 0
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


func _init(seed_value: int) -> void:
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
	if enemy.status.burn_ticks > 0 or enemy.status.burn_last_tick:
		_pending.append(enemy)


func advance(tick: int, enemies: Array[Node], combat: Combat) -> void:
	for index in range(fields.size() - 1, -1, -1):
		var field := fields[index]
		var age := tick - int(field.start)
		if age > 0 and age % _interval == 0:
			_scorch(field.point, tick, enemies, combat)
		if tick >= field.end:
			if is_instance_valid(field.mesh):
				field.mesh.queue_free()
			fields.remove_at(index)
		elif is_instance_valid(field.mesh):
			field.mesh.mesh.material.set_shader_parameter("age", 2.0 - visual_time(field, tick))

	if _pending.is_empty():
		return
	var eligible: Array[Chaser] = []
	var points := PackedVector3Array()
	var scanned := false
	for source in _pending:
		if not is_instance_valid(source):
			continue
		var status := source.status
		if status.burn_generation == 0:
			_leave_field(source.position, tick, combat)
		if status.burn_generation >= int(_spread.generations) or _rng.randf() >= float(_spread.chance):
			continue
		if not scanned:
			for enemy: Chaser in enemies:
				if enemy.health > 0 and enemy.status.burn_ticks == 0 and not enemy.is_queued_for_deletion():
					eligible.append(enemy)
					points.append(enemy.position)
			scanned = true
		_pass_fire(source, eligible, points, tick, combat)
	_pending.clear()


func _pass_fire(source: Chaser, eligible: Array[Chaser], points: PackedVector3Array,
		tick: int, combat: Combat) -> void:
	var radius_sq := float(_spread.radius) * float(_spread.radius)
	var center := source.position
	for i in int(_spread.targets):
		var best: Chaser
		var nearest := radius_sq
		for index in points.size():
			var distance := center.distance_squared_to(points[index])
			if distance > nearest:
				continue
			var target := eligible[index]
			if target.status.burn_ticks > 0 or (distance == nearest and best != null and target.entity_id > best.entity_id):
				continue
			if target.blocks_spell_from(source.position):
				continue
			best = target
			nearest = distance
		if best == null:
			break
		best.status.ignite(_burn_duration, _burn_interval, source.status.burn_damage * float(_spread.damageRatio),
			source.status.burn_generation + 1)
		best.update_status_marks()
		transfers += 1
		if tick >= _feedback_ready:
			combat.show_combat_ring(best.position, 0.48, Color("#ff8335"), 0.32, "传火")
			_feedback_ready = tick + _interval


func _leave_field(point: Vector3, tick: int, combat: Combat) -> void:
	var radius := float(_embers.radius)
	for field in fields:
		if point.distance_squared_to(field.point) <= radius * radius * 0.25:
			field.end = tick + _duration
			return
	if fields.size() >= int(_embers.maxFields):
		return
	if created == 0:
		first_field_tick = tick
	created += 1
	fields.append({"uid": created, "point": point, "radius": radius, "start": tick,
		"end": tick + _duration, "mesh": combat.elemental._ember_field(point, radius)})


# The existing expedition field shader uses a two-second animation timeline.
func visual_time(field: Dictionary, tick: int) -> float:
	return 2.0 * float(field.end - tick) / _duration


func _scorch(point: Vector3, tick: int, enemies: Array[Node], combat: Combat) -> void:
	var radius_sq := float(_embers.radius) * float(_embers.radius)
	for target: Chaser in enemies:
		if target.health <= 0 or target.status.ember_ready > tick or target.is_queued_for_deletion():
			continue
		if target.position.distance_squared_to(point) > radius_sq or target.blocks_spell_from(point):
			continue
		target.status.ember_ready = tick + _interval
		combat._resolve_hit(target, int(_embers.damage))
