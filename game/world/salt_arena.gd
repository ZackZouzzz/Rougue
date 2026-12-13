extends "res://game/world/graybox_arena.gd"

const LampObjective = preload("res://game/world/lamp_objective.gd")
const Config = preload("res://game/content/combat_config.gd")
const SaltFloor = preload("res://game/world/salt_floor.gdshader")

enum Phase { IDLE, CALM, WARNING, FLOOD }
const WEST := 0
const NORTH := 1
const SOUTH := 2
const BANK := 1.45
const EAST := 5.2
const BOSS_SPAWN := Vector3(8.3, 0, 0)
const CALM_SECONDS := 8
const WARNING_SECONDS := 3
const FLOOD_SECONDS := 4
const TIDE_DAMAGE := 6
const HEAL := 24

var phase := Phase.IDLE
var side := NORTH
var demonstration := false
var ticks_left := 0
var start_tick := -1
var first_side := NORTH
var _tick := 0
var _preview := false
var _objective: LampObjective
var _surface := ShaderMaterial.new()


func spawn_rules(difficulty: StringName) -> Dictionary:
	var rules := Config.difficulty(difficulty)
	var reduce := func(n: float) -> int: return maxi(1, int(n) - 2)
	return {"roamingInterval": 5.0, "chargingInterval": 3.8, "guaranteedElite": false,
		"roamingBatchSize": rules.roamingBatchSize.map(reduce),
		"chargingBatchSize": rules.chargingBatchSize.map(reduce),
		"enemyMoveSpeedMultiplier": float(rules.enemyMoveSpeedMultiplier) * 0.72,
		"enemyDamageMultiplier": float(rules.enemyDamageMultiplier) * 0.55,
		"warningDurationMultiplier": float(rules.warningDurationMultiplier) * 1.15,
		"attackCooldownMultiplier": float(rules.attackCooldownMultiplier) * 1.2,
		"bossHealthMultiplier": float(rules.bossHealthMultiplier) * 0.60,
		"bossNovaSummonCountMultiplier": float(rules.bossNovaSummonCountMultiplier) * 0.5}


func bind_objective(objective: LampObjective) -> void:
	_objective = objective
	for i in objective.stations.size():
		objective.stations[i].display_name = ["西灯", "北灯", "南灯"][i]
		objective.stations[i].update_display(objective.required_ticks())
	objective.guards_requested.connect(_start_tide)


func _start_tide(_point: Vector3, number: int) -> void:
	if start_tick >= 0:
		return
	start_tick = _tick
	_preview = number - 1 == WEST
	first_side = SOUTH if number - 1 == SOUTH else NORTH
	advance(_tick)


func sync_start(start: int, initial_side: int, preview: bool, tick: int) -> void:
	start_tick = start
	first_side = initial_side
	_preview = preview
	advance(tick)


func tide_origin() -> Array:
	return [start_tick, first_side, _preview]


func advance(tick: int) -> void:
	_tick = tick
	if start_tick < 0:
		return
	var hz := Engine.physics_ticks_per_second
	var warning := WARNING_SECONDS * hz
	var flood := FLOOD_SECONDS * hz
	var calm := CALM_SECONDS * hz
	var cycle := calm + warning + flood
	var age := tick - start_tick
	var intro := warning + flood if _preview else 0
	demonstration = age < intro
	var elapsed := maxi(0, age - intro)
	var alternate := (elapsed / cycle) % 2 == 1
	side = NORTH + SOUTH - first_side if alternate else first_side
	var within := age + calm if demonstration else elapsed % cycle
	if within < calm:
		phase = Phase.CALM
		ticks_left = calm - within
	elif within < calm + warning:
		phase = Phase.WARNING
		ticks_left = calm + warning - within
	else:
		phase = Phase.FLOOD
		ticks_left = cycle - within
	for index: int in [NORTH, SOUTH]:
		var station := _objective.stations[index]
		var wet := phase == Phase.FLOOD and not demonstration and index == side
		if station.submerged != wet:
			station.submerged = wet
			station.update_display(_objective.required_ticks())
	_surface.set_shader_parameter("active_side", -1.0 if side == NORTH else 1.0)
	_surface.set_shader_parameter("phase", phase)
	_surface.set_shader_parameter("seconds", float(age) / hz)
	_surface.set_shader_parameter("remaining", float(ticks_left) / hz)


func damage_due() -> bool:
	return phase == Phase.FLOOD and not demonstration and ticks_left % Engine.physics_ticks_per_second == 0


static func basin(point: Vector3) -> int:
	if point.x >= EAST or absf(point.z) <= BANK:
		return WEST
	return NORTH if point.z < 0.0 else SOUTH


func threatens(point: Vector3) -> bool:
	return not demonstration and phase in [Phase.WARNING, Phase.FLOOD] and basin(point) == side


func _ready() -> void:
	super._ready()
	_surface.shader = SaltFloor
	_surface.set_shader_parameter("bank", BANK)
	_surface.set_shader_parameter("east", EAST)
	var ground := PlaneMesh.new()
	ground.size = half_size * 2.0
	_add_mesh(ground, _surface, Vector3.UP * 0.008)
	_build_landmarks()


func _build_landmarks() -> void:
	var salt := _stone_material(Color("#e7f1e0"))
	var blue := _stone_material(Color("#83cfcf"))
	var copper := _stone_material(Color("#bf7340"))
	# Crystals and bollards sit outside the playable boundary, leaving escape routes clear.
	for sign_z in [-1, 1]:
		for x in [-9.8, -6.5, -3.2, 0.2, 3.5, 6.8, 10.0]:
			for i in 3:
				var shard := CylinderMesh.new()
				shard.radial_segments = 5
				shard.top_radius = 0.0
				shard.bottom_radius = 0.18
				shard.height = 0.78 if i == 1 else 0.43
				_add_mesh(shard, salt if i == 1 else blue,
					Vector3(x + (i - 1) * 0.2, 0.16 + shard.height * 0.5, sign_z * (half_size.y + 0.12)))
		for x in [-half_size.x - 0.12, half_size.x + 0.12]:
			var post := CylinderMesh.new()
			post.radial_segments = 8
			post.top_radius = 0.13
			post.bottom_radius = 0.18
			post.height = 0.8
			_add_mesh(post, copper, Vector3(x, 0.4, BANK * sign_z))
	for x in [-3.1, 3.9]:
		var label := Label3D.new()
		label.text = "盐堤 · 高地"
		label.position = Vector3(x, 0.024, 0)
		label.rotation.x = -PI / 2
		label.font_size = 40
		label.pixel_size = 0.006
		label.modulate = Color("#c3f8df")
		label.outline_size = 7
		add_child(label)
