extends CharacterBody3D

const Heroes = preload("res://game/content/hero_catalog.gd")
const Config = preload("res://game/content/combat_config.gd")
const LampObjective = preload("res://game/world/lamp_objective.gd")
const HeroRig = preload("res://game/world/heroes/hero_rig.gd")

@export var move_speed: float = 2.0

@onready var rig: HeroRig = $Mage
@onready var _boost_glow: MeshInstance3D = $BoostGlow
@onready var _guard_ring: MeshInstance3D = $Protection

var boost_until_tick := 0
var boost_ready_tick := 0
var sprint_until_tick := 0
var sprint_ready_tick := 0
var _sprint_factor := 1.0
var _boost_factor := 1.0
var _boost_ticks := 0
var _cooldown_ticks := 0
var _downed := false
var hero_id := Heroes.LAMPLIGHTER
var impulse := Vector3.ZERO
var walked_out := false
var entered_field := false
var left_field := false
var _bubble: MeshInstance3D
var trail_position := Vector3.INF


func _ready() -> void:
	rig.equip(hero_id)


func apply_movement(direction: Vector2, objective: LampObjective, tick: int, delta: float, skill_speed := 1.0) -> void:
	var heading := direction.limit_length()
	var factor := _boost_factor if tick < boost_until_tick else 1.0
	if tick < sprint_until_tick:
		factor = maxf(factor, _sprint_factor)
	var speed := move_speed * factor * skill_speed
	var intended_velocity := Vector3(heading.x, 0.0, heading.y) * speed
	var can_cross := (hero_id == Heroes.NIGHTWATCH and tick >= boost_ready_tick
		and not objective.carrying and not heading.is_zero_approx())
	var before := position
	var inside := can_cross and objective.contains(before)
	var is_pushed := not impulse.is_zero_approx()
	velocity = intended_velocity + impulse
	move_and_slide()
	# A short, smoothed trail lets the pack follow a turn without predicting the exit.
	if not trail_position.is_finite() or trail_position.distance_squared_to(position) > 6.25:
		trail_position = position
	else:
		trail_position = trail_position.lerp(position, minf(delta / 0.7, 1.0))
	walked_out = not heading.is_zero_approx() and objective.contains(before) and not objective.contains(position) and (
		not is_pushed or not objective.contains(before + intended_velocity * delta))
	if hero_id == Heroes.TIDEKEEPER:
		var voluntary := not is_pushed and not heading.is_zero_approx() and not objective.carrying
		left_field = voluntary and walked_out
		entered_field = voluntary and not objective.contains(before) and objective.contains(position)
	if is_pushed:
		impulse = impulse.move_toward(Vector3.ZERO, 22.0 * delta)
	if not heading.is_zero_approx():
		rig.rotation.y = atan2(heading.x, heading.y)
	# Both samples use the same deployed field. When pushed, input itself must cross the edge.
	if (can_cross and inside != objective.contains(position)
			and (not is_pushed or inside != objective.contains(before + intended_velocity * delta))):
		boost_until_tick = tick + _boost_ticks + 1
		boost_ready_tick = tick + _cooldown_ticks
	update_boost_glow(tick)


func start_emergency_sprint(tick: int) -> void:
	if _downed or tick < sprint_ready_tick:
		return
	var rule := Config.emergency_sprint()
	var hz := Engine.physics_ticks_per_second
	_sprint_factor = float(rule.moveSpeedMultiplier)
	# Damage resolves after movement, so the first boosted step is on the next tick.
	sprint_until_tick = tick + 1 + roundi(float(rule.durationSeconds) * hz)
	sprint_ready_tick = tick + roundi(float(rule.cooldownSeconds) * hz)
	update_boost_glow(tick)


func update_boost_glow(tick: int) -> void:
	var glowing := tick < maxi(boost_until_tick, sprint_until_tick) and not _downed
	rig.boosted = glowing
	if _boost_glow.visible != glowing:
		_boost_glow.visible = glowing


func show_shield(visible_now: bool) -> void:
	if visible_now and _bubble == null:
		_bubble = MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.47
		sphere.height = 0.98
		var shell := ShaderMaterial.new()
		shell.shader = preload("res://game/combat/tide_barrier.gdshader")
		sphere.material = shell
		_bubble.mesh = sphere
		_bubble.position.y = 0.41
		_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_bubble)
	if _bubble != null:
		_bubble.visible = visible_now


func set_hero(id: StringName) -> void:
	hero_id = id
	if id == Heroes.NIGHTWATCH:
		var ability := Config.hero_ability(id)
		_boost_factor = maxf(1.0, float(ability.get("moveSpeedMultiplier", 1.45)))
		_boost_ticks = maxi(1, ceili(float(ability.get("durationSeconds", 2.0)) * Engine.physics_ticks_per_second))
		_cooldown_ticks = maxi(_boost_ticks + 1, ceili(float(ability.get("cooldownSeconds", 5.0))
			* Engine.physics_ticks_per_second))
	rig.equip(id)
	set_protection(0)


func set_protection(ticks: int) -> void:
	rig.hurt(ticks % 10 > 4)
	_guard_ring.visible = ticks > 0
	if ticks > 0:
		var seconds := minf(1.2, float(ticks) / Engine.physics_ticks_per_second)
		_guard_ring.scale = Vector3.ONE * (1.12 + 0.28 * seconds)


func set_downed(downed: bool) -> void:
	if _downed == downed:
		return
	_downed = downed
	rig.downed = downed
	if downed:
		sprint_until_tick = 0
		rig.boosted = false
		_boost_glow.hide()
