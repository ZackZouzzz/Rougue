extends "res://game/world/graybox_arena.gd"

const Lang = preload("res://game/ui/language.gd")

const Beacon = preload("res://game/world/landscapes/beacon.gd")
const Models = preload("res://game/world/cavern/cave_models.gd")
const Roots = preload("res://game/world/cavern/roots.gd")
const SPRING := Vector3(-12.42, .68, -4.99)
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
var _deck: ShaderMaterial
var _brook: ShaderMaterial
var _insects: MultiMeshInstance3D
var _last_count := -1


func _ready() -> void:
	var decor := Models.new()
	_build_islands(decor)
	_build_stream(decor)
	_build_furnace(decor)
	_build_shrine(decor)
	# Recessed slabs and small fern clusters soften the west bank. Keep this
	# detail pass after the large forms so it never moves the cliffs.
	for z: float in [-2.91, -2.45, -1.31, -.9, .43, 1.64, 2.4, 2.84]:
		var margin := Vector3(-14.96 + .18 * sin(4. * z), -.31, z)
		decor.basalt(margin, .95 + .25 * cos(5. * z), .37, true)
		if absf(z) > 1.5:
			decor.fern(margin + Vector3(.03, .37, 0.), .38)
	for x: float in [-13.86, -11.32, -9.22, -8.42]:
		decor.basalt(Vector3(x, -.59, -4.38), 1.34, .79, true)
	decor.bake(self)
	_particles(decor.blooms, Color(1.,.62,.12,.47), .74, 0., 0., .13)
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
		mesh.subdivide_width = 18
		mesh.subdivide_depth = 14
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("grain", preload("res://game/world/landscapes/swirl.webp"))
	if shader == STONE:
		mat.set_shader_parameter("slate", preload("res://game/world/terrain/slate.png"))
		mat.set_shader_parameter("paving", preload("res://game/world/terrain/paving.png"))
		mat.set_shader_parameter("moss", preload("res://game/world/terrain/moss.png"))
	else:
		mat.set_shader_parameter("magma", preload("res://game/world/terrain/magma.png"))
		mat.set_shader_parameter("bed", preload("res://game/world/terrain/brook.png"))
		mat.set_shader_parameter("spring", Vector2(SPRING.x, SPRING.z))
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
	_deck = _surface(Vector3.ZERO, HALF_BRIDGE * 2, STONE)
	_deck.set_shader_parameter("bridge", true)
	_deck.set_shader_parameter("awakened", 0.)
	decor.bridge(HALF_BRIDGE.x * 2.0, HALF_BRIDGE.y * 2.0)


func _flow(point: Vector3, size: Vector2, hot: bool, falls := false) -> void:
	var mat := _surface(point, size, CURRENT, falls)
	if not hot and not falls and point.x < 0.0:
		_brook = mat
		_brook.set_shader_parameter("wake", 0.)
	mat.set_shader_parameter("molten", hot)
	mat.set_shader_parameter("waterfall", falls)


func _build_stream(decor: Models) -> void:
	var rng := decor.rng
	for side in [-1.0, 1.0]:
		var x: float = side * 13.05
		_flow(Vector3(x, -0.37, 0), Vector2(13.4, 15), false)
		for i in 43:
			var z := rng.randf_range(-5.6, 5.9)
			var bank := 16.74 + 0.38 * sin(z * 1.6) + rng.randf_range(.0, 1.26)
			decor.basalt(Vector3(bank * side, -.62, z), rng.randf_range(.87, 1.86), rng.randf_range(.48, 1.86), true)
		for i in 100:
			var u := rng.randf_range(5.0, 17.5)
			var z := 5.41 + .44 * sin(u * 1.13) + rng.randf_range(-.14, .94)
			decor.basalt(Vector3(u * side, -.69, z), rng.randf_range(.46, 1.38), rng.randf_range(.38, 1.13), true)
		# Overlapping shelves alternate with low gravel bars at the waterline.
		for sign_z: float in [-1., 1.]:
			var u := 4.62
			while u < 15.1:
				var cluster := .5 + .5 * sin(u * 2.74 + sign_z * 1.7)
				var width := rng.randf_range(.37, .68) + cluster * .53
				var edge := Vector3(u * side, -.64, sign_z * (3.4 + .18 * cluster + rng.randf_range(-.07, .1)))
				var height := .63 + cluster * .16 + rng.randf_range(-.05, .08)
				var spring_gap := sign_z < 0 and absf(edge.x - SPRING.x) < 1.
				if spring_gap:
					height = .47
				decor.basalt(edge, width, height, u > 6.5 and rng.randf() > .24)
				if cluster > .68 and u > 6.5 and not spring_gap:
					decor.basalt(edge + Vector3(.36, -.18, sign_z * .4), width * .74, height * .87, true)
					if rng.randf() < .54:
						decor.fern(edge + Vector3.UP * height, rng.randf_range(.25, .51))
				u += width * .64
		for i in 24:
			var line := 15.16 + .086*sin(i*1.52)
			decor.basalt(Vector3(line * side, -0.56, -3.3 + i * 0.285), .61+.12*sin(i*2.71), rng.randf_range(0.39, 0.94), true)
		for i in 95:
			var edge_x: float = side * rng.randf_range(4.8, 14.98)
			var edge_z := rng.randf_range(3.0, 3.48) * (-1 if i % 2 else 1)
			var radius := rng.randf_range(0.045, 0.36)
			var size := Vector3(radius * 1.3, radius * 0.59, radius)
			decor.basalt(Vector3(edge_x, -.04, edge_z), size.x, size.y, i % 4 == 0)
	# One continuous curtain flares outward at the splash pool.
	_flow(SPRING, Vector2(1.12, 2.13), false, true)
	for i in range(5, 13):
		var a := TAU*i/13.
		var foot := SPRING + Vector3(.75*cos(a), -1.13, .16+.41*sin(a))
		decor.basalt(foot,rng.randf_range(.2,.47),rng.randf_range(.11,.21),true)
	Roots.new().grow(self)
	for x: float in [-14.4,-13.67,-11.05,-10.64,-9.82,-7.5]:
		var anchor := Vector3(x,0,-3.64)
		decor.basalt(anchor-Vector3.UP*.59,1.23,.83,true)
		decor.fern(anchor+Vector3.UP*.22,.46)
	for side: float in [-1., 1.]:
		for i in 4:
			var ledge := SPRING + Vector3(side * (1.16 + .46 * i), -1.3, -.09)
			decor.basalt(ledge, 1.08, 2.61 - .48 * i, true)
	# Flat stones break the straight transition from the path to the bank.
	for x: float in [-14.66, -13.73, -11.4, -10.76, -9.38, -7.6, -6.37, -5.42]:
		for side: float in [-1., 1.]:
			var z := side * rng.randf_range(3.05, 3.34)
			var width := rng.randf_range(.63, 1.27)
			decor.basalt(Vector3(x, -.26, z), width, .34, x < -6.5)
	# Scatter weathered fragments at the base of the first beacon.
	for i in 12:
		var angle := TAU * i / 12.
		var offset := Vector3(cos(angle), 0, sin(angle)) * rng.randf_range(.52, .67)
		decor.basalt(Vector3(-8.5,-.06,-.85) + offset, rng.randf_range(.13,.32), rng.randf_range(.09,.22), i % 3 == 0)
	_light(SPRING + Vector3(0, -.34, .94), STREAM, 3.9, 1.54)
	_light(Vector3(-11.7, 0.64, 3.8), STREAM, 3.2, 1.5)
	_light(Vector3(11.9, 0.64, 3.85), STREAM, 3.4, 1.6)


func _build_furnace(decor: Models) -> void:
	var rng := decor.rng
	_flow(Vector3(0, -1.13, 0), Vector2(13.1, 16), true)
	for i in 80:
		var x := -19.0 + i * 0.48
		var green := x < -6.9
		var height := rng.randf_range(2.2, 4.7)
		var setback := 1.08 * (1. - smoothstep(.52, 1.72, absf(x - SPRING.x)))
		decor.basalt(Vector3(x, -1.25, -5.45 - setback - rng.randf() * .35), rng.randf_range(1.1, 2.05), height, green)
		if absf(x) < 4.5:
			decor.basalt(Vector3(x, -1.45, -4.6), rng.randf_range(0.5, 1.03), rng.randf_range(0.72, 1.5), false)
		if green and absf(x - SPRING.x) > .73 and rng.randf() < .56:
			var root := Vector3(x, 3.7, -4.07 + rng.randf_range(-.15,.35))
			for j in rng.randi_range(4, 8):
				var end := root + Vector3(rng.randf_range(-0.17, 0.17), -0.39, 0.035)
				decor.rod(root, end, .022, Color("#654d34"))
				decor.fern(end, .19, root)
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
				var height := rng.randf_range(.31, .74)
				decor.rod(Vector3(x,top,z),Vector3(x+.15,top+height,z),.107,Color("#ac4827"),true)
				decor.rod(Vector3(x,top,z+.081),Vector3(x+.15,top+height,z),.033,Color("#ffb034"),true,true)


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
	for nest: Vector3 in [Vector3(-14,.58,-3.73), Vector3(-9.2,.65,-3.93),
			Vector3(-15.78,.27,1.85), Vector3(-12.8,.04,4.32), Vector3(-8.12,.31,3.97),
			Vector3(14.62,.52,-3.7), Vector3(12.06,.22,4.25)]:
		for i in 23:
			var spread := rng.randf_range(.24, 1.22)
			flies.append(nest + Vector3(rng.randfn()*.77, absf(rng.randfn())*.44, rng.randfn()*.23) * spread)
	for i in 90:
		sparks.append(Vector3(rng.randf_range(-4.5, 4.5), -0.83, rng.randf_range(2.22, 5.5) * (-1 if i % 2 else 1)))
	for i in 22:
		steam.append(SPRING + Vector3(rng.randf_range(-.59,.59), -.95, rng.randf_range(.0,.68)))
		if i % 3 == 0:
			steam.append(Vector3(rng.randf_range(-6.9, -6.4), -0.22, rng.randf_range(3.6, 4.92)))
	_insects = _particles(flies, Color("#ffed48"), .27, .24, 0., 1.)
	_insects.extra_cull_margin = 5.5
	_insects.material_override.set_shader_parameter("gather", 0.)
	_particles(sparks, Color("#ff6815"), 0.18, 0.24, 2.6, 0.75)
	_particles(steam, Color(.53, .83, .97, .16), 1.31, .28, .93, .0)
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
	_light(Vector3(0, 0.21, 0), AMBER, 2.1, 1.24, objective.lantern)
	for i in objective.stations.size():
		var station := objective.stations[i]
		station.display_name = Lang.t(NAMES[i])
		var plinth := Beacon.new()
		station.add_child(plinth)
		plinth.light.hide() # Cavern already animates the three station lights.
		station.get_node("Name").position.y = 1.27
		_lamps.append(_light(Vector3(0, .98, 0), Color("#ffa63a"), 3.32, 1., station))
	objective.station_lit.connect(_advance_lights)
	_advance_lights()


func _process(_delta: float) -> void:
	# Network clients receive station state through snapshots instead of signals.
	if _objective != null and _last_count != _objective.lit_count:
		_advance_lights()


func _advance_lights(_station: Node3D = null) -> void:
	var before := _last_count
	_last_count = _objective.lit_count
	for i in _objective.stations.size():
		var altar := _objective.stations[i]
		altar.locked = i > _last_count
		altar.update_display(_objective.required_ticks())
		_lamps[i].light_energy = 3.1 if altar.lit else (0.0 if altar.locked else 2.12)
	_altar_floor.set_shader_parameter("awakened", _last_count / 3.0)
	if before < 1 and _last_count >= 1:
		var wake := create_tween().set_parallel()
		wake.tween_property(_brook, "shader_parameter/wake", 1., 1.85).from(0.)
		wake.tween_property(_insects.material_override, "shader_parameter/gather", 1., 1.85).from(0.)
	if before < 2 and _last_count >= 2:
		create_tween().tween_property(_deck, "shader_parameter/awakened", 1., 1.46).from(0.)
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
