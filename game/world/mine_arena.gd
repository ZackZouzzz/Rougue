extends "res://game/world/graybox_arena.gd"

const LampObjective = preload("res://game/world/lamp_objective.gd")
const SpawnDirector = preload("res://game/world/spawn_director.gd")
const Shooter = preload("res://game/world/ranged_enemy.gd")
const Config = preload("res://game/content/combat_config.gd")
const Progression = preload("res://game/progression/run_progression.gd")

const GALLERY := 0
const JUNCTION := 1
const TERMINAL := 2
const BOSS_SPAWN := Vector3(9.30, 0.0, 0.0)
const REFRACTION := &"upg_refract"
const GALLERY_REWARD := &"gallery_reward"
const LIGHT := &"upg_bright_lantern"
const NOVA := &"upg_recall_nova"
const BRANCH_SOCKET_DEPTH := 5.6
const BEACON_HEAL := 24
const ROCKS := [
	Rect2(-11.2, -7.2, 8.9, 5.8), Rect2(-11.2, 1.4, 8.9, 5.8),
	Rect2(2.35, -5.15, 2.65, 3.75), Rect2(2.35, 1.4, 2.65, 3.75),
]
const WAYPOINTS := [Vector2(-1.65, 0.0), Vector2(1.65, 0.0), Vector2(5.7, 0.0),
	Vector2(1.65, -5.85), Vector2(5.7, -5.85), Vector2(1.65, 5.85), Vector2(5.7, 5.85)]
const GALLERY_PACK := [Vector3(-7.95, 0.0, 0.0), Vector3(-7.12, 0.0, 0.0), Vector3(-6.29, 0.0, 0.0)]
const BRANCH_SENTRIES := [Vector3(0.0, 0.0, -2.72), Vector3(0.0, 0.0, 2.72)]

var _paths := AStar2D.new()


static func is_junction_socket(point: Vector3) -> bool:
	var depth := minf(absf(point.z), absf(absf(point.z) - BRANCH_SOCKET_DEPTH))
	return Vector2(point.x, depth).length_squared() <= LampObjective.PLACE_RADIUS * LampObjective.PLACE_RADIUS


static func reward_gallery(progress: Progression) -> String:
	if progress.has_projectile():
		if progress.upgrade_stacks.has(REFRACTION):
			return "已拥有圣光折射"
		progress.grant_upgrade(REFRACTION)
		return "已获得圣光折射"
	for id in [LIGHT, NOVA]:
		var rule := Config.upgrade(id)
		if int(progress.upgrade_stacks.get(id, 0)) < int(rule.maxStacks):
			progress.grant_upgrade(id)
			return "已获得%s" % rule.name
	progress.pickup_radius += Progression.PICKUP_GAIN
	return "已获得拾荒"


func spawn_rules(difficulty: StringName) -> Dictionary:
	var rules := Config.difficulty(difficulty)
	var smaller_wave := func(count: float) -> int: return maxi(1, int(count) - 2)
	return {"roamingInterval": 4.2, "chargingInterval": 2.7, "guaranteedElite": false,
		"roamingBatchSize": rules.roamingBatchSize.map(smaller_wave),
		"chargingBatchSize": rules.chargingBatchSize.map(smaller_wave),
		"enemyMoveSpeedMultiplier": float(rules.enemyMoveSpeedMultiplier) * 0.60,
		"enemyDamageMultiplier": float(rules.enemyDamageMultiplier) * 0.50,
		"warningDurationMultiplier": float(rules.warningDurationMultiplier) * 1.18,
		"attackCooldownMultiplier": float(rules.attackCooldownMultiplier) * 1.22,
		"bossHealthMultiplier": float(rules.bossHealthMultiplier) * 0.65,
		"bossNovaSummonCountMultiplier": float(rules.bossNovaSummonCountMultiplier) * 0.5}


func _ready() -> void:
	super._ready()
	var rock := _stone_material(Color("#363d46"))
	var top := _stone_material(Color("#75624f"))
	for bounds: Rect2 in ROCKS:
		var center := bounds.get_center()
		_add_wall(Vector3(center.x, 0.12, center.y), Vector3(bounds.size.x, 0.33, bounds.size.y), rock, top)
	var rail := _stone_material(Color("#71624f"))
	for offset in [-0.39, 0.39]:
		_rail(Vector3(-2.75, 0.019, offset), Vector3(16.9, 0.018, 0.045), rail)
		_rail(Vector3(offset, 0.019, 0.0), Vector3(0.045, 0.018, 12.9), rail)
		for depth in [-BRANCH_SOCKET_DEPTH, BRANCH_SOCKET_DEPTH]:
			_rail(Vector3(2.8, 0.019, depth + offset), Vector3(5.6, 0.018, 0.045), rail)
	for index in 20:
		_rail(Vector3(-10.7 + 0.52 * index, 0.009, 0.0), Vector3(0.08, 0.014, 1.04), rail)
	var marker := _stone_material(Color("#69a9a3"))
	for depth in [-BRANCH_SOCKET_DEPTH, 0.0, BRANCH_SOCKET_DEPTH]:
		var socket := TorusMesh.new()
		socket.inner_radius = 0.37
		socket.outer_radius = 0.43
		_add_mesh(socket, marker, Vector3(0.0, 0.039, depth))
	for id in WAYPOINTS.size():
		_paths.add_point(id, WAYPOINTS[id])
		for other in id:
			if _clear(WAYPOINTS[id], WAYPOINTS[other]):
				_paths.connect_points(id, other)


func label_stations(objective: LampObjective) -> void:
	for index in objective.stations.size():
		objective.stations[index].display_name = ["长廊灯", "岔路灯", "矿穴末灯"][index]
		objective.stations[index].update_display(objective.required_ticks())


func populate(director: SpawnDirector) -> void:
	var count := 2 if director.difficulty_id == Config.EASY else GALLERY_PACK.size()
	for point: Vector3 in GALLERY_PACK.slice(0, count):
		director.add_chaser(point)


func release_junction(director: SpawnDirector) -> void:
	for point: Vector3 in BRANCH_SENTRIES:
		var sentry := director.add_enemy(Config.SHOOTER, point) as Shooter
		sentry.hold_position = true
		sentry.knockback_resist = 1.0
	director.add_chaser(Vector3(1.45, 0.0, 0.0))


func spawn_allowed(point: Vector3) -> bool:
	var ground := Vector2(point.x, point.z)
	for bounds: Rect2 in ROCKS:
		if bounds.grow(0.45).has_point(ground):
			return false
	return true


func waypoint(from: Vector3, to: Vector3) -> Vector3:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	if _clear(a, b):
		return Vector3.INF
	var start := _closest_visible(a)
	var finish := _closest_visible(b)
	if start < 0 or finish < 0:
		return Vector3.INF
	var path := _paths.get_id_path(start, finish)
	if path.is_empty():
		return Vector3.INF
	var point: Vector2 = WAYPOINTS[path[0]]
	for index in range(path.size() - 1, 0, -1):
		var candidate: Vector2 = WAYPOINTS[path[index]]
		if _clear(a, candidate):
			point = candidate
			break
	return Vector3(point.x, 0.0, point.y)


func _closest_visible(point: Vector2) -> int:
	var best := -1
	var distance := INF
	for id in WAYPOINTS.size():
		var gap := point.distance_squared_to(WAYPOINTS[id])
		if gap < distance and _clear(point, WAYPOINTS[id]):
			best = id
			distance = gap
	return best


func _clear(a: Vector2, b: Vector2) -> bool:
	for bounds: Rect2 in ROCKS:
		var clearance := bounds.grow(0.22)
		if clearance.has_point(a) or clearance.has_point(b):
			clearance = bounds
		if _crosses_rect(a, b - a, clearance):
			return false
	return true


func _crosses_rect(origin: Vector2, motion: Vector2, bounds: Rect2) -> bool:
	var enter := 0.0
	var leave := 1.0
	for axis in 2:
		if is_zero_approx(motion[axis]):
			if origin[axis] < bounds.position[axis] or origin[axis] > bounds.end[axis]:
				return false
			continue
		var near := (bounds.position[axis] - origin[axis]) / motion[axis]
		var far := (bounds.end[axis] - origin[axis]) / motion[axis]
		enter = maxf(enter, minf(near, far))
		leave = minf(leave, maxf(near, far))
		if enter > leave:
			return false
	return true


func _rail(point: Vector3, size: Vector3, material: Material) -> void:
	var box := BoxMesh.new()
	box.size = size
	_add_mesh(box, material, point)
