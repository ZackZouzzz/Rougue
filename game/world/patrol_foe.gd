extends Node3D
## A role on a regular spawn. The host keeps its original collision, pathing and batch renderer.
const Lang = preload("res://game/ui/language.gd")
const Config = preload("res://game/content/combat_config.gd")
const Chaser = preload("res://game/world/chaser.gd")
const NAMES := {"crab":"抱灯蟹", "mirror":"镜面侍从", "smith":"拾骨匠"}
const TIPS := {"crab":"收灯破钳或绕背", "mirror":"银点是旧路，横切避开", "smith":"穿过金线拆甲"}
const COLORS := {"crab":Color("#a3fff5"), "mirror":Color("#cab1ff"), "smith":Color("#ffcf72")}
var kind := ""
var host: Chaser
var label := Label3D.new()
var _claws: Array[Node3D] = []
var _yaw := 0.0
var _close := 0
var _open_until := 0
var _track: Array[Vector3] = []
var _dots: Array[MeshInstance3D] = []
var _replaying := false
var _next := 0
var partner: Chaser
var _armed := false
var _beam: MeshInstance3D
var _hz := Engine.physics_ticks_per_second


func configure(actor: Chaser, role: String, rules: Dictionary) -> void:
	host = actor
	kind = role
	name = "PatrolFoe"
	host.add_child(self)
	host.move_speed *= float(rules.speed)
	host.max_health = roundi(host.max_health * float(rules.hp))
	host.health = host.max_health
	host.damage_source = StringName(role)
	host.rig.scale *= 1.14
	var color: Color = COLORS[kind]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.0052
	label.font_size = 38
	label.outline_size = 10
	label.modulate = color
	label.position.y = 1.16
	label.text = Lang.t(NAMES[kind])
	add_child(label)
	match role:
		"crab":
			host.claw_multiplier = rules.frontDamage
			for side in [-1, 1]:
				var claw := Node3D.new()
				add_child(claw)
				_claws.append(claw)
				_gem(claw, Vector3(0,0,-.08), Vector3(.34,.32,.36), Color("#155a63"))
				_gem(claw, Vector3(0,.034,.02), Vector3(.295,.30,.31), Color("#70d8c8"))
				_gem(claw, Vector3(0,.17,.04), Vector3(.103,.057,.12), Color("#fff9d4"))
				for tip in [-1, 1]:
					var tooth := _gem(claw, Vector3(tip*.083,0,.16), Vector3(.13,.21,.27), Color("#e6fff6"))
					tooth.rotation.y = tip * .27
				for leg in 3:
					var foot := _gem(self, Vector3(side*.32,.115,leg*.17-.23), Vector3(.39,.14,.12), Color("#38a59d"))
					foot.rotation.z = -side * .42
		"mirror":
			for side in [-1,1]:
				var wing := _gem(self, Vector3(.335*side,.5,-.04), Vector3(.22,.7,.25), Color("#5d399c"))
				wing.rotation.z = -side * .43
				var shard := _gem(self, Vector3(.36*side,.55,.013), Vector3(.148,.64,.19), color)
				shard.rotation.z = wing.rotation.z
				var edge := _gem(self, Vector3(.47*side,.39,.01), Vector3(.08,.47,.12), Color("#93dcff"))
				edge.rotation.z = -side * .91
			for i in 12:
				var dot := _shape(self, Vector3.ZERO, Vector3(.10,.025,.10), Color("#d4eaff"))
				dot.top_level = true
				dot.hide()
				_dots.append(dot)
		"smith":
			for side in [-1,1]:
				var brace := _gem(self, Vector3(.318*side,.42,0), Vector3(.325,.42,.49), Color("#853b1a"))
				brace.rotation.z = side*.34
				_gem(self, Vector3(.34*side,.54,0), Vector3(.287,.27,.39), Color("#ffad3f"))
				_gem(self, Vector3(.37*side,.59,.091), Vector3(.125,.18,.16), Color("#fff6c1"))
			_beam = _shape(self, Vector3.ZERO, Vector3.ONE, color)
			_beam.top_level = true
			_beam.hide()


func _gem(parent: Node3D, at: Vector3, dimensions: Vector3, color: Color) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radius = .5
	shape.height = 1.0
	shape.radial_segments = 6
	shape.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = .34
	mat.roughness = .6
	shape.material = mat
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.scale = dimensions
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.position = at
	parent.add_child(part)
	return part


func _shape(parent: Node3D, at: Vector3, dimensions: Vector3, tint: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = tint
	mesh.material = mat
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.position = at
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item


static func clear_path(actor: Chaser, point: Vector3) -> bool:
	var raised := Vector3.UP * 0.22
	var ray := PhysicsRayQueryParameters3D.create(actor.position + raised, point + raised, 1 | 8)
	return actor.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func release(tick: int) -> void:
	_close = 0
	_open_until = tick + 2 * _hz
	host.shell_front = Vector3.ZERO


func advance(run, routes: Dictionary, enemies: Array[Node]) -> void:
	var tick: int = run.elapsed_ticks
	var pos: Vector3 = run._player.position
	match kind:
		"crab":
			var raised: bool = not run.objective.carrying and tick >= _open_until
			_close = mini(_hz, _close + 1) if raised else 0
			var facing := host.rotation.y
			if raised:
				var dir := host.position.direction_to(run.objective.lamp.position)
				facing = rotate_toward(_yaw, atan2(dir.x, dir.z), 1.9 / _hz)
			_yaw = facing
			global_rotation.y = facing
			host.shell_target = run._player
			host.shell_front = global_basis.z if _close == _hz else Vector3.ZERO
			for i in 2:
				var side := 2 * i - 1
				var fraction := float(_close) / _hz
				_claws[i].position = Vector3(side*(.4-.23*fraction), .25+.2*fraction, .24+.18*fraction)
				_claws[i].rotation.y = -side * .7 * fraction
		"mirror":
			if not _replaying and tick >= _next:
				_next = tick + roundi(0.25 * _hz)
				var dot := _dots[_track.size()]
				dot.global_position = pos + Vector3.UP * 0.08
				dot.show()
				_track.append(pos)
				_replaying = _track.size() == _dots.size()
				if _replaying:
					_next = tick + 5 * _hz
			if _replaying:
				if tick >= _next:
					_clear_trail()
				elif host.position.distance_squared_to(_track[0]) < 0.23:
					_dots[_dots.size() - _track.size()].hide()
					_track.pop_front()
					if _track.is_empty():
						_clear_trail()
				elif clear_path(host, _track[0]):
					routes[host.entity_id] = _track[0]
		"smith":
			_link(run, enemies, tick, pos)


func _clear_trail() -> void:
	_track.clear()
	_replaying = false
	for dot in _dots:
		dot.hide()


func _link(run, enemies: Array[Node], tick: int, pos: Vector3) -> void:
	if not is_instance_valid(partner):
		_beam.hide()
		if tick < _next:
			return
		_next = tick + _hz
		var distance := 4.0 * 4.0
		for other: Chaser in enemies:
			if other == host or other.config_id != Config.CHASER or other.health <= 0 or other.armor_source != null:
				continue
			var gap := host.position.distance_squared_to(other.position)
			if gap < distance and not other.has_node("PatrolFoe") and clear_path(host, other.position):
				distance = gap
				partner = other
		if not is_instance_valid(partner):
			return
		_armed = false
		_next = tick + roundi(1.5 * _hz)
	var a := host.position
	var b := partner.position
	if partner.health == 0 or a.distance_squared_to(b) > 25.0 or not clear_path(host, b):
		unlink()
		_next = tick + _hz
		return
	var near := Geometry3D.get_closest_point_to_segment(pos, a, b) if a != b else a
	if pos.distance_squared_to(near) < 0.52 * 0.52:
		unlink()
		_next = tick + 4 * _hz
		run.combat.show_combat_ring(near, .6, COLORS.smith, .35, Lang.t("拆甲"))
		return
	if tick >= _next:
		if _armed:
			unlink()
			_next = tick + 2 * _hz
			return
		partner.armor_source = host
		_armed = true
		_next = tick + 4 * _hz
	var width := .073 if _armed else .03
	_beam.visible = true
	_beam.global_position = (a+b)*.5 + Vector3.UP*.38
	_beam.rotation.y = atan2(b.x-a.x,b.z-a.z)
	_beam.scale = Vector3(width,width,maxf(.01,a.distance_to(b)))


func unlink() -> void:
	if is_instance_valid(partner) and partner.armor_source == host:
		partner.armor_source = null
	partner = null
	if _beam:
		_beam.hide()
