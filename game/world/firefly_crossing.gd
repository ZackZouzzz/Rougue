extends Node3D
## A light carried across each half of the bridge. Only the battle clock advances it.
const Lamp = preload("res://game/world/lamp_objective.gd")
const Lang = preload("res://game/ui/language.gd")
const RADIUS := 0.73
const WINDOW := 6
const JADE := Color("#89ffe6")
const HONEY := Color("#ffda79")
var record := {"deliveries": 0, "expired": 0, "legs": [false, false]}
var points: Array[Vector3] = []
var stage := 0
var step := 0
var deadline := 0
var _lamp: Lamp
var _bonus := 0
var _tick := 0
var _flash_end := 0
var _must_exit := false
var _hz := Engine.physics_ticks_per_second
var _ring := MeshInstance3D.new()
var _swarm := Node3D.new()
var _trail := Node3D.new()


func guiding(player: Vector3) -> bool:
	return visible and _lamp.carrying and (step > 0 or player.x < target().x)


func configure(lamp: Lamp, seed_value: int, bonus: int) -> void:
	_lamp = lamp
	_bonus = bonus
	var sign_z := 1.0 if seed_value & 1 else -1.0
	points = [Vector3(-5.9, 0, 1.4 * sign_z), Vector3(-2.45, 0, -0.91 * sign_z),
		Vector3(3.0, 0, -0.91 * sign_z), Vector3(6.45, 0, 1.48 * sign_z)]
	var mesh := TorusMesh.new()
	mesh.outer_radius = RADIUS
	mesh.inner_radius = RADIUS - 0.045
	mesh.rings = 36
	mesh.ring_segments = 5
	mesh.material = _material(JADE)
	_ring.mesh = mesh
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	for group in [_swarm, _trail]:
		add_child(group)
		var bead := SphereMesh.new()
		bead.radius = 0.066
		bead.height = 0.164
		bead.radial_segments = 6
		bead.rings = 3
		bead.material = _material(JADE if group == _swarm else HONEY)
		for n in 7:
			var mote := MeshInstance3D.new()
			mote.mesh = bead
			mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			group.add_child(mote)
	hide()


func _material(tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = tint
	return mat


func target() -> Vector3:
	if stage < 1 or stage > 2:
		return Vector3.INF
	return points[(stage - 1) * 2 + step] if step < 2 else _lamp.stations[stage].position


func advance(player: Vector3, tick: int, combat: Node) -> void:
	_tick = tick
	if stage != _lamp.lit_count:
		stage = _lamp.lit_count
		step = 0
		_flash_end = 0
		_must_exit = false
	if stage < 1 or stage > 2 or record.legs[stage - 1]:
		hide()
		return
	if step and tick >= deadline:
		record.expired += 1
		step = 0
		_flash_end = tick + _hz
		_must_exit = player.distance_squared_to(target()) <= RADIUS * RADIUS
	if _must_exit and player.distance_squared_to(target()) > RADIUS * RADIUS:
		_must_exit = false
	var destination := _lamp.stations[stage]
	if _lamp.carrying and not _must_exit and step < 2 and player.distance_squared_to(target()) <= RADIUS * RADIUS:
		if step == 0:
			deadline = tick + WINDOW * _hz
			_flash_end = 0
		combat.show_combat_ring(target(), RADIUS, JADE, 0.35, "%d/2" % (step + 1))
		step += 1
	if step == 2 and _lamp.charging and _lamp.station == destination:
		record.legs[stage - 1] = true
		record.deliveries += 1
		var before := destination.charged_ticks
		_lamp.add_charge(destination, roundi(_lamp.required_ticks() * _bonus / 100.0))
		var gain := roundi((destination.charged_ticks - before) * 100.0 / _lamp.required_ticks())
		combat.show_combat_ring(destination.position, 1.35, HONEY, 1.1, Lang.t("引萤 +%d%%") % gain)
		hide()
		return
	visible = _lamp.carrying or step > 0
	if not visible:
		return
	_ring.visible = step < 2
	_swarm.visible = step < 2
	_trail.visible = step > 0
	if step < 2:
		_ring.position = target() + Vector3.UP * 0.09
		_swarm.position = target()
		_flutter(_swarm, 0.52)
	if step:
		_trail.position = player + Vector3.UP * 0.49
		_flutter(_trail, 0.46)


func _flutter(group: Node3D, radius: float) -> void:
	var t := float(_tick) / _hz
	for i in group.get_child_count():
		var a := TAU * i / group.get_child_count() + t * 1.65 + 0.18 * sin(t * 3.0 + i)
		group.get_child(i).position = Vector3(radius * cos(a), 0.44 + 0.23 * sin(3 * a), radius * sin(a))


func hint() -> String:
	if _must_exit:
		return Lang.t("萤火散去 · 离圈再入")
	if _tick < _flash_end:
		return Lang.t("萤火散去 · 可重新引萤")
	if step == 0:
		return Lang.t("持灯穿两青圈 · 引萤 +%d%%") % _bonus
	var seconds := ceilf(10.0 * (deadline - _tick) / _hz) * 0.1
	if not _lamp.carrying:
		return Lang.t("收灯继续引萤 · %.1f 秒") % seconds
	if step == 1:
		return Lang.t("引萤 1/2 · 穿青圈 %.1f 秒") % seconds
	return Lang.t("引萤 2/2 · 灯台放灯 %.1f 秒") % seconds
