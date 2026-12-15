extends Node
## Scene-local lighting and weather. Only visual inputs are sampled from Run.
## A fresh controller per map prevents settings and rain from reaching the next run.
const Air = preload("res://game/world/landscapes/moor_air.gdshader")
const Veil = preload("res://game/world/landscapes/moor_veil.gdshader")
const Grain = preload("res://game/world/landscapes/swirl.webp")
const Meadow = preload("res://game/world/landscapes/meadow.gd")
const Heath = preload("res://game/world/landscapes/heath.gd")
const Ground = preload("res://game/world/landscapes/moor_ground.gd")
const Fx = preload("res://game/world/heroes/hero_fx.gd")
enum Particle { FIREFLIES, MOTHS, RAIN, BIRDS, SMOKE }

var quality: int
var storm := 0.
var dusk := 0.
var cleared := 0.
var _arena: Node3D
var _run: Node
var _key: DirectionalLight3D
var _hearth: SpotLight3D
var _floor: ShaderMaterial
var _brush: Array[ShaderMaterial] = []
var _atmosphere: Array[ShaderMaterial] = []
var _halos: Array[ShaderMaterial] = []
var _trees: ShaderMaterial
var _rye: ShaderMaterial
var _rain: MultiMeshInstance3D
var _clock := 0.
var _rng := RandomNumberGenerator.new()


static func install(arena: Node3D, ground: ShaderMaterial, tier: int) -> void:
	var controller = new()
	controller.name = "MoorEvening"
	controller._arena = arena
	controller._run = arena.get_parent()
	controller.quality = tier
	controller._floor = ground
	arena.add_child(controller)


func _ready() -> void:
	_rng.seed = 3084
	Ground.install(_arena, _floor, quality)
	_brush.append(Meadow.plant(_arena, quality))
	_key = _run.get_node_or_null("KeyLight")
	_rye = _arena.scenery.get_node("Sedge").material_override
	_trees = _arena.scenery.get_node("Thorn").material_override
	if quality == 0:
		if _key:
			_key.shadow_enabled = false
		return
	_brush.append(Heath.plant(_arena, quality))
	# The distant forest is behind the rows of grain. Keep transparent mist off the arena centre.
	_veil(Vector3(0,1.07,-10.31), Vector2(43.,3.4), Vector3(-.33,0.,0.),false)
	_veil(Vector3(-7.7,.71,-8.41), Vector2(14.,1.86), Vector3(-.62,0.,0.),false)
	_veil(Vector3(.13,1.71,-7.32),Vector2(5.1,4.),Vector3(-.68,0.,-.33),true)
	_add_air(Particle.SMOKE, 11)
	_add_air(Particle.FIREFLIES, 84 if quality==2 else 47)
	_add_air(Particle.MOTHS, 18 if quality==2 else 9)
	_rain = _add_air(Particle.RAIN, 624 if quality==2 else 248)
	if quality == 2:
		_add_air(Particle.BIRDS, 6)
		_veil(Vector3(8.06,.75,-6.73),Vector2(10.7,2.96),Vector3(-.79,0.,0.),false)
		_veil(Vector3(-5.28,1.42,-6.86),Vector2(4.,4.28),Vector3(-.59,0.,.26),true)
		_veil(Vector3(-6.91,.39,7.53),Vector2(12.55,1.89),Vector3(-.97,0.,0.),false)
	# Warm light from the porch uses a single local shadow map at high quality.
	_hearth = SpotLight3D.new()
	_hearth.name = "PorchLight"
	_hearth.position = Vector3(-.51,1.72,-7.83)
	_hearth.light_color = Color("#ffa344")
	_hearth.spot_angle = 54.
	_hearth.spot_range = 6.24
	_hearth.spot_attenuation = .81
	_hearth.shadow_enabled = quality == 2
	_hearth.shadow_bias = .045
	_arena.add_child(_hearth)
	_hearth.look_at(Vector3(.48,0.,-5.82))
	for at: Vector3 in [Vector3(-6.75,1.87,-7.66),Vector3(-5.45,1.92,-7.77),
			Vector3(-2.48,2.33,-7.70),Vector3(-4.32,1.44,-7.93)]:
		var halo := Fx.glow(_arena, 1.84, Color("#ffa52e"))
		halo.position = at + Vector3(.0,.16,.12)
		_halos.append(halo.material_override)
	_process(0.)


func _veil(at: Vector3, dimensions: Vector2, tilt: Vector3, ray: bool) -> void:
	var quad := QuadMesh.new()
	quad.size = dimensions
	var mist := Fx.surface(_arena,quad,Veil)
	mist.position = at
	mist.rotation = tilt
	var mat := mist.material_override as ShaderMaterial
	mat.set_shader_parameter("grain", Grain)
	mat.set_shader_parameter("ray",ray)
	mat.render_priority = -6
	_atmosphere.append(mat)


func _add_air(kind: Particle, count: int) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = QuadMesh.new()
	batch.instance_count = count
	var nests := [Vector3(-5.7,.57,-5.44),Vector3(4.67,.69,-5.63),Vector3(6.2,.53,4.9),
		Vector3(-5.4,.5,3.4),Vector3(-2.44,.44,.13),Vector3(3.41,.37,2.61)]
	for i in count:
		var pos: Vector3
		var w := _rng.randf_range(.23,.41)
		match kind:
			Particle.BIRDS:
				pos = Vector3(-i*.62,3.84+sin(i*1.2)*.21,-11.4+(-1 if i%2 else 1)*i*.34)
				w = _rng.randf_range(.41,.75)
			Particle.SMOKE:
				pos = Vector3(1.36,4.06,-9.18)
				w = 1.14
			Particle.RAIN:
				pos = Vector3(_rng.randf_range(-15.,13.),0.,_rng.randf_range(-9.,10.))
			_:
				pos = nests[i%nests.size()] + Vector3(_rng.randfn()*1.48,_rng.randf()*.44,_rng.randfn()*.85)
				if kind == Particle.MOTHS:
					w *= .65
		batch.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*w),pos))
	var swarm := MultiMeshInstance3D.new()
	swarm.name = Particle.keys()[kind]
	swarm.multimesh = batch
	swarm.extra_cull_margin = 21. if kind == Particle.BIRDS else 5.
	swarm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := Fx.material(Air)
	mat.set_shader_parameter("kind",kind)
	mat.set_shader_parameter("grain",Grain)
	mat.render_priority = -4
	swarm.material_override = mat
	_atmosphere.append(mat)
	_arena.add_child(swarm)
	return swarm


func _process(delta: float) -> void:
	# The arena is ready before its parent initializes the encounter.
	if not _run.is_node_ready() or not _run.get_node_or_null("LampObjective"):
		return
	_clock += delta
	var lit: int = _run.objective.lit_count
	var seconds: float = _run.elapsed_ticks / float(Engine.physics_ticks_per_second)
	var breeze := smoothstep(72.,117.,seconds)
	var showers := .24*breeze if lit == 0 else (.46 if lit == 1 else .94)
	var clear_sky: bool = lit >= 3 or _run.boss_spawned
	cleared = move_toward(cleared,float(clear_sky),delta*.30)
	storm = move_toward(storm,0. if clear_sky else showers,delta*.20)
	dusk = move_toward(dusk,minf(.98,.39*lit+.22*breeze),delta*.14)
	var actor: Vector3 = _run._player.position
	var center := Vector2(actor.x,actor.z)
	var gust := storm*.93 + .17*cleared
	if _key:
		_key.light_color = Color("#ffdbb3").lerp(Color("#9bafe9"),dusk)
		_key.light_energy = 1.04-.26*dusk-.10*storm
	_floor.set_shader_parameter("storm",storm)
	_floor.set_shader_parameter("dusk",dusk)
	_rye.set_shader_parameter("squall",gust)
	_trees.set_shader_parameter("squall",gust)
	for mat in _brush:
		mat.set_shader_parameter("squall",gust)
		mat.set_shader_parameter("traveler",center)
		mat.set_shader_parameter("dusk",dusk)
	if quality == 0:
		return
	_rain.visible = storm > .02
	var tree_on: float = _floor.get_shader_parameter("lit_districts").x
	var house_on: float = _floor.get_shader_parameter("lit_districts").y
	_hearth.light_energy = 2.19 + 2.31*house_on + .14*sin(_clock*5.)
	for halo in _halos:
		halo.set_shader_parameter("power",.49+tree_on*.51+.037*sin(_clock*5.62))
	for mat in _atmosphere:
		mat.set_shader_parameter("clock",_clock)
		mat.set_shader_parameter("storm",storm)
		mat.set_shader_parameter("dusk",dusk)
		mat.set_shader_parameter("cleared",cleared)
		if mat.shader == Air:
			mat.set_shader_parameter("traveler",center)
