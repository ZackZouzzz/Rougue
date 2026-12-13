extends "res://game/world/graybox_arena.gd"

const Config = preload("res://game/content/combat_config.gd")
const Objective = preload("res://game/world/lamp_objective.gd")
const Battle = preload("res://game/world/city_battle.gd")
const BOSS_SCENE = preload("res://game/world/city_boss.tscn")
const FLOOR = preload("res://game/world/city_floor.gdshader")
const DISTRICTS := ["钟楼", "炮台", "工坊", "驿站"]
const SUPPORT := ["波纹", "射线", "护甲", "援军"]
const DIRECTIONS := ["↖", "↗", "↙", "↘"]
const COLORS := ["#69d4ef", "#ff835a", "#f6c35b", "#ce93ef"]
const HEAL := 24

var battle := Battle.new()
var remaining: Array[int] = []
var _objective: Objective
var _floor := ShaderMaterial.new()
var _labels: Array[Label3D] = []
var _last_count := -1
var _spark: MeshInstance3D
var _smith_label := Label3D.new()


func spawn_rules(difficulty: StringName) -> Dictionary:
	var rules := Config.difficulty(difficulty)
	var pools: Dictionary = rules.beaconPools.duplicate(true)
	pools["4"] = [Config.CHASER, Config.CHASER, Config.CHARGER] if difficulty != Config.EASY else [Config.CHASER]
	var reduce := func(n: float) -> int: return maxi(1, int(n) - 2)
	return {"beaconPools": pools, "roamingInterval": 4.8, "chargingInterval": 3.9,
		"roamingBatchSize": rules.roamingBatchSize.map(reduce),
		"chargingBatchSize": rules.chargingBatchSize.map(reduce), "guaranteedElite": false,
		"enemyMoveSpeedMultiplier": float(rules.enemyMoveSpeedMultiplier) * 0.75,
		"enemyDamageMultiplier": float(rules.enemyDamageMultiplier) * 0.55,
		"bossHealthMultiplier": float(rules.bossHealthMultiplier) * (0.88 if difficulty == Config.EASY else 2.1)}


func bind_objective(objective: Objective) -> void:
	_objective = objective
	for i in DISTRICTS.size():
		var station := objective.stations[i]
		station.display_name = DISTRICTS[i]
		_build_gate(station.position, i)
	_objective.station_lit.connect(func(_station): _sync_route())
	_sync_route()


func locked_in() -> bool:
	return _objective.lit_count >= 2


func preview() -> Array[int]:
	var pair: Array[int] = []
	if not locked_in() and _objective.lit_count == 1 and _objective.aligned and not _objective.station.lit:
		for i in remaining:
			if _objective.stations[i] != _objective.station:
				pair.append(i)
	return pair


func pair_text(pair: Array[int]) -> String:
	return SUPPORT[pair[0]] + " + " + SUPPORT[pair[1]] if pair.size() == 2 else ""


func _sync_route() -> void:
	if _last_count == _objective.lit_count:
		return
	_last_count = _objective.lit_count
	remaining.clear()
	var active := Vector4.ZERO
	for i in DISTRICTS.size():
		var station := _objective.stations[i]
		if not station.lit:
			remaining.append(i)
			active[i] = 1.0
		station.locked = locked_in() and not station.lit
		station.extinguished = station.locked
		station.update_display(_objective.required_ticks())
		_labels[i].text = "已切断" if station.lit else SUPPORT[i]
		_labels[i].modulate = Color("#71ffd0") if station.lit else Color(COLORS[i])
	_floor.set_shader_parameter("links", active)


func begin_district(point: Vector3, number: int, run: Node) -> void:
	battle.begin_district(run, number - 1, point)


func advance(run: Node) -> void:
	battle.advance(run, remaining)
	_render(battle.spark_visible(1))


func snapshot(id: int) -> Array:
	return battle.snapshot(id)


func apply_snapshot(data: Array, boss: Node) -> void:
	_sync_route()
	battle.sync(data, boss)
	_render(data.back())


func _render(spark_visible: bool) -> void:
	_smith_label.visible = battle.smith_position.is_finite()
	if _smith_label.visible:
		_smith_label.position = battle.smith_position + Vector3.UP * 0.77
	_spark.visible = spark_visible
	_spark.position = battle.spark + Vector3.UP * 0.28
	_floor.set_shader_parameter("action", battle.action)
	_floor.set_shader_parameter("center", Vector2(battle.origin.x, battle.origin.z))
	_floor.set_shader_parameter("aim", Vector2(battle.direction.x, battle.direction.z))
	_floor.set_shader_parameter("progress", battle.progress())
	_floor.set_shader_parameter("radius", battle.radius())
	_floor.set_shader_parameter("beam_length", battle.beam_length)
	_floor.set_shader_parameter("incoming", battle.incoming)


func _ready() -> void:
	super._ready()
	_floor.shader = FLOOR
	var ground := PlaneMesh.new()
	ground.size = half_size * 2.0
	_add_mesh(ground, _floor, Vector3.UP * 0.009)
	var gem := PrismMesh.new()
	gem.size = Vector3(0.32, 0.52, 0.32)
	_spark = MeshInstance3D.new()
	_spark.mesh = gem
	_spark.material_override = _glow(Color("#61ffb9"))
	_spark.hide()
	add_child(_spark)
	_smith_label.text = "护甲工"
	_smith_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_smith_label.modulate = Color(COLORS[Battle.ARMOR])
	_smith_label.pixel_size = 0.005
	_smith_label.hide()
	add_child(_smith_label)
	# A low parapet keeps the playfield and all lines of sight open.
	var basalt := _stone_material(Color("#414268"))
	var brass := _stone_material(Color("#c49153"))
	for sign_z in [-1, 1]:
		for x in range(-10, 11, 2):
			_box(Vector3(x, 0.24, sign_z * 7.28), Vector3(0.83, 0.48, 0.3), basalt)
			_box(Vector3(x, 0.49, sign_z * 7.28), Vector3(0.91, 0.06, 0.32), brass)


func _glow(tint: Color) -> StandardMaterial3D:
	var mat := _stone_material(tint)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func _box(point: Vector3, size: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add_mesh(mesh, mat, point)


func _build_gate(point: Vector3, index: int) -> void:
	var tint := _glow(Color(COLORS[index]))
	var stone := _stone_material(Color("#545071"))
	var sign_x := signf(point.x)
	var gate := point + Vector3.RIGHT * sign_x * 1.6
	for side in [-1, 1]:
		var base: Vector3 = gate + Vector3.RIGHT * side * 0.44
		_box(base + Vector3.UP * 0.27, Vector3(0.20, 0.54, 0.26), stone)
		_box(base + Vector3.UP * 0.57, Vector3(0.23, 0.08, 0.29), tint)
	_box(gate + Vector3.UP * 0.69, Vector3(1.24, 0.17, 0.36), stone)
	var label := Label3D.new()
	label.position = gate + Vector3.UP * 1.04
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 48
	label.pixel_size = 0.0056
	label.outline_size = 9
	_labels.append(label)
	add_child(label)
