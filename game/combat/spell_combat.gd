extends Node3D

signal enemy_died(entity_id: int, ground_position: Vector3)
signal steam_burst_triggered

const Chaser = preload("res://game/world/chaser.gd")
const Projectile = preload("res://game/combat/straight_projectile.gd")
const StraightDef = preload("res://game/content/straight_spell_def.gd")
const FIRE_BOLT: PackedScene = preload("res://game/combat/fire_bolt.tscn")
const FROST_NEEDLE: PackedScene = preload("res://game/combat/frost_needle.tscn")
const HOSTILE_BOLT: PackedScene = preload("res://game/combat/hostile_bolt.tscn")
const FIRE_DEFINITION = preload("res://game/content/fire_bolt.tres")
const FROST_DEFINITION = preload("res://game/content/frost_nova.tres")
const NEEDLE_DEFINITION = preload("res://game/content/frost_needle.tres")
const HOSTILE_DEFINITION = preload("res://game/content/hostile_bolt.tres")
const STEAM_BURST: PackedScene = preload("res://game/combat/steam_burst.tscn")
const STEAM_RADIUS := 0.64
const STEAM_DAMAGE := 8
const LAUNCH_HEIGHT := Vector3(0.0, 0.21, 0.0)
const WALL_AND_ENEMY_MASK := 5
const WALL_AND_PLAYER_MASK := 3

@export var auto_cast := true

@onready var bolts: Node3D = $Bolts
@onready var hostile_bolts: Node3D = $HostileBolts
@onready var _effects: Node3D = $Effects

var _cooldown := 0.0
var _frost_cooldown := 0.0
var _needle_cooldown := 0.0
var _query := PhysicsRayQueryParameters3D.new()
var _hostile_query := PhysicsRayQueryParameters3D.new()
var _burst_targets: Dictionary[int, bool] = {}
var _death_ring: TorusMesh
var _frost_ring: TorusMesh
var steam_burst_count := 0


func _ready() -> void:
	_query.collision_mask = WALL_AND_ENEMY_MASK
	_query.hit_from_inside = true
	_hostile_query.collision_mask = WALL_AND_PLAYER_MASK
	_hostile_query.hit_from_inside = true
	_death_ring = _make_ring(0.145, 0.18, Color("#ffb264"))
	_frost_ring = _make_ring(0.93, 1.0, Color("#82edff"))


func _make_ring(inner: float, outer: float, tint: Color) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 36
	mesh.ring_segments = 6
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = tint
	mesh.material = material
	return mesh


func advance_statuses(enemies: Array[Node]) -> void:
	_burst_targets.clear()
	for enemy: Chaser in enemies:
		if enemy.health == 0:
			continue
		var burn_damage := enemy.status.advance_tick()
		if burn_damage > 0:
			_resolve_hit(enemy, burn_damage)
		enemy.update_status_marks()


func advance(delta: float, origin: Vector3, enemies: Array[Node], fire_level: int, frost_level: int,
		needle_level: int) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_frost_cooldown = maxf(0.0, _frost_cooldown - delta)
	_needle_cooldown = maxf(0.0, _needle_cooldown - delta)
	if auto_cast and fire_level > 0 and _cooldown <= 0.000001:
		if _launch_aimed(FIRE_BOLT, FIRE_DEFINITION, origin, enemies, fire_level):
			_cooldown = FIRE_DEFINITION.cooldown_seconds
	if auto_cast and needle_level > 0 and _needle_cooldown <= 0.000001:
		if _launch_aimed(FROST_NEEDLE, NEEDLE_DEFINITION, origin, enemies, needle_level):
			_needle_cooldown = NEEDLE_DEFINITION.cooldown_seconds

	for bolt: Projectile in bolts.get_children():
		if bolt.is_queued_for_deletion():
			continue
		for body in bolt.advance(delta, _query):
			var enemy := body as Chaser
			if enemy == null or enemy.health == 0:
				continue
			if bolt.element == StraightDef.Element.FIRE:
				_resolve_fire_hit(enemy, bolt.damage, enemies)
			elif bolt.element == StraightDef.Element.FROST:
				_resolve_frost_hit(enemy, bolt.damage)
	if auto_cast and frost_level > 0 and _frost_cooldown <= 0.000001:
		_cast_frost(origin, enemies, frost_level)


func _cast_frost(origin: Vector3, enemies: Array[Node], level: int) -> void:
	var radius: float = FROST_DEFINITION.radius_by_level[level - 1]
	var did_cast := false
	for enemy: Chaser in enemies:
		var offset := enemy.position - origin
		if enemy.health == 0 or Vector2(offset.x, offset.z).length_squared() > radius * radius:
			continue
		_resolve_frost_hit(enemy, FROST_DEFINITION.damage)
		did_cast = true
	if did_cast:
		_frost_cooldown = FROST_DEFINITION.cooldown_by_level[level - 1]
		_show_ring(_frost_ring, origin, radius * 0.8, radius, 0.36)


func _resolve_hit(enemy: Chaser, damage: int) -> void:
	if enemy.apply_hit(damage):
		_show_ring(_death_ring, enemy.position, 1.0, 2.8, 0.25)
		enemy_died.emit(enemy.entity_id, enemy.position)


func _resolve_fire_hit(enemy: Chaser, damage: int, enemies: Array[Node]) -> void:
	if enemy.health == 0:
		return
	var reacts := not _burst_targets.has(enemy.entity_id) and enemy.status.consume_chill()
	_resolve_hit(enemy, damage)
	if reacts:
		_burst_targets[enemy.entity_id] = true
		_steam_burst(enemy.position, enemies)
	if enemy.health > 0:
		enemy.status.ignite(_ticks(FIRE_DEFINITION.burn_seconds),
			_ticks(FIRE_DEFINITION.burn_interval_seconds), FIRE_DEFINITION.burn_damage)
		enemy.update_status_marks()


func _resolve_frost_hit(enemy: Chaser, damage: int) -> void:
	_resolve_hit(enemy, damage)
	if enemy.health > 0:
		enemy.status.chill(_ticks(FROST_DEFINITION.chill_seconds), FROST_DEFINITION.chilled_speed_factor)
		enemy.update_status_marks()


func _steam_burst(point: Vector3, enemies: Array[Node]) -> void:
	steam_burst_count += 1
	steam_burst_triggered.emit()
	var effect := STEAM_BURST.instantiate() as Node3D
	effect.position = point
	effect.scale = Vector3.ONE * STEAM_RADIUS * 0.65
	_effects.add_child(effect)
	var tween := effect.create_tween().set_parallel()
	tween.tween_property(effect, "scale", Vector3.ONE * STEAM_RADIUS, 0.32)
	for vapor: MeshInstance3D in effect.get_children():
		tween.tween_property(vapor, "transparency", 1.0, 0.60)
		if vapor.name != &"Wave":
			tween.tween_property(vapor, "position:y", vapor.position.y + 0.64, 0.60)
	tween.chain().tween_callback(effect.queue_free)

	for enemy: Chaser in enemies:
		var offset := enemy.position - point
		if enemy.health > 0 and Vector2(offset.x, offset.z).length_squared() <= STEAM_RADIUS * STEAM_RADIUS:
			_resolve_hit(enemy, STEAM_DAMAGE)


func _ticks(seconds: float) -> int:
	return ceili(seconds * Engine.physics_ticks_per_second)


func _nearest_target(origin: Vector3, enemies: Array[Node], reach: float) -> Chaser:
	var closest: Chaser
	var distance_squared := reach * reach
	for enemy: Chaser in enemies:
		if enemy.health == 0:
			continue
		var offset := enemy.position - origin
		var candidate_distance := Vector2(offset.x, offset.z).length_squared()
		if candidate_distance > distance_squared:
			continue
		if closest == null or candidate_distance < distance_squared or enemy.entity_id < closest.entity_id:
			closest = enemy
			distance_squared = candidate_distance
	return closest


func _launch_bolt(origin: Vector3, direction: Vector3, level: int = 1) -> void:
	_spawn_projectile(FIRE_BOLT, FIRE_DEFINITION, bolts, origin, direction, level)


func _launch_aimed(scene: PackedScene, definition: StraightDef, origin: Vector3,
		enemies: Array[Node], level: int) -> bool:
	var target := _nearest_target(origin, enemies, definition.range_units)
	if target == null:
		return false
	var direction := target.position - origin
	direction.y = 0.0
	if direction.is_zero_approx():
		direction = Vector3.FORWARD
	_spawn_projectile(scene, definition, bolts, origin, direction.normalized(), level)
	return true


func launch_hostile_bolt(origin: Vector3, direction: Vector3) -> void:
	_spawn_projectile(HOSTILE_BOLT, HOSTILE_DEFINITION, hostile_bolts, origin, direction, 1)


func advance_hostile(delta: float) -> Dictionary[Node3D, int]:
	var damage: Dictionary[Node3D, int] = {}
	for bolt: Projectile in hostile_bolts.get_children():
		if bolt.is_queued_for_deletion():
			continue
		for body in bolt.advance(delta, _hostile_query):
			if body is CharacterBody3D and not damage.has(body):
				damage[body] = bolt.damage
	return damage


func _spawn_projectile(scene: PackedScene, definition: StraightDef, container: Node3D,
		origin: Vector3, direction: Vector3, level: int) -> void:
	var bolt := scene.instantiate() as Projectile
	bolt.launch(origin + LAUNCH_HEIGHT, direction, definition, level)
	container.add_child(bolt)


func _show_ring(mesh: TorusMesh, point: Vector3, start: float, finish: float, seconds: float) -> void:
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	ring.position = point + Vector3.UP * 0.035
	ring.scale = Vector3.ONE * start
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_effects.add_child(ring)
	var tween := ring.create_tween().set_parallel()
	tween.tween_property(ring, "scale", Vector3.ONE * finish, seconds)
	tween.tween_property(ring, "transparency", 1.0, seconds)
	tween.chain().tween_callback(ring.queue_free)
