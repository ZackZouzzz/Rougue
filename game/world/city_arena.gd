extends "res://game/world/landscapes/landscape.gd"

const Lang = preload("res://game/ui/language.gd")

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
var friendly_labels: Array[String] = []
var _objective: Objective
var _floor := ShaderMaterial.new()
var _labels: Array[Label3D] = []
var _last_count := -1
var _spark: MeshInstance3D
var _smith_label := Label3D.new()


func spawn_rules(difficulty: StringName) -> Dictionary:
	var rules := Config.difficulty(difficulty)
	var pools: Dictionary = rules.beaconPools.duplicate(true)
	pools["4"] = pools["1"]
	var reduce := func(n: float) -> int: return maxi(1, int(n) - 2)
	return {"beaconPools": pools, "roamingInterval": 4.8, "chargingInterval": 3.9, "surgeChasers": 0,
		"roamingBatchSize": rules.roamingBatchSize.map(reduce),
		"chargingBatchSize": rules.chargingBatchSize.map(reduce), "guaranteedElite": false,
		"enemyMoveSpeedMultiplier": float(rules.enemyMoveSpeedMultiplier) * 0.75,
		"enemyDamageMultiplier": float(rules.enemyDamageMultiplier) * 0.55,
		"bossHealthMultiplier": float(rules.bossHealthMultiplier) * (0.88 if difficulty == Config.EASY else 2.1)}


func bind_objective(objective: Objective) -> void:
	_objective = objective
	for i in DISTRICTS.size():
		var station := objective.stations[i]
		station.display_name = Lang.t(DISTRICTS[i])
		_build_gate(station.position)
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
	return Lang.t(SUPPORT[pair[0]]) + " + " + Lang.t(SUPPORT[pair[1]]) if pair.size() == 2 else ""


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
		_labels[i].text = Lang.t("已切断") if station.lit else Lang.t(SUPPORT[i])
		if not friendly_labels.is_empty():
			var ally := friendly_labels[i]
			if station.lit:
				_labels[i].text = ally if not locked_in() else ""
			elif not locked_in():
				_labels[i].text += " → " + ally
		_labels[i].modulate = Color("#71ffd0") if station.lit else Color(COLORS[i]).lightened(0.0 if friendly_labels.is_empty() else 0.35)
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
	_floor.shader = FLOOR
	_landscape(Place.CITY, preload("res://game/world/landscapes/city.glb"),
		preload("res://game/world/landscapes/city.webp"), _floor)
	var gem := PrismMesh.new()
	gem.size = Vector3(0.32, 0.52, 0.32)
	_spark = MeshInstance3D.new()
	_spark.mesh = gem
	_spark.material_override = _glow(Color("#61ffb9"))
	_spark.hide()
	add_child(_spark)
	_smith_label.text = Lang.t("护甲工")
	_smith_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_smith_label.modulate = Color(COLORS[Battle.ARMOR])
	_smith_label.pixel_size = 0.005
	_smith_label.hide()
	add_child(_smith_label)


func _glow(tint: Color) -> StandardMaterial3D:
	var mat := _stone_material(tint)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func _build_gate(point: Vector3) -> void:
	var gate := point + Vector3.RIGHT * signf(point.x) * 1.6
	var label := Label3D.new()
	label.position = gate + Vector3.UP * 1.04
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 48
	label.pixel_size = 0.0056
	label.outline_size = 9
	_labels.append(label)
	add_child(label)
