extends "res://game/world/chaser.gd"

signal shot_requested(origin: Vector3, direction: Vector3)

const FIRE_RANGE := 4.5
const RETREAT_RANGE := 2.2
const WINDUP := 0.52
const COOLDOWN := 2.2

@onready var _aim_mark: MeshInstance3D = $AimMark

var _cooldown := 0.6
var _windup := 0.0
var _aim := Vector3.FORWARD


func chase(target: Vector3, delta: float) -> bool:
	var offset := target - position
	offset.y = 0.0
	var distance := offset.length()
	_cooldown = maxf(0.0, _cooldown - delta)
	if _windup > 0.0:
		_advance_hit_flash(delta)
		_windup -= delta
		if _windup <= 0.0:
			_aim_mark.hide()
			shot_requested.emit(position, _aim)
			_cooldown = COOLDOWN
	elif distance <= FIRE_RANGE and _cooldown == 0.0:
		_advance_hit_flash(delta)
		_aim = offset.normalized() if not offset.is_zero_approx() else basis.z
		rotation.y = atan2(_aim.x, _aim.z)
		_windup = WINDUP
		_aim_mark.show()
	elif distance > FIRE_RANGE:
		super.chase(target, delta)
	elif distance < RETREAT_RANGE and not offset.is_zero_approx():
		super.chase(position - offset.normalized() * RETREAT_RANGE, delta)
	else:
		_advance_hit_flash(delta)
	return false
