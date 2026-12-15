extends Node3D
## Pose the articulated GLBs on the render clock. Only the actor owns combat and movement.
const ChaserBatch = preload("res://game/world/bestiary/chaser_batch.gd")
const Fx = preload("res://game/world/heroes/hero_fx.gd")
const ENAMEL = preload("res://game/world/bestiary/enamel.gdshader")
const MODELS := {
	&"charger": preload("res://game/world/bestiary/charger.glb"),
	&"shooter": preload("res://game/world/bestiary/shooter.glb"),
	&"moth": preload("res://game/world/bestiary/moth.glb"),
	&"brute": preload("res://game/world/bestiary/brute.glb"),
	&"shell": preload("res://game/world/bestiary/shell.glb"),
	&"gatekeeper": preload("res://game/world/bestiary/gatekeeper.glb"),
	&"lamplord": preload("res://game/world/bestiary/lamplord.glb"),
}
const HEIGHTS := {&"chaser": 0.83, &"charger": 0.94, &"shooter": 1.07, &"moth": 1.08,
	&"brute": 0.97, &"shell": 0.94, &"gatekeeper": 1.54, &"lamplord": 1.82}
const ROSE := Color("#ff2f45")
const AMBER := Color("#ff9229")
const VIOLET := Color("#bc66ff")
const SALT := Color("#80f8ff")

@export var species: StringName = &"chaser"
var crowd: ChaserBatch
var pose := Vector4.ZERO
var expression := Vector2(0.0, 0.5)
var _actor: Node3D
var _model: Node3D
var _paint: ShaderMaterial
var _left: Node3D
var _right: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _head: Node3D
var _glow: MeshInstance3D
var _trail: CPUParticles3D
var _previous := Vector3.INF
var _time := 0.0
var _phase := 0.0
var _speed := 0.0
var _power := 0.0
var _last_hp := -1
var _hurt := 0.0
var _frozen := false
var _rage := false
var _raised := 0.0
var _swing := 0.0
var _closed := 0.0
var _flame := 0.0
var _last_shell := -1
var _city_cast := 0.0
var _city_sweep := 0.0
var _clock_angle := INF
var _strike := 0.0
var _slam_remaining := 0.0
var _impact_id := 0


func height() -> float:
	return float(HEIGHTS[species]) * scale.y


func contact() -> void:
	if _strike <= 0.0:
		_strike = 1.0


# Optional tail of a co-op enemy row. The base warning, aim and shell states are already replicated.
func capture_motion(row: Array) -> void:
	if species == &"gatekeeper":
		row.append_array([_actor._circle_left, _swing, _impact_id])
	elif _strike > 0.0:
		row.append(_strike)


func sync_motion(row: Array, start: int) -> void:
	if species == &"gatekeeper" and row.size() >= start + 3:
		_slam_remaining = row[start]
		if row[start + 1] > _swing + 0.4:
			nova()
		_swing = row[start + 1]
		if row[start + 2] != _impact_id:
			impact()
			_impact_id = row[start + 2]
	elif row.size() > start:
		_strike = row[start]


func _ready() -> void:
	_actor = get_parent_node_3d()
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_time = fmod(_actor.entity_id * 2.39, TAU)
	if species == &"chaser":
		return
	_model = MODELS[species].instantiate()
	_paint = Fx.material(ENAMEL)
	_paint.set_shader_parameter("brush_map", preload("res://game/world/bestiary/brushing.png"))
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = _paint
	add_child(_model)
	_left = _model.get_node("ArmL")
	_right = _model.get_node("ArmR")
	_head = _model.get_node_or_null("Head")
	_leg_l = _model.get_node_or_null("LegL")
	_leg_r = _model.get_node_or_null("LegR")
	match species:
		&"charger":
			_trail = Fx.motes(_model, 32, ROSE, true)
			_trail.position = Vector3(0, 0.53, -0.29)
			_glow = Fx.glow(_head, 0.86, ROSE)
			_glow.position = Vector3(0, 0.18, 0.21)
		&"shooter":
			_glow = Fx.glow(_model.get_node("Orb"), 0.67, VIOLET, true)
		&"moth":
			_glow = Fx.glow(_model, 1.1, AMBER)
			_glow.position = Vector3(0, 0.38, 0.1)
		&"brute":
			_glow = Fx.glow(_model, 0.82, ROSE)
			_glow.position = Vector3(0, 0.51, 0.21)
		&"shell":
			_glow = Fx.glow(_model, 1.38, SALT)
			_glow.position = Vector3(0, 0.60, 0.13)
			_glow.material_override.set_shader_parameter("power", .63)
		&"gatekeeper":
			_glow = Fx.glow(_model.get_node("Heart"), 0.84, AMBER, true)
			_trail = Fx.motes(_model, 45, AMBER, true)
			_trail.position.y = 0.18
			_enrage(false)
		&"lamplord":
			_glow = Fx.glow(_left.get_node("Lantern"), 0.83, VIOLET, true)
			_glow.position.y = -0.2
			Fx.glow(_model.get_node("Heart"), 0.46, ROSE)


func _process(delta: float) -> void:
	var point := _actor.global_position
	var travel := point.distance_to(_previous) if _previous.is_finite() else 0.0
	_previous = point
	var hp: int = _actor.health
	if hp < _last_hp:
		_hurt = 1.0
	_last_hp = hp
	if _hurt > 0.0:
		if _paint:
			_paint.set_shader_parameter("hurt", _hurt * 0.83)
		_hurt = maxf(0.0, _hurt - delta * 10.0)
		if _paint and _hurt == 0.0:
			_paint.set_shader_parameter("hurt", 0.0)
	var frozen: bool = _actor.status.freeze_ticks > 0
	if _frozen != frozen:
		_frozen = frozen
		if _paint:
			_paint.set_shader_parameter("frost", 1.0 if frozen else 0.0)
		if _trail != null:
			_trail.emitting = false
	if frozen:
		return
	_time += delta
	_speed = lerpf(_speed, travel / maxf(delta, 0.001), 1.0 - exp(-delta * 18.0))
	var run := smoothstep(0.08, 1.52, _speed)
	_phase = fmod(_phase + minf(travel / scale.x, delta * 5.3) * 5.4, TAU)
	var step := sin(_phase) * run
	var breath := sin(3.2 * _time)
	_strike = maxf(_strike - delta * 1.8, 0.0)
	var lunge := sin(PI * smoothstep(0.36, 1.0, _strike))
	# Use the same paused clock as the walk cycle. No blinking during attack cues.
	var blink := absf(fmod(_time, 4.73) - 1.85)
	expression.x = (1.0 - smoothstep(.012, .094, blink)) * (1.0 - _power) * (1.0 - lunge)
	expression.y = .5 + .46 * tanh(sin(_time * 1.84) * 3.0) * (1.0 - run) * (1.0 - _power)
	if species == &"chaser":
		pose = Vector4(step, breath, lunge, 0.087 * sin(_time * 2.8))
		return
	_paint.set_shader_parameter("expression", expression)
	_model.position.y = absf(step) * 0.038
	_model.rotation.z = -step * 0.038
	_model.rotation.x = -0.12 * _hurt
	if _leg_l:
		_leg_l.rotation.x = step * 0.58
		_leg_r.rotation.x = -step * 0.58
	match species:
		&"charger":
			_charge(step, delta)
		&"shooter":
			_aim(step, breath, delta)
		&"moth":
			_flutter(breath, delta)
		&"brute":
			_head.rotation.x = -0.29 + breath * 0.062
			_model.rotation.z = -0.091 * step
			_left.rotation.x = -step * 0.38 - 0.055 * breath
			_right.rotation.x = step * 0.38 - 0.055 * breath - 1.17 * lunge
			_model.rotation.y = -0.23 * lunge
			_glow.scale = Vector3.ONE * (0.66 + 0.21 * breath + 0.5 * lunge)
		&"shell":
			_scuttle(step, delta)
			_left.rotation.y = 0.54 * lunge
			_right.rotation.y = -0.54 * lunge
		&"gatekeeper":
			_guard(step, breath, delta)
		&"lamplord":
			_conduct(breath, delta)


func _charge(step: float, delta: float) -> void:
	# Both the host and replicas display the same warning mesh before a rush.
	var warned: bool = _actor.get_node("Warning").visible
	_power = move_toward(_power, 1.0 if warned else 0.0, delta * (2.4 if warned else 5.0))
	_trail.emitting = _speed > 5.0
	_head.rotation.x = -0.27 + 0.51 * _power + 0.035 * sin(_time * 22.0)
	var ripple := 0.022 + 0.05 * _power + 0.011 * absf(step)
	_paint.set_shader_parameter("bend", Vector3(sin(_time * 6.0), cos(_time * 8.0), 0) * ripple)
	_left.rotation.x = -step * 0.67 + sin(24.0 * _time) * 0.31 * _power
	_right.rotation.x = step * 0.67
	_model.rotation.x += 0.14 * _power
	_glow.visible = _power > 0.0 or _trail.emitting
	_glow.scale = Vector3.ONE * (0.65 + 0.59 * _power)
	_paint.set_shader_parameter("flare", _power)


func _aim(step: float, breath: float, delta: float) -> void:
	var aiming: bool = _actor.get_node("AimMark").visible
	_power = move_toward(_power, 1.0 if aiming else 0.0, delta * (2.6 if aiming else 12.0))
	_head.rotation.x = -0.43 + 0.32 * _power + 0.051 * breath
	_head.rotation.z = .11 * sin(_time * 2.1) * (1.0 - _power)
	_head.rotation.y = (expression.y - .5) * .19
	_paint.set_shader_parameter("bend", Vector3(0, -.026 * _power, .035 * sin(_time*4.7) - .065 * _power))
	_left.rotation.x = -0.41 * _power - 0.15 * step
	_right.rotation.x = -0.41 * _power + 0.15 * step
	var orb: Node3D = _model.get_node("Orb")
	orb.position.y = 0.32 + 0.019 * breath + 0.09 * _power
	orb.position.z = 0.333 + 0.078 * _power
	orb.rotation = Vector3(_time * 3.4, 0, _time * 4.2)
	orb.scale = Vector3.ONE * (0.72 + 0.97 * _power)
	_paint.set_shader_parameter("flare", _power)


func _flutter(breath: float, delta: float) -> void:
	var armed: bool = _actor.get_node("ExplosionWarning").visible
	_power = move_toward(_power, 1.0 if armed else 0.0, delta * 2.4)
	_flame = fmod(_flame + delta * (21.0 + _power * 19.0), TAU)
	_model.position.y = 0.11 + 0.058 * breath
	_model.position.z = 0.24
	_model.rotation.x -= 0.58
	_model.rotation.z += .065 * sin(_time * 3.2)
	_left.rotation.y = 0.58 * sin(_flame)
	_right.rotation.y = -_left.rotation.y
	# Wing tips lag the leading edges by a quarter stroke.
	_paint.set_shader_parameter("bend", Vector3(0, .024 * sin(_flame), .088 * cos(_flame)))
	var pulse := 0.67 + 0.33 * sin(_flame)
	_glow.scale = Vector3.ONE * (0.56 + _power * (0.71 + pulse))
	_paint.set_shader_parameter("flare", _power * pulse * 2.7)


func _scuttle(step: float, delta: float) -> void:
	var state: int = _actor.state
	var open: bool = state == _actor.State.OPEN
	var sealed: bool = state == _actor.State.ARMORED
	var warning: bool = state == _actor.State.WARNING
	if state != _last_shell:
		if open:
			_burst(SALT, 16, 1.0)
		_last_shell = state
	_closed = move_toward(_closed, 1.0 if sealed else (-1.0 if open else 0.0), delta * 5.8)
	var tilt := 0.095 if warning else 0.0
	var angle := 0.22 - 0.22 * _closed + 0.58 * maxf(-_closed, 0.0) + tilt * sin(_time * 17.0)
	_model.get_node("ShellL").rotation.z = angle
	_model.get_node("ShellR").rotation.z = -angle
	_model.get_node("Charm").visible = not open
	_left.rotation.x = sin(_time * 7.0) * 0.28
	_right.rotation.x = -_left.rotation.x
	_model.rotation.z = step * 0.083
	_model.rotation.x += .046 * sin(_time * 4.8) * (1.0 - absf(_closed))
	_glow.visible = sealed or warning
	_glow.scale = Vector3.ONE * (0.85 if sealed else 0.6 + 0.38 * sin(14.0 * _time))
	_paint.set_shader_parameter("frost", 0.35 if sealed else 0.0)


func _enrage(active: bool) -> void:
	_rage = active
	_paint.set_shader_parameter("rage", 1.0 if active else 0.0)
	if active:
		_burst(AMBER, 34, 2.0)
	if species == &"gatekeeper":
		for node in ["Head/EyeL", "Head/EyeR", "ArmL/CracksL", "ArmR/CracksR", "Nimbus"]:
			_model.get_node(node).visible = active
		(_glow.material_override as ShaderMaterial).set_shader_parameter("tint", ROSE if active else AMBER)


func _guard(step: float, breath: float, delta: float) -> void:
	if _rage != _actor.enraged:
		_enrage(_actor.enraged)
	var slam: bool = _actor.get_node("CircleWarning").visible
	var charge: bool = _actor.get_node("Warning").visible
	_raised = move_toward(_raised, 1.0 if slam else 0.0, delta * (1.85 if slam else 10.5))
	# Start the downswing just before contact without changing the simulation's clock.
	_slam_remaining = maxf(_slam_remaining - delta, 0.0)
	var remaining := maxf(_actor._circle_left, _slam_remaining)
	if slam and remaining > 0.0:
		_raised = minf(_raised, remaining * 7.5)
	_power = move_toward(_power, 1.0 if charge else 0.0, delta * 3.4)
	_swing = maxf(0.0, _swing - 2.0 * delta)
	_trail.emitting = _speed > 5.0
	var lift := smoothstep(0.0, 1.0, _raised)
	_head.rotation.x = -0.29 + 0.045 * breath + 0.14 * _power
	_left.rotation.x = -2.55 * lift - step * 0.35 - 0.43 * _power
	_right.rotation.x = -2.55 * lift + step * 0.35 - 0.43 * _power
	_left.rotation.z = -0.1 * lift - _swing * 0.6
	_right.rotation.z = -_left.rotation.z
	_model.rotation.x += 0.24 * _power - 0.125 * lift
	_model.get_node("Nimbus").rotation.z = _time * 0.45 + _swing * 1.5
	_model.get_node("Nimbus").scale = Vector3.ONE * (1.0 + 0.38 * _swing)
	_glow.scale = Vector3.ONE * (0.63 + 0.07 * breath + lift + _swing)
	_paint.set_shader_parameter("flare", lift + _power + _swing)


func nova() -> void:
	_swing = 1.0
	_burst(VIOLET, 25, 2.3)


func impact() -> void:
	_impact_id += 1
	_burst(AMBER, 27, 2.1)


func city_pose(cast: float, sweep: float, gap: Vector3) -> void:
	_city_cast = cast
	_city_sweep = sweep
	if gap.is_zero_approx():
		_clock_angle = INF
	else:
		_clock_angle = atan2(gap.z, gap.x) + rotation.y + _actor.rotation.y


func _conduct(breath: float, delta: float) -> void:
	if _rage != _actor.enraged:
		_enrage(_actor.enraged)
	_power = move_toward(_power, _city_cast, 3.8 * delta)
	var angle := -1.57 * _power + 0.068 * breath
	_left.rotation.z = angle
	var billow := .045 * sin(_time * 2.5 - .73)
	_paint.set_shader_parameter("bend", Vector3(.03*sin(_time*2.5), .04*_power, .048*breath - .07*_power))
	_model.get_node("CapeL").rotation.z = 0.66 * angle - billow
	_model.get_node("CapeR").rotation.z = -0.56 * angle + billow
	_left.get_node("Lantern").rotation.z = -angle + sin(_time * 4.2) * 0.11
	_right.rotation = Vector3(-0.27 * _power, -_city_sweep, 0.95 * _power - 0.055 * breath)
	_model.position.y = 0.078 + sin(2.5 * _time) * 0.055 + 0.055 * _power
	_head.rotation = Vector3(-0.39 + 0.04 * breath, 0.12 * breath, 0.062)
	var dial: Node3D = _model.get_node("Dial")
	dial.rotation.x = lerp_angle(dial.rotation.x, PI * 0.5 if _clock_angle != INF else -0.16, minf(1.0, delta * 8.0))
	dial.rotation.z = _clock_angle if _clock_angle != INF else 0.14 * breath
	dial.scale = Vector3.ONE * (1.0 + _power * 0.25 + (0.24 if _rage else 0.0))
	_glow.scale = Vector3.ONE * (0.91 + 0.18 * breath + _power)
	_paint.set_shader_parameter("flare", _power)
	_paint.set_shader_parameter("armor", 1.0 if _actor.armored else 0.0)


func vanish() -> void:
	if crowd != null and is_visible_in_tree():
		crowd.burst(global_position + Vector3.UP * height() * 0.45)
	elif species == &"moth":
		_burst(AMBER, 22, 2.2)
	elif species in [&"gatekeeper", &"lamplord"]:
		_burst(VIOLET, 45, 2.5)
		_burst(AMBER, 32, 1.7)
	else:
		_burst(SALT if species == &"shell" else ROSE, 7, 0.93)


func _burst(color: Color, count: int, strength: float) -> void:
	if not _model or not is_visible_in_tree():
		return
	# Parent transient shards outside Enemies so they survive their owner and never enter hit queries.
	var stage := _actor.get_parent().get_parent() as Node3D
	if not stage:
		return
	var sparks := Fx.motes(stage, count, color, false)
	sparks.global_position = global_position + Vector3.UP * height() * 0.45
	sparks.initial_velocity_max *= strength
	sparks.spread = 130.0
	sparks.scale_amount_max = strength
	sparks.finished.connect(sparks.queue_free)
	sparks.emitting = true
