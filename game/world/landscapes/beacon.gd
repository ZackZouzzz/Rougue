extends Node3D

const Model = preload("res://game/world/landscapes/beacon.glb")
const Fx = preload("res://game/world/heroes/hero_fx.gd")
const Paint = preload("res://game/world/landscapes/pigment.gdshader")
const Swirl = preload("res://game/world/landscapes/swirl.webp")

const Station = preload("res://game/world/lamp_station.gd")
@onready var station := get_parent() as Station
var jewel: MeshInstance3D
var aura: MeshInstance3D
var light := OmniLight3D.new()
var pigment := Fx.material(Paint)
var _phase := 0.
var _state := -1


func _ready() -> void:
	name = "LanternPlinth"
	for child in ["Base", "Crown", "Column"]:
		station.get_node(child).hide()
	station.get_node("Crystal").layers = 0
	station.get_node("Name").position.y = 1.16
	var rig := Model.instantiate()
	add_child(rig)
	jewel = rig.get_node("Jewel")
	pigment.set_shader_parameter("noise_tex", Swirl)
	pigment.set_shader_parameter("rock", preload("res://game/world/terrain/basalt.png"))
	jewel.material_override = pigment
	rig.get_node("Octagon").material_override = pigment
	aura = Fx.glow(self, 1.63, Color("#ff961c"), true)
	light.position.y = .83
	light.omni_range = 2.64
	light.omni_attenuation = .96
	light.light_color = Color("#ff9628")
	add_child(light)
	_phase = station.position.x
	_process(0.)


func _process(delta: float) -> void:
	_phase += delta
	jewel.rotation.y = _phase*.88
	jewel.position.y = .65+.053*sin(_phase*2.23)
	aura.position.y = jewel.position.y
	var state := 0 if station.locked else (3 if station.lit else (2 if station.submerged else 1))
	jewel.visible = not station.extinguished
	if _state == state:
		return
	var ignited := state == 3 and _state >= 0
	_state = state
	aura.visible = state > 0
	light.light_color = Color("#77deff") if state==2 else Color("#ff9628")
	light.light_energy = [0., 1.21, .49, 2.54][state]
	pigment.set_shader_parameter("power", [.0,.7,.34,1.45][state])
	aura.material_override.set_shader_parameter("power", [.0,.65,.26,1.12][state])
	aura.material_override.set_shader_parameter("tint", light.light_color)
	if ignited:
		# An upward flare leaves the ground free for telegraphs and objective rings.
		var flare := Fx.glow(self, 2.35, Color("#ffce68"), true)
		flare.material_override.set_shader_parameter("power", 1.64)
		flare.position.y = jewel.position.y
		var ignition := create_tween().set_parallel()
		ignition.tween_property(flare, "position:y", 1.5, .78).set_trans(Tween.TRANS_SINE)
		ignition.tween_property(flare.material_override, "shader_parameter/power", 0., .78).from(1.64)
		ignition.tween_property(light, "omni_range", 2.64, .85).from(4.1)
		ignition.chain().tween_callback(flare.queue_free)
