extends Node3D
## The fork only counts real outgoing fragments, even after switching lamps.
const Mine = preload("res://game/world/mine_arena.gd")
const Lamp = preload("res://game/world/lamp_objective.gd")
const Bolt = preload("res://game/combat/configured_bolt.gd")
const Lang = preload("res://game/ui/language.gd")
const SPOTS := [Vector3(0, 0, -2.55), Vector3(0, 0, 2.55)]
const RADIUS := 0.62
const CYAN := Color("#63eaff")
const GOLD := Color("#ffcd54")

var record := {"paired": false, "hits": 0, "refractions": 0, "north_tick": -1, "south_tick": -1}
var _objective: Lamp
var _junction: Lamp.LampStation
var _progression: Node
var bonus_percent := 25
var campaign := false
var _combat: Node
var _fragments: Dictionary = {}
var _first_volley := -1
var _lit := [false, false]
var _stones: Array[Node3D] = []
var _colors: Array[StandardMaterial3D] = []
var _preview := MultiMeshInstance3D.new()


func configure(objective: Lamp, progression: Node, combat: Node, rules := {}) -> void:
	_objective = objective
	_combat = combat
	_progression = progression
	campaign = not rules.is_empty()
	_junction = objective.stations[Mine.JUNCTION] if campaign else objective.station
	if campaign:
		bonus_percent = roundi(rules.bonus * 0.5)
		hide()
	else:
		_junction.display_name = Lang.t("岔路灯")
		_junction.update_display(objective.required_ticks())
		progression.grant_upgrade(Mine.REFRACTION)
	combat.elemental.mine_lab = self
	objective.refracted.connect(func(point: Vector3):
		if Mine.is_junction_socket(point):
			record.refractions += 1)
	for point in SPOTS:
		_crystal(point)
	_build_preview()


func can_aim(origin: Vector3, reach: float) -> bool:
	var lamp := _objective.lamp.position
	return (not _junction.lit and _progression.upgrade_stacks.has(Mine.REFRACTION)
		and not _objective.carrying and record.hits < 2 and Mine.is_junction_socket(lamp)
		and not _objective.contains(origin) and origin.distance_squared_to(lamp) <= reach * reach)


func track(bolt: Bolt, socket: Vector3) -> void:
	if not _junction.lit and record.hits < 2 and Mine.is_junction_socket(socket):
		_fragments[bolt] = [Vector2(socket.x, socket.z), record.refractions]


func advance(tick: int, player: Vector3) -> void:
	if campaign:
		visible = not _junction.lit and _progression.upgrade_stacks.has(Mine.REFRACTION)
		if not visible:
			_fragments.clear()
			return
	var axis := _objective.lamp.position - player
	_preview.visible = (not _objective.carrying and record.hits < 2
		and Mine.is_junction_socket(_objective.lamp.position)
		and axis.length_squared() > 0.36 and axis.length_squared() <= Bolt.DEFAULT_REACH ** 2)
	if _preview.visible:
		_preview.position = _objective.lamp.position + Vector3.UP * 0.12
		_preview.rotation.y = atan2(axis.x, axis.z)
	for i in _stones.size():
		_stones[i].rotation.y = tick * 0.025
		_stones[i].position.y = 0.48 + 0.055 * sin(tick * 0.055 + i)
	if _fragments.is_empty():
		return
	# Combat moves bolts first, clipping their travel at walls and exhausted pierce.
	for bolt in _fragments.keys():
		if not is_instance_valid(bolt):
			_fragments.erase(bolt)
			continue
		var start: Vector2 = _fragments[bolt][0]
		var end := Vector2(bolt.position.x, bolt.position.z)
		for index in SPOTS.size():
			if _lit[index] or _junction.lit:
				continue
			var target := Vector2(SPOTS[index].x, SPOTS[index].z)
			if Geometry2D.get_closest_point_to_segment(target, start, end).distance_to(target) <= RADIUS:
				_light(index, tick, _fragments[bolt][1])
		if bolt.is_queued_for_deletion() or record.hits == 2:
			_fragments.erase(bolt)
		else:
			_fragments[bolt][0] = end


func _light(index: int, tick: int, volley := -1) -> void:
	if record.hits == 0:
		_first_volley = volley
	else:
		record.paired = volley > 0 and volley == _first_volley
	_lit[index] = true
	record.hits += 1
	if record.hits == 2:
		_preview.hide()
	record["north_tick" if index == 0 else "south_tick"] = tick
	_colors[index].albedo_color = GOLD
	_colors[index].emission = GOLD
	_stones[index].get_node("Label").hide()
	_combat.show_combat_ring(SPOTS[index], RADIUS, GOLD, 0.5, Lang.t("晶体 +%d%%") % bonus_percent)
	_objective.add_charge(_junction, roundi(_objective.required_ticks() * bonus_percent / 100.0))


func progress_text() -> String:
	var pct := floori(100.0 * _objective.charged_ticks / _objective.required_ticks())
	return Lang.t("岔路 %d%%  ·  晶体 %d/2") % [pct, record.hits]


func summary() -> String:
	return Lang.t("折射晶体 %d/2 · 折射 %d 次") % [record.hits, record.refractions]


func guide_target() -> Vector3:
	if _objective.carrying and not _objective.near_station:
		return Vector3.ZERO
	if _objective.aligned and not _objective.charging and record.hits == 2:
		return _objective.lamp.position
	return Vector3.INF


func hint(player: Vector3, touch: bool) -> String:
	if _objective.carrying:
		if not _objective.near_station:
			return Lang.t("到中央金圈放灯")
		return Lang.t("点按放灯 · 中央守阵可点亮" if touch else "空格放灯 · 中央守阵可点亮")
	var socket := _objective.lamp.position
	if not Mine.is_junction_socket(socket):
		return Lang.t("收灯后移至中央或青色灯位")
	if not _objective.aligned:
		var wing := 0 if socket.z < 0 else 1
		if _lit[wing]:
			return Lang.t("收灯回中央 · 继续充能")
		if _objective.contains(player):
			return Lang.t("沿竖轨退到圈外 · 折射点晶")
	elif record.hits == 2:
		return Lang.t("双晶已亮 · 守住金圈" if _objective.charging else "双晶已亮 · 回金圈续充")
	elif _objective.charging:
		return Lang.t("守阵或沿横轨出圈 · 每颗 +25%")
	if player.distance_to(socket) > Bolt.DEFAULT_REACH:
		return Lang.t("靠近灯圈外沿 · 超出射程")
	return Lang.t("沿直轨对准灯芯 · 等待霜针")


func _build_preview() -> void:
	# Four dashed sight lines share one draw call. They never decide hits.
	var dash := BoxMesh.new()
	dash.size = Vector3(0.038, 0.012, 0.16)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("#a5faff")
	dash.material = mat
	var lines := MultiMesh.new()
	lines.transform_format = MultiMesh.TRANSFORM_3D
	lines.mesh = dash
	lines.instance_count = 32
	for ray in 4:
		var rotation_basis := Basis(Vector3.UP, ray * PI * 0.5)
		for i in 8:
			var offset := rotation_basis.z * (0.62 + i * 0.34)
			lines.set_instance_transform(ray * 8 + i, Transform3D(rotation_basis, offset))
	_preview.multimesh = lines
	_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_preview.hide()
	add_child(_preview)


func _crystal(point: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = CYAN
	mat.emission_enabled = true
	mat.emission = CYAN
	mat.emission_energy_multiplier = 0.55
	_colors.append(mat)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = RADIUS - 0.055
	torus.outer_radius = RADIUS
	torus.rings = 32
	torus.ring_segments = 6
	ring.mesh = torus
	ring.material_override = mat
	ring.position = point + Vector3.UP * 0.09
	add_child(ring)
	var stone := Node3D.new()
	stone.position = point + Vector3.UP * 0.48
	add_child(stone)
	_stones.append(stone)
	for side in [-1, 1]:
		var tip := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.radial_segments = 5
		cone.top_radius = 0.0
		cone.bottom_radius = 0.22
		cone.height = 0.34
		tip.mesh = cone
		tip.material_override = mat
		tip.position.y = side * 0.17
		tip.rotation.x = PI if side < 0 else 0.0
		stone.add_child(tip)
	var label := Label3D.new()
	label.name = "Label"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 0.58
	label.text = "+%d%%" % bonus_percent
	label.modulate = CYAN
	label.font_size = 38
	label.pixel_size = 0.0075
	label.outline_size = 10
	stone.add_child(label)
