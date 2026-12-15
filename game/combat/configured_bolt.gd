extends "res://game/combat/straight_projectile.gd"

const Lamp = preload("res://game/world/lamp_objective.gd")
const BridgeShield = preload("res://game/world/bridge_shield.gd")
const DEFAULT_REACH := 4.8
const WIND_HIT_RADIUS := 0.27
const WIND_TURN_SPEED := 1.9
const LINGER_INTERVAL := 0.25
const LAMP_GOLD := preload("res://game/combat/lantern_shot_material.tres")

var rule: Dictionary
var modifiers: Dictionary
var hit_damage: float
var empowered := false
var batched_fire := false
var may_refract := false
var may_split := true
var returning := false
var _wind := false
var _outward_time := 0.0
var _linger_left := 0.0
var _until_linger_hit := 0.0
var _lingered := false
var _wind_hits: Dictionary[int, bool] = {}


func configure(spell: Dictionary, build: Dictionary, amount: float, point: Vector3,
		heading: Vector3, can_refract: bool, can_split: bool = true) -> void:
	rule = spell
	modifiers = build
	hit_damage = amount
	_speed = float(rule.speed)
	_wind = rule.attackType == "SPIRAL_PROJECTILE"
	_outward_time = float(rule.get("duration", 0.0))
	_distance_left = _speed * _outward_time if _wind else float(rule.get("range", DEFAULT_REACH))
	_pierce_left = int(rule.get("pierce", 0))
	may_refract = can_refract
	may_split = can_split
	element = SpellDef.Element.FROST if rule.element == "ICE" else SpellDef.Element.FIRE
	position = point
	_direction = heading
	rotation.y = atan2(heading.x, heading.z)


func empower() -> void:
	if empowered:
		return
	empowered = true
	var bonus: Dictionary = rule.lanternBuff
	_pierce_left += int(bonus.get("bonusPierce", 0))
	for part: MeshInstance3D in get_children():
		part.material_override = LAMP_GOLD
		part.scale *= float(bonus.get("sizeMultiplier", 1.0))


func exclude_enemy(enemy: Chaser) -> void:
	_struck.append(enemy.get_rid())
	_wind_hits[enemy.entity_id] = true


func step(delta: float, origin: Vector3, lamp: Lamp, enemies: Array[Node],
		query: PhysicsRayQueryParameters3D, hit: Callable, refract: Callable, allow_empowerment: bool = true) -> void:
	if _linger_left > 0.0:
		_linger_left = maxf(0.0, _linger_left - delta)
		_until_linger_hit -= delta
		if _until_linger_hit <= 0.0:
			_until_linger_hit += LINGER_INTERVAL
			_wind_hits.clear()
			_sweep_wind(global_position, global_position, enemies, hit)
		if _linger_left == 0.0:
			_finish_outbound()
		return

	var start := global_position
	var travel := _speed * delta
	var reached_caster := false
	if returning:
		var difference := origin - start
		difference.y = 0.0
		var remaining := difference.length()
		if remaining <= 0.000001:
			queue_free()
			return
		reached_caster = remaining <= travel
		travel = minf(travel, remaining)
		_direction = difference.normalized()
	else:
		travel = minf(_distance_left, travel)
		_distance_left -= travel
		if _wind:
			_direction = _direction.rotated(Vector3.UP, WIND_TURN_SPEED * delta)
	var end := start + _direction * travel
	if returning or _wind:
		rotation.y = atan2(_direction.x, _direction.z)

	var space := get_world_3d().direct_space_state
	query.from = start
	query.to = end
	while true:
		query.collision_mask = (1 if _wind or _pierce_left < 0 else 5) | BridgeShield.COLLISION_LAYER
		query.exclude = _struck
		var collision := space.intersect_ray(query)
		var segment_end: Vector3 = end if collision.is_empty() else collision.position
		if allow_empowerment and not empowered and lamp.intersects(start, segment_end, lamp.field_radius):
			empower()
		if may_refract and lamp.intersects(start, segment_end, Lamp.FLAME_HIT_RADIUS) and lamp.try_refract():
			refract.call(self)
			queue_free()
			return
		if _wind:
			_sweep_wind(start, segment_end, enemies, hit)
		if collision.is_empty():
			global_position = end
			break
		var enemy := collision.collider as Chaser
		if enemy == null:
			global_position = segment_end - _direction * 0.012
			_finish_outbound()
			break
		if enemy.health > 0:
			hit.call(self, enemy, segment_end)
			_pierce_left -= 1
		_struck.append(collision.rid)
		if _pierce_left < 0 and not bool(modifiers.get("enableBoomerang", false)):
			queue_free()
			return
		query.from = segment_end
	if reached_caster:
		queue_free()
	elif not returning and not is_queued_for_deletion() and _linger_left == 0.0 and _distance_left <= 0.000001:
		_finish_outbound()


func _finish_outbound() -> void:
	if not returning and not _lingered and _wind and empowered:
		_linger_left = float(rule.lanternBuff.lingerDuration)
		if _linger_left > 0.0:
			_lingered = true
			return
	if not returning and bool(modifiers.get("enableBoomerang", false)):
		returning = true
		may_refract = false
		hit_damage *= float(modifiers.returnDamageRatio)
		_pierce_left = int(rule.get("pierce", 0)) + (int(rule.lanternBuff.get("bonusPierce", 0)) if empowered else 0)
		_struck.clear()
		_wind_hits.clear()
	else:
		queue_free()


func _sweep_wind(from: Vector3, to: Vector3, enemies: Array[Node], hit: Callable) -> void:
	var size_bonus := float(rule.lanternBuff.sizeMultiplier) if empowered else 1.0
	var radius := WIND_HIT_RADIUS * size_bonus * float(rule.get("windScale", 1.0))
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	for enemy: Chaser in enemies:
		if enemy.health <= 0 or _wind_hits.has(enemy.entity_id) or enemy.blocks_spell_from(from):
			continue
		var point := Vector2(enemy.position.x, enemy.position.z)
		var nearest := a if a.is_equal_approx(b) else Geometry2D.get_closest_point_to_segment(point, a, b)
		if point.distance_squared_to(nearest) <= radius * radius:
			_wind_hits[enemy.entity_id] = true
			hit.call(self, enemy, enemy.position)
