extends Node3D
## A high-ground rally is bound to the lantern placement that survived this flood.
const Salt = preload("res://game/world/salt_arena.gd")
const Lamp = preload("res://game/world/lamp_objective.gd")
const Lang = preload("res://game/ui/language.gd")
const CENTER := Vector3(1.1, 0, 0)
const RADIUS := 1.18
const HOLD := 1.5
var return_seconds := 4.0
var bonus := 25
var campaign := false
var _awarded := {}
const SPAWN_RULES := {
	"roamingBatchSize": [1, 1], "chargingBatchSize": [1, 2], "trialCap": 16,
	"roamingChaserShare": 1.0, "enemyDamageMultiplier": 0.3,
	"beaconPools": {"1": {"enemy_chaser": 1}, "2": {"enemy_chaser": 1}}
}
var record := {"holds": 0, "returns": 0, "extra_ticks": 0, "shells": 0, "wet_ticks": 0}
var _salt: Salt
var _lamp: Lamp
var _last_phase := Salt.Phase.IDLE
var _target: Lamp.LampStation
var _held := 0
var _deadline := -1
var _tick := 0
var _hz := Engine.physics_ticks_per_second
var _pad := Node3D.new()
var _label := Label3D.new()
var _paint := StandardMaterial3D.new()


func configure(arena: Salt, objective: Lamp, rules := {}) -> void:
	campaign = not rules.is_empty()
	bonus = int(rules.get("bonus", 25))
	return_seconds = float(rules.get("returnSeconds", 4.0))
	_salt = arena
	_lamp = objective
	objective.recalled.connect(func(_point: Vector3): _cancel())
	add_child(_pad)
	_pad.position = CENTER + Vector3.UP * 0.08
	_pad.hide()
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.outer_radius = RADIUS
	mesh.inner_radius = RADIUS - 0.085
	mesh.rings = 40
	mesh.ring_segments = 6
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = _paint
	ring.mesh = mesh
	_pad.add_child(ring)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.x = -2.15
	_label.font_size = 42
	_label.position.y = 0.14
	_label.pixel_size = 0.0058
	_label.outline_size = 8
	_pad.add_child(_label)


func _cancel() -> void:
	_held = 0
	_deadline = -1
	_target = null
	_pad.hide()


func _ready_to_return() -> bool:
	return _held >= ceili(HOLD * _hz)


func advance(run: Node) -> void:
	_tick = run.elapsed_ticks
	var pos: Vector3 = run._player.position
	if _salt.demonstration or run.boss_spawned or _lamp.lit:
		_cancel()
		return
	var phase := _salt.phase
	if phase != _last_phase:
		_last_phase = phase
		if phase == Salt.Phase.WARNING:
			_cancel()
			var lane := _lamp.stations[_salt.side if campaign else _salt.side - 1]
			if not lane.lit and (not campaign or lane == _lamp.station and _lamp.aligned) and run._director.enabled and run._director.get_child_count() < run._director.population_cap():
				run._director.add_enemy(Salt.Config.SHELL, lane.position + Vector3.LEFT * 3.9)
				record.shells += 1
		elif phase == Salt.Phase.FLOOD:
			if _lamp.aligned and _lamp.station.submerged and not _lamp.station.lit and _lamp.charged_ticks > 0 and not _awarded.has(_lamp.station):
				_target = _lamp.station
		elif phase == Salt.Phase.CALM:
			_pad.hide()
			if _ready_to_return():
				_deadline = _tick + roundi(return_seconds * _hz)
			else:
				_cancel()
	if phase == Salt.Phase.FLOOD and _salt.threatens(pos):
		record.wet_ticks += 1
	if _deadline >= 0:
		if _tick >= _deadline or _target.lit:
			_cancel()
		elif _lamp.charging and _lamp.station == _target:
			var before := _target.charged_ticks
			if campaign:
				_awarded[_target] = true
			_lamp.add_charge(_target, roundi(_lamp.required_ticks() * bonus / 100.0))
			var gained := _target.charged_ticks - before
			record.extra_ticks += gained
			record.returns += 1
			var text := Lang.t("返阵 +%d%%") % roundi(gained * 100.0 / _lamp.required_ticks())
			run.combat.show_combat_ring(pos, 1.2, Color("#8effdf"), 0.75, text)
			_cancel()
	if phase == Salt.Phase.FLOOD and _target != null and not _ready_to_return():
		_held = _held + 1 if pos.distance_squared_to(CENTER) <= RADIUS * RADIUS else 0
		if _ready_to_return():
			record.holds += 1
	_pad.visible = (_target != null and phase == Salt.Phase.FLOOD) or _incoming()
	if _pad.visible:
		_paint.albedo_color = Color("#ffdc70") if _ready_to_return() else Color("#55ffe1")
		_label.modulate = _paint.albedo_color
		_label.text = Lang.t("守住高地") if phase == Salt.Phase.WARNING else Lang.t("蓄潮 %d%%") % floori(100 * _held / (HOLD * _hz))


func _incoming() -> bool:
	return (_salt.phase == Salt.Phase.WARNING and _lamp.aligned and not _lamp.station.lit
		and _salt.threatens(_lamp.station.position) and not _awarded.has(_lamp.station))


func rally_active() -> bool:
	return not _salt.demonstration and (_target != null or _incoming())


func progress_text() -> String:
	if _salt.phase == Salt.Phase.IDLE:
		return Lang.t("任选南北灯")
	var station := _lamp.station
	return "%s %d%%" % [station.display_name, floori(100.0 * station.charged_ticks / _lamp.required_ticks())]


func _wait_on_bank() -> bool:
	if _lamp.carrying:
		return _lamp.lit_count == 1 and _salt.threatens(_lamp.station.position)
	return _lamp.aligned and _lamp.station.submerged and not _lamp.station.lit and _target == null


func guide_target(pos: Vector3) -> Vector3:
	if _salt.threatens(pos) or _incoming() or _wait_on_bank() or (_target != null and _target.submerged):
		return CENTER
	if _lamp.carrying:
		if _lamp.lit_count == 0 and absf(pos.z) < 0.65:
			return Vector3.INF
		if _lamp.lit_count == 0:
			var goal := _lamp.stations[0 if pos.z < 0 else 1].position
			return CENTER if _salt.threatens(goal) else goal
		return _lamp.station.position
	if _lamp.aligned and not _lamp.station.lit and not _lamp.charging:
		return _lamp.lamp.position
	return Vector3.INF


func hint(pos: Vector3, touch: bool) -> String:
	var secs := ceili(float(_salt.ticks_left) / _hz)
	if _salt.phase == Salt.Phase.FLOOD and _salt.threatens(pos):
		return Lang.t("水中受伤 · 快上中央盐堤")
	if _incoming():
		if pos.distance_squared_to(CENTER) <= RADIUS * RADIUS:
			return Lang.t("%d 秒涨潮 · 留在青圈") % secs
		return Lang.t("%d 秒涨潮 · 留灯去青圈") % secs
	if _salt.threatens(pos):
		return Lang.t("%d 秒涨潮 · 撤到中央") % secs
	if _wait_on_bank():
		return Lang.t("对岸涨潮 · 在高地等候")
	if _target != null and _target.submerged:
		if _ready_to_return():
			return Lang.t("%d 秒退潮 · 返阵可加 %d%%") % [secs, bonus]
		if _salt.ticks_left + _held < ceili(HOLD * _hz):
			return Lang.t("%d 秒退潮 · 随后返阵") % secs
		return Lang.t("守青圈 1.5 秒 · 引敌破壳")
	if _deadline >= 0:
		return Lang.t("%.1f 秒内回金圈 +%d%%") % [float(_deadline - _tick) / _hz, bonus]
	if not _lamp.carrying:
		if not _lamp.aligned or _lamp.station.lit:
			return Lang.t("点按「收灯」" if touch else "按空格收灯")
		if not _lamp.charging:
			return Lang.t("回到金圈续充 · 离阵保留充能进度")
		var side := Lang.t("北灯" if _salt.side == Salt.NORTH else "南灯")
		return Lang.t("守阵 · %s预警倒计时 %d 秒") % [side, secs] if _salt.phase == Salt.Phase.CALM else Lang.t("此岸安全 · 继续守阵")
	if _lamp.near_station:
		return Lang.t("点按「放灯」" if touch else "按空格放灯")
	return Lang.t("上北下南 · 点亮两灯" if _lamp.lit_count == 0 else "前往另一座灯台")


func summary() -> String:
	return Lang.t("守堤 %d 次 · 返阵 %d 次 · 涉水 %.1f 秒") % [record.holds, record.returns, float(record.wet_ticks) / _hz]
