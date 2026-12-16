extends Node3D
## Each lit district replaces its hostile support with a reusable floor sigil.
const City = preload("res://game/world/city_arena.gd")
const Lamp = preload("res://game/world/lamp_objective.gd")
const Lang = preload("res://game/ui/language.gd")
const Battle = City.Battle
const BOONS := ["停时", "雷击", "护身", "补给"]
const DESCRIPTIONS := ["停时 2 秒", "雷击 60", "护身 3 秒", "补给 +15"]
const RADIUS := 0.86
var recharge := 10
const SPAWN_RULES := {
	"bossHealthMultiplier": 0.80, "enemyDamageMultiplier": 0.36,
	"roamingBatchSize": [1, 1], "chargingBatchSize": [1, 2], "roamingChaserShare": 1.0,
	"beaconPools": {"1": {"enemy_chaser": 1}, "2": {"enemy_chaser": 1},
		"3": {"enemy_chaser": 1}, "4": {"enemy_chaser": 1}}
}
var record := {"allies": [], "uses": [0, 0, 0, 0], "start": -1}
var centers: Array[Vector3] = []
var ready_at := [0, 0, 0, 0]
var stasis_end := 0
var _inside := [false, false, false, false]
var _city: City
var _obj: Lamp
var _labels: Dictionary[int, Label3D] = {}
var _materials: Dictionary[int, StandardMaterial3D] = {}
var _tick := 0
var _hz := Engine.physics_ticks_per_second


func configure(city: City, objective: Lamp, rules := {}) -> void:
	recharge = int(rules.get("sigilCooldown", 10))
	_city = city
	_obj = objective
	for i in BOONS.size():
		city.friendly_labels.append(Lang.t(BOONS[i]))
		centers.append(objective.stations[i].position.normalized() * 3.55)
	objective.station_lit.connect(func(station): record.allies.append(objective.stations.find(station)))


func advance(run: Node) -> void:
	_tick = run.elapsed_ticks
	if not run.boss_spawned:
		_city.advance(run)
		return
	if record.start < 0:
		record.start = _tick
		for i: int in record.allies:
			_build_sigil(i)
	if not is_instance_valid(run.boss) or run.boss.health <= 0:
		return
	for i: int in record.allies:
		var near: bool = run._player.position.distance_squared_to(centers[i]) <= RADIUS * RADIUS
		if near and not _inside[i] and _tick >= ready_at[i] and run.health.current_health > 0:
			if _activate(i, run):
				ready_at[i] = _tick + recharge * _hz
				record.uses[i] += 1
		_inside[i] = near
		_refresh(i)
	# Stop the attack clock as well as movement. Resume the same telegraph after stasis.
	if _tick >= stasis_end:
		_city.advance(run)


func _activate(i: int, run: Node) -> bool:
	match i:
		Battle.BELL:
			stasis_end = _tick + 2 * _hz
			run.boss.status.stun_ticks = maxi(run.boss.status.stun_ticks, 2 * _hz + 1)
			run.combat.show_combat_ring(run.boss.position, 1.3, Color(City.COLORS[i]), 2.0, Lang.t(BOONS[i]))
		Battle.BEAM:
			run.combat.strike_from_tower(run.boss, centers[i], 60)
		Battle.ARMOR:
			run.health.protection_ticks = maxi(run.health.protection_ticks, 3 * _hz)
		Battle.RECRUITS:
			if run.health.current_health == run.health.max_health:
				return false
			run.health.restore_health(15)
	run.combat.show_combat_ring(centers[i], 1.1, Color(City.COLORS[i]), 0.65, Lang.t(DESCRIPTIONS[i]))
	return true


func _build_sigil(i: int) -> void:
	var pad := Node3D.new()
	pad.position = centers[i] + Vector3.UP * 0.07
	add_child(pad)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_materials[i] = mat
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.outer_radius = RADIUS
	mesh.inner_radius = RADIUS - 0.065
	mesh.rings = 40
	mesh.ring_segments = 6
	mesh.material = mat
	ring.mesh = mesh
	pad.add_child(ring)
	var gem := BoxMesh.new()
	gem.size = Vector3(0.16, 0.035, 0.16)
	gem.material = mat
	for n in 4:
		var pip := MeshInstance3D.new()
		pip.mesh = gem
		pip.rotation.y = PI / 4
		pip.position = Vector3.RIGHT.rotated(Vector3.UP, n * PI / 2) * (RADIUS - 0.04)
		pad.add_child(pip)
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 0.1
	label.pixel_size = 0.0059
	label.font_size = 40
	label.outline_size = 10
	_labels[i] = label
	pad.add_child(label)


func _refresh(i: int) -> void:
	var remaining := ceili(float(ready_at[i] - _tick) / _hz)
	var color := Color(City.COLORS[i]) if remaining <= 0 else Color("#737d8b")
	_materials[i].albedo_color = color
	_labels[i].modulate = color.lightened(0.3)
	_labels[i].text = ("%ds" % remaining if remaining > 0 else
		(Lang.t("离圈再入") if _inside[i] else Lang.t(BOONS[i])))


func ally_pair() -> String:
	var names := PackedStringArray()
	for i: int in record.allies:
		names.append(Lang.t(BOONS[i]))
	return " + ".join(names)


func progress_text(pos: Vector3) -> String:
	if _city.locked_in():
		return Lang.t("敌方 %s") % _city.pair_text(_city.remaining)
	var preview := _city.preview()
	if not preview.is_empty():
		return Lang.t("敌方 %s") % _city.pair_text(preview)
	if not _obj.carrying and _obj.aligned:
		return "%s %d%%" % [_obj.station.display_name, floori(100.0 * _obj.charged_ticks / _obj.required_ticks())]
	for i in _obj.stations.size():
		var station := _obj.stations[i]
		if not station.lit and pos.distance_to(station.position) < 2.1:
			return "%s → %s" % [Lang.t(City.SUPPORT[i]), Lang.t(BOONS[i])]
	return Lang.t("四区选二" if _obj.lit_count == 0 else "再点亮一区")


func hint(pos: Vector3, touch: bool, danger: String) -> String:
	if _tick < stasis_end:
		return Lang.t("停时 %.1f 秒") % (float(stasis_end - _tick) / _hz)
	if _city.locked_in() and _city.battle.interrupted:
		return Lang.t("射线命中 · 司灯官被打断")
	if not danger.is_empty():
		return danger
	if _city.locked_in():
		return Lang.t("踏入亮圈借力 · 离圈后可再用")
	var recall := Lang.t("点按「收灯」" if touch else "按空格收灯")
	if not _obj.carrying:
		if not _obj.aligned or _obj.station.lit:
			return recall
		if not _obj.charging:
			return Lang.t("回到金圈续充 · 离阵保留充能进度")
		var chosen := _obj.stations.find(_obj.station)
		return Lang.t(DESCRIPTIONS[chosen]) if _obj.lit_count == 0 else "%d%% · %s%s" % [
			floori(100.0 * _obj.charged_ticks / _obj.required_ticks()), recall, Lang.t("可改选")]
	if _obj.near_station:
		var place := Lang.t("点按「放灯」" if touch else "按空格放灯")
		if _obj.lit_count == 0:
			return place
		var left: Array[int] = _city.remaining.duplicate()
		left.erase(_obj.stations.find(_obj.station))
		return place + " · " + Lang.t("敌方 %s") % _city.pair_text(left)
	for i in _obj.stations.size():
		var station := _obj.stations[i]
		if not station.lit and pos.distance_to(station.position) < 2.1:
			if _obj.lit_count == 1:
				var pair: Array[int] = _city.remaining.duplicate()
				pair.erase(i)
				return Lang.t("决战预览 · ") + _city.pair_text(pair)
			return Lang.t(DESCRIPTIONS[i])
	return Lang.t("点灯后 · 敌方招式变为我方阵法")


func details() -> String:
	if _city.locked_in():
		return Lang.t("我方 %s") % ally_pair() + "\n" + Lang.t("阵法冷却 %d 秒 · 离圈后再踩") % recharge
	var rows := PackedStringArray()
	for i in BOONS.size():
		var mark := "✓" if _obj.stations[i].lit else Lang.t(City.SUPPORT[i]) + " → "
		rows.append(City.DIRECTIONS[i] + Lang.t(City.DISTRICTS[i]) + "  " + mark + Lang.t(DESCRIPTIONS[i]))
	return "\n".join(rows)


func summary() -> String:
	if not _city.locked_in():
		return Lang.t("点亮 %d / 2") % _obj.lit_count
	var count := 0
	for value: int in record.uses:
		count += value
	return "\n".join([Lang.t("我方 %s") % ally_pair(), Lang.t("敌方 %s") % _city.pair_text(_city.remaining),
		Lang.t("踩阵 %d 次 · 决战 %.1f 秒") % [count, float(_tick - record.start) / _hz]])
