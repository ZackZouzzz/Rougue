extends Node3D

signal guards_requested(station_position: Vector3)

const PLACE_RADIUS := 0.48
const FIELD_RADIUS := 1.20
const CARRY_PICKUP_BONUS := 0.48

@export var charge_seconds: float = 8.0

@onready var station: Node3D = $Station
@onready var lamp: Node3D = $Lamp
@onready var field: MeshInstance3D = $Lamp/Field
@onready var station_light: MeshInstance3D = $Station/Crystal
@onready var _crown: MeshInstance3D = $Station/Crown

var carrying := true
var charging := false
var lit := false
var near_station := false
var aligned := false
var charged_ticks := 0
var _guards_requested := false


func advance(player_position: Vector3, toggle_lamp: bool) -> void:
	if lit:
		return
	if toggle_lamp:
		carrying = not carrying
		if not carrying:
			lamp.position = player_position
	if carrying:
		lamp.position = player_position + Vector3(0.29, 0.38, 0.04)
	field.visible = not carrying

	near_station = _within(player_position, station.position, PLACE_RADIUS)
	aligned = not carrying and _within(lamp.position, station.position, PLACE_RADIUS)
	charging = aligned and _within(player_position, lamp.position, FIELD_RADIUS)
	if not charging:
		return

	if not _guards_requested:
		_guards_requested = true
		guards_requested.emit(station.position)
	charged_ticks += 1
	if charged_ticks >= required_ticks():
		lit = true
		charging = false
		station_light.material_override = _crown.material_override


func required_ticks() -> int:
	return ceili(charge_seconds * Engine.physics_ticks_per_second)


func _within(a: Vector3, b: Vector3, radius: float) -> bool:
	return Vector2(a.x - b.x, a.z - b.z).length_squared() <= radius * radius
