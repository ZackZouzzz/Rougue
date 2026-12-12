extends "res://game/world/charger.gd"

const CIRCLE_RADIUS := 1.1
const CIRCLE_REACH := 5.1
const CIRCLE_WINDUP := 1.0
const CIRCLE_RECOVERY := 0.95

@onready var _circle: MeshInstance3D = $CircleWarning

var _circle_next := false
var _circle_left := 0.0
var _circle_recovery_left := 0.0


func chase(target: Vector3, delta: float) -> bool:
	if _circle_left > 0.0:
		_advance_hit_flash(delta)
		_circle_left = maxf(0.0, _circle_left - delta)
		if _circle_left <= 0.000001:
			_circle_left = 0.0
			_circle.hide()
			_circle_recovery_left = CIRCLE_RECOVERY
			var offset := target - _circle.global_position
			return Vector2(offset.x, offset.z).length_squared() <= CIRCLE_RADIUS * CIRCLE_RADIUS
		return false
	if _circle_recovery_left > 0.0:
		_advance_hit_flash(delta)
		_circle_recovery_left -= delta
		return false

	var pursuing := phase == Phase.PURSUE
	if pursuing and _circle_next and position.distance_squared_to(target) <= CIRCLE_REACH * CIRCLE_REACH:
		_advance_hit_flash(delta)
		_circle_next = false
		_circle_left = CIRCLE_WINDUP
		_circle.global_position = target + Vector3.UP * 0.058
		_circle.show()
		return false
	var hit := super.chase(target, delta)
	if pursuing and phase == Phase.WARNING:
		_circle_next = true
	return hit
