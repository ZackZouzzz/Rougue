extends Node3D

signal guards_requested(station_position: Vector3, activation_order: int)

const LampStation = preload("res://game/world/lamp_station.gd")
const STATION_SCENE: PackedScene = preload("res://game/world/lamp_station.tscn")

const PLACE_RADIUS := 0.48
const FIELD_RADIUS := 1.20
const CARRY_PICKUP_BONUS := 0.48

@export var charge_seconds: float = 8.0
@export var station_positions := PackedVector3Array([Vector3(3.65, 0.0, -0.85)])

@onready var lamp: Node3D = $Lamp
@onready var field: MeshInstance3D = $Lamp/Field

var stations: Array[LampStation] = []
var station: LampStation
var carrying := true
var charging := false
var near_station := false
var aligned := false
var lit_count := 0
var lit: bool:
	get:
		return not stations.is_empty() and lit_count == stations.size()
var charged_ticks: int:
	get:
		return station.charged_ticks
	set(value):
		station.charged_ticks = value
		station.update_display(required_ticks())
var _activation_count := 0


func _ready() -> void:
	for index in station_positions.size():
		var altar := STATION_SCENE.instantiate() as LampStation
		altar.position = station_positions[index]
		if station_positions.size() > 1:
			altar.display_name = "%d 号灯台" % (index + 1)
		add_child(altar)
		stations.append(altar)
		altar.update_display(required_ticks())
	station = stations[0]


func advance(player_position: Vector3, toggle_lamp: bool, participants: Array[Vector3] = [],
		shared_field: bool = false) -> void:
	if toggle_lamp:
		carrying = not carrying
		if not carrying:
			lamp.position = player_position
	if carrying:
		lamp.position = player_position + Vector3(0.29, 0.38, 0.04)
		station = _nearest_unlit(player_position)
	else:
		for altar in stations:
			if _within(lamp.position, altar.position, PLACE_RADIUS):
				station = altar
				break
	field.visible = not carrying and not lit

	near_station = _within(player_position, station.position, PLACE_RADIUS)
	aligned = not carrying and _within(lamp.position, station.position, PLACE_RADIUS)
	var occupied := _within(player_position, lamp.position, FIELD_RADIUS)
	if shared_field:
		occupied = participants.any(func(point: Vector3) -> bool: return _within(point, lamp.position, FIELD_RADIUS))
	charging = aligned and not station.lit and occupied
	if not charging:
		return

	if not station.guards_summoned:
		station.guards_summoned = true
		_activation_count += 1
		guards_requested.emit(station.position, _activation_count)
	station.charged_ticks += 1
	if station.charged_ticks >= required_ticks():
		station.lit = true
		lit_count += 1
		charging = false
	station.update_display(required_ticks())


func required_ticks() -> int:
	return ceili(charge_seconds * Engine.physics_ticks_per_second)


func _nearest_unlit(player_position: Vector3) -> LampStation:
	var nearest := station
	var best := INF
	for altar in stations:
		var offset := altar.position - player_position
		var distance := Vector2(offset.x, offset.z).length_squared()
		if not altar.lit and distance < best:
			nearest = altar
			best = distance
	return nearest


func _within(a: Vector3, b: Vector3, radius: float) -> bool:
	return Vector2(a.x - b.x, a.z - b.z).length_squared() <= radius * radius
