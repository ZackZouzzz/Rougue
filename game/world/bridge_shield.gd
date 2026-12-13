extends StaticBody3D

signal broken(point: Vector3)

const COLLISION_LAYER := 16
const HALF_WIDTH := 0.55

var active := false


func set_active(value: bool) -> void:
	if active == value:
		return
	active = value
	visible = value
	collision_layer = COLLISION_LAYER if value else 0


func intercepts(from: Vector3, target: Vector3) -> bool:
	if not active:
		return false
	var center := global_position
	var a := Vector2(from.x, from.z)
	var b := Vector2(target.x, target.z)
	return Geometry2D.segment_intersects_segment(a, b,
		Vector2(center.x, center.z - HALF_WIDTH), Vector2(center.x, center.z + HALF_WIDTH)) != null


func break_on_charge() -> void:
	if active:
		set_active(false)
		broken.emit(global_position)
