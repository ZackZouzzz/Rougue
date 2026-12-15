extends "res://game/world/landscapes/landscape.gd"

const Lang = preload("res://game/ui/language.gd")

const LampObjective = preload("res://game/world/lamp_objective.gd")
const SpawnDirector = preload("res://game/world/spawn_director.gd")
const Shooter = preload("res://game/world/ranged_enemy.gd")
const Config = preload("res://game/content/combat_config.gd")
const Progression = preload("res://game/progression/run_progression.gd")
const Crossing = preload("res://game/world/landscapes/crossing.gdshader")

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
var _tracks: ShaderMaterial
var _objective: LampObjective
var _progression: Progression
var _refract_ready := false
var _placement_lit := false
var _pulse := 0.0


static func is_junction_socket(point: Vector3) -> bool:
	var depth := minf(absf(point.z), absf(absf(point.z) - BRANCH_SOCKET_DEPTH))
	return Vector2(point.x, depth).length_squared() <= LampObjective.PLACE_RADIUS * LampObjective.PLACE_RADIUS


static func reward_gallery(progress: Progression) -> String:
	if progress.has_projectile():
		if progress.upgrade_stacks.has(REFRACTION):
			return Lang.t("已拥有圣光折射")
		progress.grant_upgrade(REFRACTION)
		return Lang.t("已获得圣光折射")
	for id in [LIGHT, NOVA]:
		var rule := Config.upgrade(id)
		if int(progress.upgrade_stacks.get(id, 0)) < int(rule.maxStacks):
			progress.grant_upgrade(id)
			return Lang.t("已获得%s") % Lang.t(rule.name)
	progress.pickup_radius += Progression.PICKUP_GAIN
	return Lang.t("已获得拾荒")


func spawn_rules(difficulty: StringName) -> Dictionary:
	var rules := Config.difficulty(difficulty)
	var smaller_wave := func(count: float) -> int: return maxi(1, int(count) - 2)
	return {"roamingInterval": 4.2, "chargingInterval": 2.7, "guaranteedElite": false, "surgeChasers": 0,
		"roamingBatchSize": rules.roamingBatchSize.map(smaller_wave),
		"chargingBatchSize": rules.chargingBatchSize.map(smaller_wave),
		"enemyMoveSpeedMultiplier": float(rules.enemyMoveSpeedMultiplier) * 0.60,
		"enemyDamageMultiplier": float(rules.enemyDamageMultiplier) * 0.50,
		"warningDurationMultiplier": float(rules.warningDurationMultiplier) * 1.18,
		"attackCooldownMultiplier": float(rules.attackCooldownMultiplier) * 1.22,
		"bossHealthMultiplier": float(rules.bossHealthMultiplier) * 0.65,
		"bossNovaSummonCountMultiplier": float(rules.bossNovaSummonCountMultiplier) * 0.5}


func _ready() -> void:
	_landscape(Place.MINE, preload("res://game/world/landscapes/mine.glb"),
		preload("res://game/world/landscapes/mine.webp"))
	_tracks = _material(Crossing)
	_tracks.set_shader_parameter("kind", 2)
	_tracks.set_shader_parameter("socket_depth", BRANCH_SOCKET_DEPTH)
	scenery.get_node("Turnout").material_override = _tracks
	for bounds: Rect2 in ROCKS:
		var center := bounds.get_center()
		_boundary(Vector3(center.x, 0.12, center.y), Vector3(bounds.size.x, 0.33, bounds.size.y))
	for id in WAYPOINTS.size():
		_paths.add_point(id, WAYPOINTS[id])
		for other in id:
			if _clear(WAYPOINTS[id], WAYPOINTS[other]):
				_paths.connect_points(id, other)


func label_stations(objective: LampObjective) -> void:
	_objective = objective
	_progression = get_node_or_null("../Experience") as Progression
	objective.refracted.connect(_on_refraction)
	for index in objective.stations.size():
		objective.stations[index].display_name = [Lang.t("长廊灯"), Lang.t("岔路灯"), Lang.t("矿穴末灯")][index]
		objective.stations[index].update_display(objective.required_ticks())


func _on_refraction(point: Vector3) -> void:
	_placement_lit = true
	if is_junction_socket(point):
		_tracks.set_shader_parameter("pulse_center", Vector2(point.x, point.z))
		_pulse = 1.0


func _process(delta: float) -> void:
	super._process(delta)
	if not _objective:
		return
	var ready_now := _progression != null and _progression.upgrade_stacks.has(REFRACTION)
	if ready_now != _refract_ready:
		_refract_ready = ready_now
		_tracks.set_shader_parameter("refract_ready", ready_now)
	# Replicas receive the placement flag without a local projectile collision.
	if _objective.placement_refracted and not _placement_lit:
		_on_refraction(_objective.lamp.position)
	_placement_lit = _objective.placement_refracted
	if _pulse > 0.0:
		_pulse = maxf(0.0, _pulse - delta * 2.0)
		_tracks.set_shader_parameter("pulse", _pulse)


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
