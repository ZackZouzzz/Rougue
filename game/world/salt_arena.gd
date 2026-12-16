extends "res://game/world/landscapes/landscape.gd"

const Lang = preload("res://game/ui/language.gd")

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
var reverse_tide := false
var _tick := 0
var _preview := false
var _objective: LampObjective
var _surface := ShaderMaterial.new()
var _spray: MultiMeshInstance3D
var _actor: Node3D


func spawn_rules(difficulty: StringName) -> Dictionary:
	var rules := Config.difficulty(difficulty)
	var reduce := func(n: float) -> int: return maxi(1, int(n) - 2)
	return {"roamingInterval": 5.0, "chargingInterval": 3.8, "guaranteedElite": false, "surgeChasers": 0,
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
	_actor = get_node_or_null("../Player")
	for i in objective.stations.size():
		objective.stations[i].display_name = [Lang.t("西灯"), Lang.t("北灯"), Lang.t("南灯")][basin(objective.stations[i].position)]
		objective.stations[i].update_display(objective.required_ticks())
	objective.guards_requested.connect(_start_tide)


func _start_tide(_point: Vector3, number: int) -> void:
	if start_tick >= 0:
		return
	start_tick = _tick
	var origin := basin(_objective.stations[number - 1].position)
	_preview = origin == WEST
	first_side = SOUTH if origin == SOUTH else NORTH
	if reverse_tide:
		first_side = NORTH + SOUTH - first_side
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
	# Practice has no west beacon. The physical basin determines which lamps flood.
	for station in _objective.stations:
		var wet := phase == Phase.FLOOD and not demonstration and basin(station.position) == side
		if station.submerged != wet:
			station.submerged = wet
			station.update_display(_objective.required_ticks())
	_surface.set_shader_parameter("active_side", -1.0 if side == NORTH else 1.0)
	_surface.set_shader_parameter("phase", phase)
	_surface.set_shader_parameter("demonstration", demonstration)
	_surface.set_shader_parameter("seconds", float(age) / hz)
	_spray.visible = phase == Phase.WARNING or phase == Phase.FLOOD
	if _spray.visible:
		if _actor:
			_surface.set_shader_parameter("actor", Vector2(_actor.position.x, _actor.position.z))
		var travel := float(ticks_left) / warning if phase == Phase.WARNING else 0.0
		var front := lerpf(BANK, half_size.y, travel)
		_surface.set_shader_parameter("front", front)
		_spray.position.z = front * (-1.0 if side == NORTH else 1.0)


func damage_due() -> bool:
	return phase == Phase.FLOOD and not demonstration and ticks_left % Engine.physics_ticks_per_second == 0


static func basin(point: Vector3) -> int:
	if point.x >= EAST or absf(point.z) <= BANK:
		return WEST
	return NORTH if point.z < 0.0 else SOUTH


func threatens(point: Vector3) -> bool:
	return not demonstration and phase in [Phase.WARNING, Phase.FLOOD] and basin(point) == side


func _ready() -> void:
	_surface.shader = SaltFloor
	_surface.set_shader_parameter("bank", BANK)
	_surface.set_shader_parameter("east", EAST)
	_landscape(Place.SALT, preload("res://game/world/landscapes/salt.glb"),
		preload("res://game/world/landscapes/salt.webp"), _surface)
	var width := (half_size.x + EAST) * 0.5
	_spray = _swarm(Vector3(EAST - width, 0.05, 0), Vector2(width, 0.10),
		108, Color("#aff8ff"), 0.19, 0.08, 0.29)
	_spray.hide()
	for x in [-3.1, 3.9]:
		var label := Label3D.new()
		label.text = Lang.t("盐堤 · 高地")
		label.position = Vector3(x, 0.024, 0)
		label.rotation.x = -PI / 2
		label.font_size = 40
		label.pixel_size = 0.006
		label.modulate = Color("#c3f8df")
		label.outline_size = 7
		add_child(label)
