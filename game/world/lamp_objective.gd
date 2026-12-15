extends Node3D

const Lang = preload("res://game/ui/language.gd")

signal guards_requested(station_position: Vector3, station_number: int)
signal halfway_reached(lamp_position: Vector3)
signal recalled(previous_position: Vector3)
signal station_lit(station: LampStation)
signal refracted(point: Vector3)

const LampStation = preload("res://game/world/lamp_station.gd")
const STATION_SCENE: PackedScene = preload("res://game/world/lamp_station.tscn")
const Config = preload("res://game/content/combat_config.gd")
const HeroRig = preload("res://game/world/heroes/hero_rig.gd")
const Fx = preload("res://game/world/heroes/hero_fx.gd")

const PLACE_RADIUS := 0.48
const CARRY_PICKUP_BONUS := 0.48
const FLAME_HIT_RADIUS := 0.22

@export var charge_seconds: float = 8.0
@export var station_positions := PackedVector3Array([Vector3(3.65, 0.0, -0.85)])

@onready var lamp: Node3D = $Lamp
@onready var lantern: Node3D = $Lamp/Lantern
@onready var field: MeshInstance3D = $Lamp/Field
var _holder: HeroRig

var stations: Array[LampStation] = []
var station: LampStation
var carrying := true
# A forced drop cannot authorize a recall echo.
var manual_placement := 0
var charging := false
var near_station := false
var field_radius := 0.0
var _time_ticks := 0
var _next_refract_tick := 0
var placement_refracted := false
var aligned := false
var lit_count := 0
var first_charge_station := 0
var _pending_wave: LampStation
var charge_interruptions := 0
var replica_charge_ticks := 0
var lit: bool:
	get:
		return not stations.is_empty() and lit_count == stations.size()
var charged_ticks: int:
	get:
		return station.charged_ticks
	set(value):
		station.charged_ticks = value
		station.update_display(required_ticks())


func _ready() -> void:
	process_priority = 1
	lantern.get_node("Frame").material_override = Fx.material(Fx.PIGMENT)
	var glass := Fx.material(Fx.PIGMENT)
	glass.set_shader_parameter("radiance", 0.96)
	lantern.get_node("Glass").material_override = glass
	Fx.glow(lantern, 1.0, Color("#ff932c")).position.y = 0.12
	set_radius_bonus(0.0)
	for index in station_positions.size():
		var altar := STATION_SCENE.instantiate() as LampStation
		altar.position = station_positions[index]
		if station_positions.size() > 1:
			altar.display_name = Lang.t("%d 号灯台") % (index + 1)
		add_child(altar)
		stations.append(altar)
		altar.update_display(required_ticks())
	station = stations[0]


func set_holder(rig: HeroRig) -> void:
	if is_instance_valid(_holder) and _holder != rig:
		_holder.holding = false
	_holder = rig
	if _holder != null:
		_holder.holding = carrying


func _process(_delta: float) -> void:
	# Follow the animated hand without shifting the gameplay origin of the lamp or its field.
	if carrying and is_instance_valid(_holder):
		lantern.global_basis = Basis(Vector3.UP, _holder.global_rotation.y).scaled(Vector3.ONE * 0.92)
		lantern.global_position = _holder.grip.global_position - Vector3.UP * 0.268
	else:
		var height := 0.04
		if aligned:
			height = 0.72 if lamp.position.distance_to(station.position) < 0.26 else 0.15
		lantern.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.32), Vector3.UP * height)


func advance(player_position: Vector3, toggle_lamp: bool, participants: Array[Vector3] = [],
		shared_field: bool = false) -> void:
	var was_charging := charging
	_time_ticks += 1
	if toggle_lamp:
		placement_refracted = false
		carrying = not carrying
		if carrying:
			recalled.emit(lamp.position)
		else:
			manual_placement = _time_ticks
			lamp.position = player_position
	_update_placement(player_position)
	var occupied := _within(player_position, lamp.position, field_radius)
	if shared_field:
		occupied = participants.any(func(point: Vector3) -> bool: return _within(point, lamp.position, field_radius))
	charging = aligned and not station.locked and not station.submerged and not station.lit and occupied
	if not charging:
		if was_charging:
			charge_interruptions += 1
		return

	if first_charge_station == 0 or not station.guards_summoned:
		var station_number := stations.find(station) + 1
		if first_charge_station == 0:
			first_charge_station = station_number
		if not station.guards_summoned:
			station.guards_summoned = true
			guards_requested.emit(station.position, station_number)
	add_charge(station, 1)


# A field pickup belongs to its original station even if the lantern has moved.
func add_charge(target: LampStation, ticks: int) -> void:
	if target.lit or target.locked or target.submerged or ticks <= 0:
		return
	var required := required_ticks()
	var previous_ticks := target.charged_ticks
	target.charged_ticks = mini(required, previous_ticks + ticks)
	if not target.halfway_reached and previous_ticks * 2 < required and target.charged_ticks * 2 >= required:
		target.halfway_reached = true
		if target == station and charging:
			halfway_reached.emit(lamp.position)
		elif target.charged_ticks < required:
			# A bonus can cross halfway outside the circle. Save the pulse for re-entry.
			_pending_wave = target
	elif _pending_wave == target and target == station and charging:
		_pending_wave = null
		halfway_reached.emit(lamp.position)
	if target.charged_ticks >= required:
		target.lit = true
		lit_count += 1
		if target == station:
			charging = false
		station_lit.emit(target)
	target.update_display(required)


func drop_carried_lamp(point: Vector3) -> void:
	if carrying:
		placement_refracted = false
		carrying = false
		manual_placement = 0
		lamp.position = point
		_update_placement(point)


func _update_placement(player_position: Vector3) -> void:
	if carrying:
		lamp.position = player_position + Vector3(0.29, 0.38, 0.04)
		station = _recommended_station(player_position)
	else:
		for altar in stations:
			if _within(lamp.position, altar.position, PLACE_RADIUS):
				station = altar
				break
	update_field_display()
	near_station = _within(player_position, station.position, PLACE_RADIUS)
	aligned = not carrying and _within(lamp.position, station.position, PLACE_RADIUS)


func required_ticks() -> int:
	return replica_charge_ticks if replica_charge_ticks > 0 else ceili(charge_seconds * Engine.physics_ticks_per_second)


func set_radius_bonus(bonus: float) -> void:
	var radius := float(Config.lantern().baseRadius) * (1.0 + bonus)
	if field_radius != radius:
		field_radius = radius
		update_field_display()


func update_field_display() -> void:
	field.scale = Vector3(field_radius, 1.0, field_radius)
	field.visible = not carrying


func contains(point: Vector3) -> bool:
	return not carrying and _within(point, lamp.position, field_radius)


func intersects(from: Vector3, to: Vector3, radius: float) -> bool:
	if carrying:
		return false
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var center := Vector2(lamp.position.x, lamp.position.z)
	var nearest := a if a.is_equal_approx(b) else Geometry2D.get_closest_point_to_segment(center, a, b)
	return nearest.distance_squared_to(center) <= radius * radius


func try_refract() -> bool:
	if carrying or _time_ticks < _next_refract_tick:
		return false
	_next_refract_tick = _time_ticks + ceili(float(Config.lantern().refractCooldown) * Engine.physics_ticks_per_second)
	placement_refracted = true
	refracted.emit(lamp.position)
	return true


func _recommended_station(player_position: Vector3) -> LampStation:
	var first_unlit: LampStation
	for altar in stations:
		if altar.lit:
			continue
		if _within(altar.position, player_position, PLACE_RADIUS):
			return altar
		if first_unlit == null and not altar.locked:
			first_unlit = altar
	return first_unlit if first_unlit != null else station


func _within(a: Vector3, b: Vector3, radius: float) -> bool:
	return Vector2(a.x - b.x, a.z - b.z).length_squared() <= radius * radius
