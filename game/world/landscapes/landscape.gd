extends "res://game/world/graybox_arena.gd"
## Scenery is visual only. All blocking shapes are built from the gameplay dimensions.

const Paint = preload("res://game/world/landscapes/pigment.gdshader")
const Ground = preload("res://game/world/landscapes/causeway.gdshader")
const River = preload("res://game/world/landscapes/river.gdshader")
const Air = preload("res://game/world/landscapes/air.gdshader")
const Shore = preload("res://game/world/landscapes/shore.gdshader")
const Swirl = preload("res://game/world/landscapes/swirl.webp")
const Motes = preload("res://game/world/cavern/motes.gdshader")
const Fx = preload("res://game/world/heroes/hero_fx.gd")
const Beacon = preload("res://game/world/landscapes/beacon.gd")
const Waymarks = preload("res://game/world/landscapes/waymarks.gd")
const AMBER_LIGHT = Color("#ff922f")
enum Place { MOOR, FERRY, MINE, SALT, CITY }

var scenery: Node3D
var north_margin := 4.3
var side_margin := 1.8
var _rotor: Node3D
var _boat: Node3D
var _sweep: Node3D
var _time := 0.0
var _gust := 0.0
var _rng := RandomNumberGenerator.new()
var _lamplight: OmniLight3D


func _ready() -> void:
	_landscape(Place.MOOR, preload("res://game/world/landscapes/moor.glb"),
		preload("res://game/world/landscapes/moor.webp"))


func _boundary(point: Vector3, dimensions: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = dimensions
	var wall := CollisionShape3D.new()
	wall.position = point
	wall.shape = shape
	add_child(wall, false, Node.INTERNAL_MODE_BACK)


func _landscape(place: Place, model: PackedScene, texture: Texture2D, floor_mat: ShaderMaterial = null) -> void:
	var size := half_size * 2.0
	var quality := clampi(int(get_parent().get_meta(&"scene_quality", 1 if OS.has_feature("mobile") else 2)), 0, 2)
	for sign_x: float in [-1.0, 1.0]:
		_boundary(Vector3(0, WALL_HEIGHT*.5, sign_x*(half_size.y+WALL_THICKNESS*.5)),
			Vector3(size.x+WALL_THICKNESS*2, WALL_HEIGHT, WALL_THICKNESS))
		_boundary(Vector3(sign_x*(half_size.x+WALL_THICKNESS*.5), WALL_HEIGHT*.5, 0),
			Vector3(WALL_THICKNESS, WALL_HEIGHT, size.y))
	_rng.seed = 731 + place
	scenery = model.instantiate()
	add_child(scenery)
	var shared := _material(Paint)
	for part: MeshInstance3D in scenery.get_children():
		var motion := 0
		if part.name in [&"Sedge", &"Willow"] or part.name.begins_with("Wildflowers"):
			motion = 1
		elif part.name == &"Pennant":
			motion = 2
		elif part.name == &"Thorn":
			motion = 3
		if motion:
			var wind := _material(Paint)
			wind.set_shader_parameter("motion", motion)
			part.material_override = wind
		else:
			part.material_override = shared
	if place == Place.MOOR and quality > 0:
		var grain := load("res://game/world/landscapes/heartwood.png") as Texture2D
		for key in ["Wayside", "Thorn"]:
			var timber := scenery.get_node(key).material_override as ShaderMaterial
			timber.set_shader_parameter("has_timber",true)
			timber.set_shader_parameter("heartwood",grain)
		preload("res://game/world/landscapes/lodge.gd").install(self,scenery,quality)
	if floor_mat == null:
		floor_mat = _material(Ground)
		floor_mat.set_shader_parameter("kind", place)
	var detail := preload("res://game/world/terrain/paving.png")
	match place:
		Place.MOOR:
			detail = preload("res://game/world/terrain/earth.png")
		Place.MINE:
			detail = preload("res://game/world/terrain/slate.png")
		Place.SALT:
			floor_mat.set_shader_parameter("crust", preload("res://game/world/terrain/saltpan.png"))
	floor_mat.set_shader_parameter("detail", detail)
	floor_mat.set_shader_parameter("stone", texture)
	floor_mat.set_shader_parameter("noise_tex", Swirl)
	_add_mesh(_plane(size), floor_mat, Vector3.ZERO)
	var beyond := _material(Shore)
	beyond.set_shader_parameter("shade", Color(["#503455","#142740","#21192e","#28436a","#151333"][place]))
	_add_mesh(_plane(size+Vector2(36,24)), beyond, Vector3.DOWN*.36)
	var light := get_node_or_null("../KeyLight") as DirectionalLight3D
	if light:
		light.light_color = Color(["#ffdcba","#adcfff","#d5bdff","#ffe7ee","#c6ccff"][place])
		light.light_energy = 1.02
		light.rotation = Vector3(-.92,-.49,0)
	get_parent().ready.connect(_dress_lamps, CONNECT_ONE_SHOT)
	match place:
		Place.MOOR:
			_air(Vector3(.3,1.73,-8.76), Vector2(32.,6.2), Color(.69,.45,1.,.52))
			_air(Vector3(-4.,.5,6.86), Vector2(19.,3.7), Color(.89,.47,.84,.24))
			_lamplight = _pool(Vector3(-1.4,1.36,-7.37), AMBER_LIGHT, 5.8, 2.45)
			_halo(Vector3(.68,1.07,-7.78), AMBER_LIGHT, 3.)
			_halo(Vector3(-3.9,2.,-7.98), AMBER_LIGHT, 2.2)
			if quality == 0:
				_swarm(Vector3(0,.43,0), half_size, 69, Color("#ffe383"), .28, .33, .36)
		Place.FERRY:
			_air(Vector3(0,.39,-4.78), Vector2(5.3,4.21), Color(.46,.82,1.,.65))
			_sweep = Node3D.new()
			_sweep.position = Vector3(9.42,3.67,1.04)
			add_child(_sweep)
			var ray := _air(Vector3(-3.8,0,0), Vector2(3.25,8.6), Color(1.,.64,.25,.47), true)
			ray.reparent(_sweep, false)
			ray.rotation.y = -PI*.5
			side_margin = 1.35
			north_margin = 2.45
			var water := _material(River)
			_add_mesh(_plane(Vector2(3.02,size.y+12)), water, Vector3.UP*.004)
			_boat = scenery.get_node("Skiff")
			_lamplight = _pool(Vector3(8.09,1.91,1.52), AMBER_LIGHT, 4., 2.55)
			_halo(Vector3(9.42,3.6,1.68), AMBER_LIGHT, 3.6)
			for s: float in [-1.,1.]:
				_pool(Vector3(1.72*s,1.,-2.92), AMBER_LIGHT, 2.5, 1.65)
				_halo(Vector3(1.67*s,1.02,-2.94), AMBER_LIGHT, 1.3)
			_swarm(Vector3(0,.04,0), Vector2(1.48,6.4), 125, Color("#91eeff"), .22, .09, .42)
			_swarm(Vector3(0,.31,0), half_size, 63, Color("#ebf484"), .22, .26, .42)
		Place.MINE:
			_air(Vector3(-7.12,2.56,-1.49), Vector2(3.2,8.21), Color(.69,.79,1.,.57), true)
			_air(Vector3(-6.14,2.22,-1.82), Vector2(1.13,7.6), Color(.69,.79,1.,.49), true)
			_rotor = scenery.get_node("Fan")
			_gust = -.18
			_pool(Vector3(-7.03,2.,-1.46), Color("#75baff"), 4., 2.1)
			for p: Vector3 in [Vector3(0,.59,5.6), Vector3(0,.59,-5.6), Vector3(4.,1.,-1.5)]:
				_pool(p, Color("#48dbff"), 2.7, 1.8)
				_halo(p, Color("#45bbff"), 1.22)
			_swarm(Vector3(0,.14,0), half_size, 173, Color("#ffb162"), .18, .12, 1.64)
		Place.SALT:
			_air(Vector3(2.,.64,6.94), Vector2(27.,3.2), Color(1.,.67,.82,.48))
			_rotor = scenery.get_node("Sails")
			_gust = .43
			var water := _material(River)
			water.set_shader_parameter("sea", true)
			_add_mesh(_plane(size+Vector2(24,24)), water, Vector3.DOWN*.17)
			_pool(Vector3(-7.7,1.5,-6.91), AMBER_LIGHT, 4., 2.5)
			_swarm(Vector3.ZERO, half_size, 165, Color("#ffddf9"), .224, .21, .71)
		Place.CITY:
			_air(Vector3(0,2.55,-9.56), Vector2(31.,7.), Color(.36,.59,1.,.52))
			_lamplight = _pool(Vector3(-8.62,1.,6.87), AMBER_LIGHT, 3.65, 2.65)
			_halo(Vector3(-9.06,.85,7.47), AMBER_LIGHT, 2.62)
			_swarm(Vector3(-9.,.61,7.5), Vector2(.58,.46), 39, Color("#ff9034"), .235, .23, 1.55)
			_swarm(Vector3(0,.19,0), half_size, 146, Color("#ffd074"), .183, .15, 1.43)
			for s: float in [-1.,1.]:
				_halo(Vector3(s*7.24,2.21,-6.39), AMBER_LIGHT if s>0 else Color("#3569ff"), 3.2)
	if place in [Place.MOOR, Place.CITY]:
		preload("res://game/world/landscapes/districts.gd").install(self, scenery, floor_mat, place == Place.CITY)
	# Independent pigments keep the roadside lanterns lit even after a district shuts down.
	var wood := _material(Paint)
	match place:
		Place.MOOR:
			Waymarks.prop(self, Waymarks.Fence, wood, Vector3(-10.4,.08,-7.91), .13)
			Waymarks.prop(self, Waymarks.Fence, wood, Vector3(6.22,.05,-8.34), -.09)
			Waymarks.prop(self, Waymarks.Post, wood, Vector3(3.8,.13,-7.96), -.19, 1.21)
			Waymarks.weather(self, half_size, Color("#efac5abd"), Vector3(6.,-2.55,1.2), .21, true, 32+quality*27)
			preload("res://game/world/landscapes/moor_evening.gd").install(self, floor_mat, quality)
		Place.FERRY:
			Waymarks.prop(self, preload("res://game/world/landscapes/riverbank.glb"), wood, Vector3.ZERO)
			Waymarks.prop(self, Waymarks.Mooring, wood, Vector3(-4.,.03,-5.46), .12)
			Waymarks.prop(self, Waymarks.Mooring, wood, Vector3(2.3,.03,5.83), -.08, .8)
			Waymarks.weather(self, half_size, Color("#bbc28899"), Vector3(1.,-2.37,4.4), .17, true, 43)
		Place.MINE:
			Waymarks.prop(self, Waymarks.Post, wood, Vector3(-10.6,.17,-1.98), .06, .8)
			Waymarks.weather(self, half_size, Color("#9fbbd69c"), Vector3(5.,-2.1,-.61), .091, false, 142)
		Place.SALT:
			Waymarks.prop(self, Waymarks.Baskets, wood, Vector3(-4.3,.11,-7.62), -.12, 1.28)
			Waymarks.prop(self, Waymarks.Baskets, wood, Vector3(2.6,.12,7.59), -.36)
			Waymarks.weather(self, half_size, Color("#f8e4ff9f"), Vector3(-4.2,-2.44,.31), .115, false, 76)
		Place.CITY:
			for side: float in [-1.,1.]:
				Waymarks.prop(self, Waymarks.Post, wood, Vector3(side*4.59-.68,.0,-7.26), -.12*side)
			Waymarks.weather(self, half_size, Color("#ec975ba8"), Vector3(2.1,2.57,.8), .133, false, 72)


func _dress_lamps() -> void:
	var lamps := get_node_or_null("../LampObjective")
	if lamps:
		for station in lamps.stations:
			station.add_child(Beacon.new())


func _plane(size: Vector2) -> PlaneMesh:
	var ground := PlaneMesh.new()
	ground.size = size
	return ground


func _material(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("noise_tex", Swirl)
	if shader == River:
		mat.set_shader_parameter("bed", preload("res://game/world/terrain/brook.png"))
	if shader == Paint:
		mat.set_shader_parameter("rock", preload("res://game/world/terrain/basalt.png"))
	return mat


func _air(p: Vector3, dimensions: Vector2, tint: Color, shaft := false) -> MeshInstance3D:
	var plane := _plane(dimensions)
	var air := Fx.surface(self, plane, Air)
	var mat := air.material_override as ShaderMaterial
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("noise_tex", Swirl)
	mat.set_shader_parameter("shaft", shaft)
	air.position = p
	if shaft:
		air.rotation = Vector3(.78, .48, 0)
	return air


func _halo(p: Vector3, tint: Color, diameter: float) -> void:
	var glow := Fx.glow(self, diameter, tint)
	glow.position = p
	glow.material_override.set_shader_parameter("power", .63)


func _pool(p: Vector3, tint: Color, radius: float, intensity: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = p
	light.light_color = tint
	light.light_energy = intensity
	light.omni_range = radius
	light.omni_attenuation = .82
	add_child(light)
	return light


func _swarm(origin: Vector3, area: Vector2, count: int, tint: Color, size: float, drift: float, rise: float) -> MultiMeshInstance3D:
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.mesh = QuadMesh.new()
	mesh.instance_count = count
	for i in count:
		var scale_factor := _rng.randf_range(.45,1.) * size
		var point := origin + Vector3(_rng.randf_range(-area.x,area.x), 0, _rng.randf_range(-area.y,area.y))
		mesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE*scale_factor), point))
	var mat := Fx.material(Motes)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("drift", drift)
	mat.set_shader_parameter("rise", rise)
	mat.set_shader_parameter("core", 1.1)
	var swarm := MultiMeshInstance3D.new()
	swarm.multimesh = mesh
	swarm.material_override = mat
	swarm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	swarm.extra_cull_margin = drift+rise
	add_child(swarm)
	return swarm


func _process(delta: float) -> void:
	_time += delta
	if _rotor:
		_rotor.rotate_z(_gust*delta*(1.+.33*sin(_time*.86)))
	if _sweep:
		_sweep.rotation.y = sin(_time*.71)*1.13
	if _boat:
		_boat.position.y = .035*sin(_time*2.5)
		_boat.rotation.z = .044*sin(_time*1.78)
	if _lamplight:
		_lamplight.light_energy = 2.37 + .15*sin(_time*7.1) + .13*sin(_time*11.63)
