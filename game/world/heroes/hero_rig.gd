extends Node3D

const Heroes = preload("res://game/content/hero_catalog.gd")
const Fx = preload("res://game/world/heroes/hero_fx.gd")
const MODELS := {
	Heroes.LAMPLIGHTER: preload("res://game/world/heroes/lamplighter.glb"),
	Heroes.NIGHTWATCH: preload("res://game/world/heroes/nightwatch.glb"),
	Heroes.THUNDERCALLER: preload("res://game/world/heroes/thundercaller.glb"),
}
const COLORS := {
	&"FIRE": Color("#ff9224"), &"ICE": Color("#70ebff"),
	&"VOLT": Color("#c587ff"), &"WIND": Color("#60ffcc"),
}

var holding := false
var downed := false
var boosted := false
var grip: Node3D
var cast_id := 0
var last_element := &""
var _hero := &""
var _paint: ShaderMaterial
var _flash := false
var _prev := Vector3.INF
var _step := 0.0
var _time := 0.0
var _motion := 0.0
var _carry := 0.0
var _kneel := 0.0
var _cast := 0.0
var _head: Node3D
var _cloak: Node3D
var _left: Node3D
var _right: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _spark: MeshInstance3D
var _sparks: CPUParticles3D
var _trail: CPUParticles3D
var _crystal: Node3D
var _aura: MeshInstance3D
var _ribbons: Array[Node3D] = []
var _bell: Node3D


func equip(id: StringName) -> void:
	if id == _hero and grip != null:
		return
	_hero = id
	_ribbons.clear()
	for child in get_children():
		child.free()
	var scene: PackedScene = MODELS.get(id, MODELS[Heroes.LAMPLIGHTER])
	var model := scene.instantiate()
	_paint = Fx.material(Fx.PIGMENT)
	for node in model.find_children("*", "", true, false):
		node.owner = null
		if node is MeshInstance3D:
			node.material_override = _paint
	for part in model.get_children():
		model.remove_child(part)
		add_child(part)
	model.free()
	_head = $Head
	_cloak = $Cloak
	_left = $ArmL
	_right = $ArmR
	_leg_l = $LegL
	_leg_r = $LegR
	grip = $ArmL/Grip
	_bell = get_node_or_null("Head/Bell")
	_spark = Fx.glow($ArmR/Palm, 0.6, Color.WHITE, true)
	_spark.hide()
	_sparks = Fx.motes($ArmR/Palm, 10, Color.WHITE, false)
	_cast = 0.0
	_flash = false
	if id == Heroes.NIGHTWATCH:
		_ribbons.assign([$RibbonL, $RibbonR])
		_trail = Fx.motes(self, 36, COLORS[&"ICE"], true)
		_trail.position = Vector3(0, 0.08, -0.11)
	elif id == Heroes.THUNDERCALLER:
		_crystal = $Head/Crystal
		var crystal_mat := Fx.material(Fx.PIGMENT)
		crystal_mat.set_shader_parameter("radiance", 0.6)
		$Head/Crystal.material_override = crystal_mat
		_aura = Fx.glow(_crystal, 0.35, COLORS[&"VOLT"], true)
		for side in [-1.0, 1.0]:
			var arc := Fx.arc(_head, 0.115, 0.068, COLORS[&"VOLT"])
			arc.position = Vector3(side * 0.054, 0.515, 0.033)
			arc.basis = Basis(Vector3.BACK, PI * 0.5 + side * 0.31) * Basis(Vector3.RIGHT, PI * 0.5)
	elif not MODELS.has(id):
		var dye := Fx.material(Fx.PIGMENT)
		dye.set_shader_parameter("dye", Heroes.definition(id).cloak_tint)
		$Cloak.material_override = dye
	_pose()


func gild_cloak() -> void:
	var dye := Fx.material(Fx.PIGMENT)
	dye.set_shader_parameter("dye", Color(2.4, 1.25, 0.35))
	dye.set_shader_parameter("radiance", 0.4)
	$Cloak.material_override = dye


func hurt(flash: bool) -> void:
	if _flash != flash:
		_flash = flash
		_paint.set_shader_parameter("hurt", 1.0 if flash else 0.0)


func cast_spell(element: StringName) -> void:
	cast_id += 1
	last_element = element
	_cast = 1.0
	var color: Color = COLORS.get(element, Color.WHITE)
	(_spark.material_override as ShaderMaterial).set_shader_parameter("tint", color)
	_sparks.color = color
	_pose()
	_sparks.restart()
	_sparks.emitting = true


func _process(delta: float) -> void:
	# Travel drives the stride on both local and interpolated network actors.
	var here := get_parent_node_3d().global_position
	var travel := here.distance_to(_prev) if _prev.is_finite() else 0.0
	_prev = here
	if travel > 0.55 or downed:
		travel = 0.0
	_step = fmod(_step + travel * 8.4, TAU)
	# Physics and display frames may not coincide. Smooth speed before clamping it.
	var speed := travel / maxf(0.001, delta)
	_motion = lerpf(_motion, speed, 1.0 - exp(-delta * 19.0))
	_carry = move_toward(_carry, 1.0 if holding else 0.0, delta * 6.0)
	_kneel = move_toward(_kneel, 1.0 if downed else 0.0, delta * 5.0)
	_cast = maxf(0.0, _cast - delta * 3.1)
	_time += delta
	_pose()


func _pose() -> void:
	var breath := sin(_time * 3.1)
	var running := smoothstep(0.1, 1.8, _motion)
	var stride := sin(_step) * running
	var lift := absf(stride)
	var release := smoothstep(0.0, 0.8, _cast) * (1.0 - _kneel)
	var sprint := 1.0 if _hero == Heroes.NIGHTWATCH and boosted else 0.0
	position.y = 0.035 * lift - 0.15 * _kneel
	rotation.x = 0.11 * running + 0.09 * sprint + 0.43 * _kneel
	rotation.z = stride * 0.035
	_leg_l.rotation.x = -stride * 0.73 + 1.32 * _kneel
	_leg_r.rotation.x = stride * 0.73 + 1.32 * _kneel
	_head.position.y = 0.475 + 0.009 * breath + 0.013 * lift
	_head.rotation = Vector3(-0.36 + 0.023 * breath + 0.58 * _kneel - release * 0.085,
		0.075 * sin(_time * 1.73) + release * 0.18, -0.056 * stride)
	_cloak.rotation = Vector3(0.04 * breath + 0.13 * running, -0.1 * stride, -release * 0.11)
	_left.rotation = Vector3(lerpf(0.61 * stride, -0.61 + 0.12 * stride, _carry),
		-0.22 * _carry, -0.21 * _carry - release * 0.1)
	var gesture := Vector3(-0.99, 0.09, 0.46)
	if _hero == Heroes.NIGHTWATCH:
		gesture = Vector3(-0.67, 0.72 - 1.1 * _cast, 0.31)
	elif _hero == Heroes.THUNDERCALLER:
		gesture = Vector3(-1.31, 0.22, 0.87)
	_right.rotation = Vector3(-0.59 * stride, 0, 0).lerp(gesture, release)
	_spark.visible = _cast > 0.0
	_spark.scale = Vector3.ONE * maxf(0.01, sqrt(_cast))
	if _hero == Heroes.NIGHTWATCH:
		_trail.emitting = boosted and running > 0.1 and not downed
		for i in 2:
			var wind := sin(_time * 5.7 + 1.8 * i)
			_ribbons[i].rotation = Vector3(0.06 + 0.1 * wind + 0.36 * running + 0.15 * sprint,
				0.16 * wind, 0.18 * wind)
	elif _hero == Heroes.THUNDERCALLER:
		_crystal.position.y = 0.499 + 0.012 * sin(_time * 4.3)
		_crystal.rotation.y = _time * 1.65
		_aura.scale = Vector3.ONE * (0.89 + 0.11 * breath + 0.65 * release)
	elif _bell != null:
		_bell.rotation = Vector3(0.3 + 0.58 * stride, 0, 0.21 * breath + 0.32 * running * cos(_step))
