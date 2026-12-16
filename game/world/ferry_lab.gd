extends Node3D
## Practice locks the first branch. Campaign keeps both available until the boss.
const Ferry = preload("res://game/world/ferry_arena.gd")
const Lamp = preload("res://game/world/lamp_objective.gd")
const Lang = preload("res://game/ui/language.gd")
const PAD := Vector3(-0.65, 0, Ferry.BRIDGE_Z)
var break_percent := 40
var campaign := false
const SPAWN_RULES := {
	"roamingInterval": 5.0, "chargingInterval": 3.8, "roamingBatchSize": [1, 1],
	"chargingBatchSize": [1, 2], "roamingChaserShare": 1.0, "guaranteedElite": false,
	"enemyDamageMultiplier": 0.45, "warningDurationMultiplier": 1.35,
	"rangedPreferredRangeMultiplier": 0.80,
	"trialCap": 18,
	"beaconPools": {"1": {"enemy_chaser": 1}, "2": {"enemy_chaser": 1}, "3": {"enemy_chaser": 1}}
}
var record := {"choice": "", "break_tick": -1, "lure_tick": -1, "terminal_tick": -1, "shots": 0}
var _ferry: Ferry
var _lamp: Lamp
var _combat: Node
var _pad := Node3D.new()
var _tick := 0


func configure(arena: Ferry, objective: Lamp, combat: Node, rules := {}) -> void:
	campaign = not rules.is_empty()
	if campaign:
		break_percent = rules.bonus
	_ferry = arena
	_lamp = objective
	_combat = combat
	arena.lure_point = PAD
	arena.bridge_shield.broken.connect(_on_break)
	objective.station_lit.connect(_choose)
	_build_pad()


func _choose(station: Lamp.LampStation) -> void:
	if campaign:
		if station == _lamp.stations[Ferry.TOWER]:
			_ferry.cancel_ford_patrol()
		if station == _lamp.stations[Ferry.BRIDGE]:
			record.choice = "bridge"
			_pad.visible = _ferry.bridge_shield.active and not _ferry.terminal_lit()
		if station == _lamp.stations[Ferry.TERMINAL]:
			_pad.hide()
		return
	if not record.choice.is_empty() or station == _lamp.stations[Ferry.TERMINAL]:
		return
	var bridge := station == _lamp.stations[Ferry.BRIDGE]
	record.choice = "bridge" if bridge else "tower"
	if not bridge:
		_ferry.cancel_ford_patrol()
	var other := _lamp.stations[Ferry.TOWER if bridge else Ferry.BRIDGE]
	other.locked = true
	other.update_display(_lamp.required_ticks())
	other.get_node("Name").text = Lang.t("本局未选")
	_pad.visible = bridge and _ferry.bridge_shield.active


func _on_break(point: Vector3) -> void:
	var terminal := _lamp.stations[Ferry.TERMINAL]
	if record.choice != "bridge" or record.lure_tick < 0 or record.break_tick >= 0 or terminal.lit:
		return
	record.break_tick = _tick
	var attacker := _ferry.bridge_charger
	if is_instance_valid(attacker):
		attacker.status.stun_ticks = maxi(attacker.status.stun_ticks, 2 * Engine.physics_ticks_per_second)
	_lamp.add_charge(terminal, roundi(_lamp.required_ticks() * break_percent / 100.0))
	_combat.show_combat_ring(point, 1.2, Color("#ffda76"), 0.65, Lang.t("末台 +%d%%") % break_percent)


func advance(run: Node) -> void:
	_tick = run.elapsed_ticks
	if is_instance_valid(_ferry.bridge_charger) and record.lure_tick < 0:
		record.lure_tick = _tick
	if _pad.visible:
		_pad.visible = _ferry.bridge_shield.active and record.lure_tick < 0
		_pad.get_node("Ring").scale = Vector3.ONE * (0.95 + 0.05 * sin(_tick * 0.13))
	if campaign:
		# The full ferry reserves the tower beam for the boss encounter.
		return
	var terminal := _lamp.stations[Ferry.TERMINAL]
	if _lamp.station == terminal and _lamp.charging and record.terminal_tick < 0:
		record.terminal_tick = _tick
	# Leaving the area or recalling cannot indefinitely restart the warning clock.
	if record.terminal_tick >= 0 and not terminal.lit and _ferry.bridge_open:
		_ferry.beam.advance(run, record.terminal_tick)
		record.shots = _ferry.beam.shots


func _warning() -> bool:
	var attacker := _ferry.bridge_charger
	return is_instance_valid(attacker) and attacker.phase in [Ferry.Charger.Phase.WARNING, Ferry.Charger.Phase.CHARGING]


func progress_text() -> String:
	if _lamp.charging or (not _lamp.carrying and _lamp.aligned and not _lamp.station.locked and not _lamp.station.lit):
		return "%s %d%%" % [_lamp.station.display_name, floori(100.0 * _lamp.charged_ticks / _lamp.required_ticks())]
	if record.choice.is_empty():
		return Lang.t("选一路点灯")
	var terminal := _lamp.stations[Ferry.TERMINAL]
	return "%s %d%%" % [terminal.display_name, floori(100.0 * terminal.charged_ticks / _lamp.required_ticks())]


func guide_target(player: Vector3) -> Vector3:
	if _ferry.beam.remaining > 0 or _warning():
		return Vector3.INF
	if not _lamp.carrying:
		if _lamp.aligned and not _lamp.station.lit and not _lamp.station.locked and not _lamp.charging:
			return _lamp.lamp.position
		return Vector3.INF
	if record.choice.is_empty():
		# Do not choose the route for the player at the fork.
		if player.x > -Ferry.RIVER_HALF_WIDTH:
			return Vector3(-Ferry.BANK_APPROACH, 0, Ferry.FORD_Z)
		return Vector3.INF
	if player.x < Ferry.RIVER_HALF_WIDTH:
		var lane := Ferry.BRIDGE_Z if _ferry.bridge_open else Ferry.FORD_Z
		if player.x < -Ferry.RIVER_HALF_WIDTH and absf(player.z - lane) > 0.48:
			return Vector3(-Ferry.BANK_APPROACH, 0, lane)
		if _pad.visible and player.x < PAD.x:
			return PAD
		return Vector3(Ferry.BANK_APPROACH, 0, lane)
	return _lamp.stations[Ferry.TERMINAL].position


func hint(player: Vector3, touch: bool) -> String:
	if _ferry.beam.remaining > 0:
		return Lang.t("橙线锁定 · 横移躲开")
	if _warning():
		return Lang.t("冲锋锁定 · 侧移躲红线")
	if not _lamp.carrying:
		if not _lamp.aligned or _lamp.station.locked or _lamp.station.lit:
			return Lang.t("点按「收灯」" if touch else "按空格收灯")
		if not _lamp.charging:
			return Lang.t("回到金圈续充 · 离阵保留充能进度")
		if _lamp.station == _lamp.stations[Ferry.BRIDGE]:
			return Lang.t("开桥可破板 · 末台有射线")
		if _lamp.station == _lamp.stations[Ferry.TOWER]:
			return Lang.t("撤塔走浅滩 · 末台无射线")
		return Lang.t("守阵 · 留意塔楼橙线" if _ferry.bridge_open else "塔楼已撤防 · 守住金圈")
	if _lamp.near_station and not _lamp.station.lit and not _lamp.station.locked:
		return Lang.t("点按「放灯」" if touch else "按空格放灯")
	if record.choice.is_empty():
		return Lang.t("上路开桥破板 · 下路撤塔避险")
	if player.x >= Ferry.RIVER_HALF_WIDTH:
		return Lang.t("前往对岸末台放灯")
	if _pad.visible:
		return Lang.t("踏入青圈引冲锋 · 末台 +%d%%") % break_percent
	if record.break_tick >= 0:
		return Lang.t("挡板已破 · 过桥去末台")
	return Lang.t("沿吊桥过河" if _ferry.bridge_open else "塔防已撤 · 沿浅滩过河")


func summary() -> String:
	if record.choice.is_empty():
		return Lang.t("尚未选路")
	if _ferry.tower_cleared:
		return Lang.t("塔下灯 · 撤防成功 · 无射线")
	var result := Lang.t("破板 +%d%%") % break_percent if record.break_tick >= 0 else Lang.t("未破板")
	return Lang.t("桥头灯 · %s · 射线 %d 次") % [result, record.shots]


func _build_pad() -> void:
	add_child(_pad)
	_pad.position = PAD + Vector3.UP * 0.10
	_pad.hide()
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	var mesh := TorusMesh.new()
	mesh.outer_radius = Ferry.LURE_RADIUS
	mesh.inner_radius = Ferry.LURE_RADIUS - 0.065
	mesh.rings = 32
	mesh.ring_segments = 6
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("#59fbea")
	mesh.material = mat
	ring.mesh = mesh
	_pad.add_child(ring)
	for index in 5:
		var dash := MeshInstance3D.new()
		var bar := BoxMesh.new()
		bar.size = Vector3(0.19, 0.025, 0.052)
		bar.material = mat
		dash.mesh = bar
		dash.position.x = 0.65 + 0.37 * index
		_pad.add_child(dash)
