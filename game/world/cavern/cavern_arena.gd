extends "res://game/world/graybox_arena.gd"

const Models = preload("res://game/world/cavern/cave_models.gd")
const Objective = preload("res://game/world/lamp_objective.gd")
const STONE = preload("res://game/world/cavern/stone.gdshader")
const CURRENT = preload("res://game/world/cavern/current.gdshader")
const MOTES = preload("res://game/world/cavern/motes.gdshader")
const HALF_BRIDGE := Vector2(4.55, 1.72)
const BOSS_SPAWN := Vector3(9.8, 0, -1.65)
const MASK := Vector3(9.8, 1.26, -3.98)
const NAMES := ["萤溪岩窟", "熔炉古桥", "沉眠祭坛"]
const AMBER := Color("#ffb64e")
const MAGMA := Color("#ff5314")
const STREAM := Color("#44d9ff")
var _objective: Objective
var _eyes: Node3D
var _lamps: Array[OmniLight3D] = []
var _altar_floor: ShaderMaterial
var _insects: MultiMeshInstance3D
var _last_count := -1


func _ready() -> void:
	var decor := Models.new()
	_build_islands(decor)
	_build_stream(decor)
	_build_furnace(decor)
	_build_shrine(decor)
	decor.bake(self)
	_build_particles(decor.rng)


func _wall(center: Vector3, size: Vector3) -> void:
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.position = center
	add_child(collision)


func _surface(center: Vector3, size: Vector2, shader: Shader, vertical := false) -> ShaderMaterial:
	var mesh := PlaneMesh.new()
	mesh.size = size
	if vertical:
		mesh.orientation = PlaneMesh.FACE_Z
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var instance := MeshInstance3D.new()
	instance.position = center
	instance.mesh = mesh
	instance.material_override = mat
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return mat


func _build_islands(decor: Models) -> void:
	var width := half_size.x - HALF_BRIDGE.x
	for side in [-1.0, 1.0]:
		var x: float = side * (half_size.x - width * 0.5)
		var mat := _surface(Vector3(x, 0, 0), Vector2(width, half_size.y * 2.0), STONE)
		if side > 0:
			_altar_floor = mat
		decor.shape(decor.block, Vector3(x, -0.72, 0), Vector3(width, 1.42, half_size.y * 2.0), Color("#2c2738"))
		_wall(Vector3(side * (half_size.x + 0.25), 0, 0), Vector3(0.5, 1, half_size.y * 2.0))
		_wall(Vector3(0, 0, side * (half_size.y + 0.25)), Vector3(half_size.x * 2.0, 1, 0.5))
		_wall(Vector3(0, 0, side * (HALF_BRIDGE.y + 1.0)), Vector3(HALF_BRIDGE.x * 2.0, 1, 2))
	var deck := _surface(Vector3.ZERO, HALF_BRIDGE * 2, STONE)
	deck.set_shader_parameter("bridge", true)
	decor.bridge(HALF_BRIDGE.x * 2.0, HALF_BRIDGE.y * 2.0)


func _flow(point: Vector3, size: Vector2, hot: bool, falls := false) -> void:
	var mat := _surface(point, size, CURRENT, falls)
	mat.set_shader_parameter("molten", hot)
	mat.set_shader_parameter("waterfall", falls)


func _build_stream(decor: Models) -> void:
	var rng := decor.rng
	for side in [-1.0, 1.0]:
		var x: float = side * 13.05
		_flow(Vector3(x, -0.37, 0), Vector2(13.4, 15), false)
		for i in 43:
			var z := rng.randf_range(-5.6, 5.9)
			var bank := 16.2 + 0.25 * sin(z * 2.6) + rng.randf_range(0.0, 1.9)
			decor.basalt(Vector3(bank * side, -0.6, z), rng.randf_range(0.6, 1.46), rng.randf_range(0.35, 2.38), true)
		for i in 100:
			var u := rng.randf_range(5.0, 17.5)
			var z := 5.27 + 0.36 * sin(u * 1.5) + rng.randf_range(-0.1, 1.0)
			decor.basalt(Vector3(u * side, -0.69, z), rng.randf_range(0.4, 1.16), rng.randf_range(0.21, 1.03), true)
		for i in 39:
			var u := 4.73 + i * 0.27
			for sign_z in [-1.0, 1.0]:
				var edge := Vector3(u * side, -0.6, sign_z * (3.43 + rng.randf_range(-0.02, 0.21)))
				decor.basalt(edge, rng.randf_range(0.31, 0.69), rng.randf_range(0.32, 0.72), u > 6.5)
			if i % 4==0 and rng.randf() < 0.65:
				decor.fern(Vector3(u * side, 0, 3.36), rng.randf_range(0.21, 0.49))
		for i in 24:
			decor.basalt(Vector3(15.16 * side, -0.56, -3.3 + i * 0.285), 0.57, rng.randf_range(0.39, 0.94), true)
		for i in 95:
			var edge_x: float = side * rng.randf_range(4.8, 14.98)
			var edge_z := rng.randf_range(3.0, 3.48) * (-1 if i % 2 else 1)
			var radius := rng.randf_range(0.045, 0.36)
			var size := Vector3(radius * 1.3, radius * 0.59, radius)
			decor.shape(decor.rock, Vector3(edge_x, 0.0, edge_z), size, Color("#446361"))
	# The spring flows over two shelves above the west bank.
	for i in 4:
		var x := -12.28 + i * 0.3
		var height := 2.65 - absf(i - 1.5) * 0.44
		_flow(Vector3(x, height * 0.5 - 0.31, -4.4 + 0.2 * sin(i)), Vector2(0.35, height), false, true)
	_light(Vector3(-11.85, 0.57, -3.45), STREAM, 3.9, 2.1)
	_light(Vector3(-11.7, 0.64, 3.8), STREAM, 3.2, 1.5)
	_light(Vector3(11.9, 0.64, 3.85), STREAM, 3.4, 1.6)


func _build_furnace(decor: Models) -> void:
	var rng := decor.rng
	_flow(Vector3(0, -1.13, 0), Vector2(13.1, 16), true)
	for i in 80:
		var x := -19.0 + i * 0.48
		var green := x < -6.9
		var height := rng.randf_range(2.2, 4.7)
		decor.basalt(Vector3(x, -1.25, -5.45 - rng.randf() * 0.35), rng.randf_range(1.1, 2.05), height, green)
		if absf(x) < 4.5:
			decor.basalt(Vector3(x, -1.45, -4.6), rng.randf_range(0.5, 1.03), rng.randf_range(0.72, 1.5), false)
		if green and i % 2==0:
			var root := Vector3(x, 3.7, -4.07)
			for j in rng.randi_range(4, 8):
				var end := root + Vector3(rng.randf_range(-0.17, 0.17), -0.39, 0.035)
				decor.rod(root, end, 0.058, Color("#654d34"))
				decor.fern(end, 0.19)
				root = end
	decor.wheel(Vector3(-2.7, 0.45, -3.79), 1.48)
	for side in [-1.0, 1.0]:
		for i in 16:
			var depth := 1.89 + i * 0.22
			var pos := Vector3(side * 4.61, -1.46, depth)
			for z in [-depth, depth]:
				pos.z = z
				decor.basalt(pos, rng.randf_range(0.35, 0.86), rng.randf_range(0.96, 1.56), false)
	for x in [-5.85, -0.41, 3.47, 6.72, 12.9]:
		var z := -3.97 if absf(x) > HALF_BRIDGE.x else -4.21
		_flow(Vector3(x, 1.5, z), Vector2(0.56, 5.65), true, true)
		_flow(Vector3(x + 0.4, 1.5, z + 0.08), Vector2(0.14, 5.65), true, true)
		for edge in [-0.5, 0.67]:
			decor.basalt(Vector3(x + edge, -1.25, z), 0.68, 2.65 + 0.66 * sin(x + edge), false)
		_light(Vector3(x, 0.48, z + 0.88), MAGMA, 3.3, 2.4)
	for side in [-1.0, 1.0]:
		_light(Vector3(side * 2.55, 0.43, 2.13), MAGMA, 3.0, 1.7)
		for i in 36:
			var x: float = side * rng.randf_range(4.78, 6.58)
			var z := rng.randf_range(3.55, 5.89)
			var top := rng.randf_range(-0.34, 0.26)
			decor.basalt(Vector3(x, -1.4, z), rng.randf_range(0.35, 0.98), top + 1.4, false)
			if i % 4 == 0:
				decor.rod(Vector3(x, top, z), Vector3(x + 0.19, top + rng.randf_range(0.35, 0.91), z), 0.125, Color("#ff692e"), true, true)


func _build_shrine(decor: Models) -> void:
	for i in 13:
		var x := MASK.x + (i - 6) * 0.4
		var height := 2.0 + decor.rng.randf_range(-0.26, 0.72)
		decor.basalt(Vector3(x, -0.87, -4.46), 0.68, height, false)
	# A plinth behind the jaw joins the face to the cavern wall.
	decor.shape(decor.block, Vector3(MASK.x, 0.25, -3.69), Vector3(2.84, 1.36, 0.64), Color("#463d53"))
	decor.guardian(MASK)
	_eyes = Node3D.new()
	add_child(_eyes)
	var lights := Models.new()
	for side in [-1.0, 1.0]:
		var eye := MASK + Vector3(side * 0.62, 0.18, 0.91)
		lights.shape(lights.rock, eye, Vector3(0.64, 0.12, 0.15), Color("#ffdd67"), Vector3(0, 0, side * 0.14), true)
		_light(eye + Vector3.BACK * 0.27, MAGMA, 1.6, 3.2, _eyes)
		var flare := _particles(PackedVector3Array([eye + Vector3.BACK * 0.12]), Color(1, 0.28, 0.025, 0.92), 2.4, 0, 0, 0.65)
		flare.reparent(_eyes, false)
	lights.bake(_eyes)
	_eyes.hide()
	_light(Vector3(9.8, 2.5, -1.34), Color("#9d84ff"), 5.4, 0.94)


func _light(at: Vector3, tint: Color, radius: float, energy: float, parent: Node3D = self) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = tint
	light.light_energy = energy * 0.68
	light.omni_range = radius
	light.omni_attenuation = 1.5
	parent.add_child(light)
	return light


func _build_particles(rng: RandomNumberGenerator) -> void:
	var flies := PackedVector3Array()
	var sparks := PackedVector3Array()
	var steam := PackedVector3Array()
	for i in 170:
		var x := rng.randf_range(6.8, 16.5) * (-1.0 if i % 3 else 1.0)
		var z := rng.randf_range(3.02, 4.95) * (-1 if i % 2 else 1)
		flies.append(Vector3(x, rng.randf_range(0.23, 1.28), z))
	for i in 90:
		sparks.append(Vector3(rng.randf_range(-4.5, 4.5), -0.83, rng.randf_range(2.22, 5.5) * (-1 if i % 2 else 1)))
	for i in 22:
		steam.append(Vector3(rng.randf_range(-12.48, -11.24), -0.25, rng.randf_range(-4.6, -3.72)))
		steam.append(Vector3(rng.randf_range(-6.9, -6.4), -0.22, rng.randf_range(3.6, 4.92)))
	_insects = _particles(flies, Color("#c3ff37"), 0.32, 0.24, 0.0, 1.0)
	_particles(sparks, Color("#ff6815"), 0.18, 0.24, 2.6, 0.75)
	_particles(steam, Color(0.53, 0.83, 0.97, 0.28), 1.56, 0.33, 1.48, 0.0)
	var glow := PackedVector3Array()
	for x in [-5.85, -0.41, 3.47, 6.72, 12.9]:
		glow.append(Vector3(x, 0.12, -3.64))
		glow.append(Vector3(x, 1.24, -3.71))
	_particles(glow, Color(1.0, 0.21, 0.032, 0.41), 3.6, 0.0, 0.0, 0.0)


func _particles(points: PackedVector3Array, color: Color, size: float, drift: float, rise: float, core: float) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = QuadMesh.new()
	batch.instance_count = points.size()
	for i in points.size():
		var scale_factor := size * (0.7 + 0.3 * sin(i * 71.5))
		batch.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * scale_factor), points[i]))
	var material := ShaderMaterial.new()
	material.shader = MOTES
	material.set_shader_parameter("tint", color)
	material.set_shader_parameter("drift", drift)
	material.set_shader_parameter("rise", rise)
	material.set_shader_parameter("core", core)
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	instance.material_override = material
	instance.extra_cull_margin = drift + rise
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func bind_objective(objective: Objective) -> void:
	_objective = objective
	_light(Vector3(0, 0.52, 0), AMBER, 2.37, 2.6, objective.lamp)
	for i in objective.stations.size():
		var station := objective.stations[i]
		station.display_name = NAMES[i]
		station.get_node("Name").position.y = 1.27
		_lamps.append(_light(Vector3(0, 0.88, 0), AMBER, 3.05, 1.0, station))
	_particles(PackedVector3Array([Vector3(0, 0.22, 0)]), Color(1.0, 0.57, 0.06, 0.65), 1.68, 0.0, 0.0, 0.2).reparent(objective.lamp, false)
	objective.station_lit.connect(_advance_lights)
	_advance_lights()


func _process(_delta: float) -> void:
	# Network clients receive station state through snapshots instead of signals.
	if _objective != null and _last_count != _objective.lit_count:
		_advance_lights()


func _advance_lights(_station: Node3D = null) -> void:
	_last_count = _objective.lit_count
	for i in _objective.stations.size():
		var altar := _objective.stations[i]
		altar.locked = i > _last_count
		altar.update_display(_objective.required_ticks())
		_lamps[i].light_energy = 2.6 if altar.lit else (0.0 if altar.locked else 1.24)
	_altar_floor.set_shader_parameter("awakened", _last_count / 3.0)
	if _objective.lit:
		_eyes.show()
		var scatter := create_tween().set_parallel()
		scatter.tween_property(_insects, "position:y", 3.0, 0.95)
		scatter.tween_property(_insects.material_override, "shader_parameter/tint", Color(0, 0, 0, 0), 0.95)


func spawn_allowed(point: Vector3) -> bool:
	return absf(point.x) > HALF_BRIDGE.x + 0.42 or absf(point.z) < HALF_BRIDGE.y - 0.43


func waypoint(from: Vector3, to: Vector3) -> Vector3:
	# Steer around either lip of the bridge, then give direct pursuit back to the enemy.
	var approach := HALF_BRIDGE.x + 0.46
	var inside := HALF_BRIDGE.y - 0.46
	var side := signf(from.x)
	if absf(from.z) > inside and absf(from.x) > HALF_BRIDGE.x and to.x * side < HALF_BRIDGE.x:
		return Vector3(side * approach, 0, 0)
	if absf(to.z) > inside and from.x * signf(to.x) < HALF_BRIDGE.x and absf(to.x) > HALF_BRIDGE.x:
		return Vector3(signf(to.x) * approach, 0, 0)
	if from.x * to.x < 0 and absf(from.x) > HALF_BRIDGE.x and absf(to.x) > HALF_BRIDGE.x:
		return Vector3(-side * approach, 0, 0)
	return Vector3.INF
