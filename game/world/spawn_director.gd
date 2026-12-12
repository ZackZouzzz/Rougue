extends Node3D

signal hostile_shot_requested(origin: Vector3, direction: Vector3)

const Chaser = preload("res://game/world/chaser.gd")
const Charger = preload("res://game/world/charger.gd")
const RangedEnemy = preload("res://game/world/ranged_enemy.gd")
const CHASER_SCENE: PackedScene = preload("res://game/world/chaser.tscn")
const CHARGER_SCENE: PackedScene = preload("res://game/world/charger.tscn")
const RANGED_SCENE: PackedScene = preload("res://game/world/ranged_enemy.tscn")
const BOSS_SCENE: PackedScene = preload("res://game/world/gatekeeper.tscn")
const ARENA = preload("res://game/world/graybox_arena.gd")

# Interval and enemy cap apply to the roaming wave. Station guards are added separately.
const TRIAL_WAVES := [
	{"starts_at": 0.0, "interval": 1.75, "cap": 8},
	{"starts_at": 18.0, "interval": 1.25, "cap": 14},
	{"starts_at": 40.0, "interval": 0.95, "cap": 22},
]
# Full-level weights are chaser, charger, and ranged enemy, in that order.
const FULL_WAVES := [
	{"starts_at": 0.0, "interval": 3.25, "cap": 8, "weights": Vector3i(100, 0, 0)},
	{"starts_at": 120.0, "interval": 1.95, "cap": 14, "weights": Vector3i(70, 16, 14)},
	{"starts_at": 360.0, "interval": 1.40, "cap": 20, "weights": Vector3i(52, 24, 24)},
	{"starts_at": 600.0, "interval": 1.00, "cap": 27, "weights": Vector3i(40, 30, 30)},
]
const WALL_INSET := 0.42
const VIEW_CLEARANCE := 0.53
const SPAWN_SPACING := 0.6
const SPAWN_ATTEMPTS := 36

@export var enabled := true
var full_level := false
var party_size := 1
var arena_half_size := ARENA.HALF_SIZE

var _rng := RandomNumberGenerator.new()
var _elapsed := 0.0
var _next_spawn := 0.45
var _wave_index := 0
var _next_entity_id := 1


func set_run_seed(value: int) -> void:
	_rng.seed = value


func advance(delta: float, camera: Camera3D) -> void:
	if not enabled:
		return

	_elapsed += delta
	var waves := FULL_WAVES if full_level else TRIAL_WAVES
	if _wave_index + 1 < waves.size() and _elapsed + 0.000001 >= waves[_wave_index + 1]["starts_at"]:
		_wave_index += 1
		if full_level:
			_next_spawn = minf(_next_spawn, _elapsed + waves[_wave_index]["interval"])
	if _elapsed < _next_spawn:
		return

	var wave: Dictionary = waves[_wave_index]
	_next_spawn += wave["interval"] / (1.0 + 0.22 * (party_size - 1))
	if get_child_count() >= wave["cap"] + 3 * (party_size - 1):
		return

	var point := _find_spawn_position(camera)
	if point.is_finite():
		var enemy_scene := _pick_full_enemy(wave["weights"]) if full_level else CHASER_SCENE
		_add_enemy(enemy_scene, point)


func _pick_full_enemy(weights: Vector3i) -> PackedScene:
	var roll := _rng.randi_range(1, weights.x + weights.y + weights.z)
	if roll <= weights.x:
		return CHASER_SCENE
	if roll <= weights.x + weights.y:
		return CHARGER_SCENE
	return RANGED_SCENE


func add_chaser(point: Vector3) -> Chaser:
	return _add_enemy(CHASER_SCENE, point)


func add_station_guards(point: Vector3, activation_order: int) -> void:
	for side: float in [-1.0, 1.0]:
		if not full_level:
			_add_enemy(CHARGER_SCENE, point + Vector3(side * 2.7, 0.0, side * 0.3))
			add_chaser(point + Vector3(side * 3.0, 0.0, side * 1.1))
			add_chaser(point + Vector3(side * 3.35, 0.0, side * -0.55))
			continue
		for offset: float in [-1.45, -0.65, 0.65, 1.45]:
			add_chaser(point + Vector3(side * 3.15, 0.0, offset))
		if activation_order >= 2:
			_add_enemy(CHARGER_SCENE, point + Vector3(side * 2.7, 0.0, 0.0))
		if activation_order >= 3:
			_add_enemy(RANGED_SCENE, point + Vector3(side * 4.0, 0.0, side * 0.4))


func add_boss(point: Vector3) -> Chaser:
	var boss := _add_enemy(BOSS_SCENE, point)
	boss.max_health = roundi(boss.max_health * (1.0 + 0.35 * (party_size - 1)))
	boss.health = boss.max_health
	return boss


func _add_enemy(scene: PackedScene, point: Vector3) -> Chaser:
	var enemy := scene.instantiate() as Chaser
	enemy.position = point
	enemy.entity_id = _next_entity_id
	_next_entity_id += 1
	if enemy is Charger:
		enemy.arena_half_size = arena_half_size
	if enemy is RangedEnemy:
		enemy.shot_requested.connect(hostile_shot_requested.emit)
	add_child(enemy)
	return enemy


func _find_spawn_position(camera: Camera3D) -> Vector3:
	var limit := arena_half_size - Vector2.ONE * WALL_INSET
	var viewport_rect := camera.get_viewport().get_visible_rect()
	var screen_padding := VIEW_CLEARANCE * viewport_rect.size.y / camera.size
	var visible_area := viewport_rect.grow(screen_padding)
	var enemies := get_children()
	for attempt in range(SPAWN_ATTEMPTS):
		var point := Vector3(_rng.randf_range(-limit.x, limit.x), 0.0,
			_rng.randf_range(-limit.y, limit.y))
		if visible_area.has_point(camera.unproject_position(to_global(point))):
			continue

		var clear := true
		for enemy: Node3D in enemies:
			if enemy.position.distance_squared_to(point) < SPAWN_SPACING * SPAWN_SPACING:
				clear = false
				break
		if clear:
			return point
	return Vector3.INF
