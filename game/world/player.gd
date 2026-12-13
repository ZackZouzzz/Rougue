extends CharacterBody3D

const Heroes = preload("res://game/content/hero_catalog.gd")
const Config = preload("res://game/content/combat_config.gd")
const LampObjective = preload("res://game/world/lamp_objective.gd")

@export var move_speed: float = 2.0

@onready var _visual: Node3D = $Mage
@onready var _cloak: MeshInstance3D = $Mage/Cloak
@onready var _boost_glow: MeshInstance3D = $BoostGlow

var boost_until_tick := 0
var boost_ready_tick := 0
var _hurt_material := StandardMaterial3D.new()
var _outfit_material: StandardMaterial3D
var _boost_factor := 1.0
var _boost_ticks := 0
var _cooldown_ticks := 0
var _downed := false
var hero_id := Heroes.LAMPLIGHTER
var impulse := Vector3.ZERO
var walked_out := false


func _ready() -> void:
	_hurt_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hurt_material.albedo_color = Color("#ffd1a8")


func apply_movement(direction: Vector2, objective: LampObjective, tick: int, delta: float) -> void:
	var heading := direction.limit_length()
	var speed := move_speed * (_boost_factor if tick < boost_until_tick else 1.0)
	var intended_velocity := Vector3(heading.x, 0.0, heading.y) * speed
	var can_cross := (hero_id == Heroes.NIGHTWATCH and tick >= boost_ready_tick
		and not objective.carrying and not heading.is_zero_approx())
	var before := position
	var inside := can_cross and objective.contains(before)
	var is_pushed := not impulse.is_zero_approx()
	velocity = intended_velocity + impulse
	move_and_slide()
	walked_out = not heading.is_zero_approx() and objective.contains(before) and not objective.contains(position) and (
		not is_pushed or not objective.contains(before + intended_velocity * delta))
	if is_pushed:
		impulse = impulse.move_toward(Vector3.ZERO, 22.0 * delta)
	if not heading.is_zero_approx():
		_visual.rotation.y = atan2(heading.x, heading.y)
	# Both samples use the same deployed field. When pushed, input itself must cross the edge.
	if (can_cross and inside != objective.contains(position)
			and (not is_pushed or inside != objective.contains(before + intended_velocity * delta))):
		boost_until_tick = tick + _boost_ticks + 1
		boost_ready_tick = tick + _cooldown_ticks
	update_boost_glow(tick)


func update_boost_glow(tick: int) -> void:
	var glowing := tick < boost_until_tick and not _downed
	if _boost_glow.visible != glowing:
		_boost_glow.visible = glowing


func set_hero(id: StringName) -> void:
	hero_id = id
	if id == Heroes.NIGHTWATCH:
		var ability := Config.hero_ability(id)
		_boost_factor = maxf(1.0, float(ability.get("moveSpeedMultiplier", 1.45)))
		_boost_ticks = maxi(1, ceili(float(ability.get("durationSeconds", 2.0)) * Engine.physics_ticks_per_second))
		_cooldown_ticks = maxi(_boost_ticks + 1, ceili(float(ability.get("cooldownSeconds", 5.0))
			* Engine.physics_ticks_per_second))
	var tint: Color = Heroes.definition(id).cloak_tint
	_outfit_material = null
	if tint != Color.WHITE:
		_outfit_material = _cloak.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
		_outfit_material.albedo_color = tint
	set_hurt_flash(false)


func set_hurt_flash(visible_flash: bool) -> void:
	var material := _hurt_material if visible_flash else _outfit_material
	if _cloak.material_override != material:
		_cloak.material_override = material


func set_downed(downed: bool) -> void:
	if _downed == downed:
		return
	_downed = downed
	_visual.scale.y = 0.45 if downed else 1.0
	if downed:
		_boost_glow.hide()
