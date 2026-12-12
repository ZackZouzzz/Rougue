extends Node3D

const SpellDef = preload("res://game/content/straight_spell_def.gd")
const Chaser = preload("res://game/world/chaser.gd")
const HOSTILE_TRAVEL_SECONDS := 1.6

var damage: int
var element: SpellDef.Element
var damage_source: StringName = &"ranged_projectile"
var _speed: float
var _pierce_left: int
var _struck: Array[RID] = []
var _direction: Vector3
var _distance_left: float


func launch(origin: Vector3, direction: Vector3, definition: SpellDef, level: int) -> void:
	damage = definition.damage_by_level[level - 1]
	element = definition.element
	_pierce_left = definition.pierce_by_level[level - 1]
	_speed = definition.speed_units_s
	position = origin
	_direction = direction
	_distance_left = definition.range_units
	rotation.y = atan2(direction.x, direction.z)


func set_hostile_stats(speed: float, amount: int, source: StringName) -> void:
	_speed = speed
	_distance_left = speed * HOSTILE_TRAVEL_SECONDS
	damage = amount
	damage_source = source


func advance(delta: float, query: PhysicsRayQueryParameters3D) -> Array[Node3D]:
	var hits: Array[Node3D] = []
	var distance := minf(_distance_left, _speed * delta)
	query.from = global_position
	query.to = query.from + _direction * distance
	var space := get_world_3d().direct_space_state
	while true:
		query.exclude = _struck
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		var body := hit["collider"] as Node3D
		hits.append(body)
		if not body is Chaser or _pierce_left == 0:
			queue_free()
			return hits
		_pierce_left -= 1
		_struck.append(hit["rid"])

	global_position = query.to
	_distance_left -= distance
	if _distance_left <= 0.0:
		queue_free()
	return hits
