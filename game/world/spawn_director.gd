extends Node3D

const Chaser = preload("res://game/world/chaser.gd")
const CHASER_SCENE: PackedScene = preload("res://game/world/chaser.tscn")
const CHARGER_SCENE: PackedScene = preload("res://game/world/charger.tscn")
const ARENA = preload("res://game/world/graybox_arena.gd")

# Each row is start time, spawn interval, and living enemy limit.
const WAVES := [
	[0.0, 1.75, 8],
	[18.0, 1.25, 14],
	[40.0, 0.95, 22],
]
const WALL_INSET := 0.42
const VIEW_CLEARANCE := 0.53
const SPAWN_SPACING := 0.6
const SPAWN_ATTEMPTS := 36

@export var enabled := true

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
	if _wave_index + 1 < WAVES.size() and _elapsed >= WAVES[_wave_index + 1][0]:
		_wave_index += 1
	if _elapsed < _next_spawn:
		return

	var wave: Array = WAVES[_wave_index]
	_next_spawn += wave[1]
	if get_child_count() >= wave[2]:
		return

	var point := _find_spawn_position(camera)
	if point.is_finite():
		add_chaser(point)


func add_chaser(point: Vector3) -> Chaser:
	return _add_enemy(CHASER_SCENE, point)


func add_station_guards(point: Vector3) -> void:
	for side: float in [-1.0, 1.0]:
		_add_enemy(CHARGER_SCENE, point + Vector3(side * 2.7, 0.0, side * 0.3))
		add_chaser(point + Vector3(side * 3.0, 0.0, side * 1.1))
		add_chaser(point + Vector3(side * 3.35, 0.0, side * -0.55))


func _add_enemy(scene: PackedScene, point: Vector3) -> Chaser:
	var enemy := scene.instantiate() as Chaser
	enemy.position = point
	enemy.entity_id = _next_entity_id
	_next_entity_id += 1
	add_child(enemy)
	return enemy


func _find_spawn_position(camera: Camera3D) -> Vector3:
	var limit: Vector2 = ARENA.HALF_SIZE - Vector2.ONE * WALL_INSET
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
