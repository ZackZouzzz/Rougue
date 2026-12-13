extends "res://game/world/chaser.gd"

const WINDUP := 0.52
const Projectile = preload("res://game/combat/straight_projectile.gd")
const RANGE_BAND := 0.55

@onready var _aim_mark: MeshInstance3D = $AimMark
@onready var _aim_lane: MeshInstance3D = $AimLane

var _ranged: Dictionary
var _cooldown := 0.6
var _windup := 0.0
var _aim := Vector3.FORWARD
var hold_position := false


func configure(id: StringName, rule: Dictionary, health_multiplier: float) -> void:
	super.configure(id, rule, health_multiplier)
	_ranged = rule.rangedConfig


func chase(target: Vector3, delta: float) -> bool:
	var offset := target - position
	offset.y = 0.0
	var distance := offset.length()
	var preferred := float(_ranged.preferredRange)
	_cooldown = maxf(0.0, _cooldown - delta)
	if _windup > 0.0:
		_advance_hit_flash(delta)
		_windup -= delta
		if _windup <= 0.000001:
			_windup = 0.0
			show_aim(false, 0.0)
			hostile_shot_requested.emit(position, _aim, float(_ranged.projectileSpeed),
				int(_ranged.projectileDamage), &"ranged_projectile")
		else:
			_refresh_aim()
		return false
	if (distance <= preferred + RANGE_BAND and _cooldown <= 0.000001
			and (not hold_position or _has_clear_shot(target))):
		_advance_hit_flash(delta)
		_aim = offset.normalized() if distance > 0.000001 else basis.z
		rotation.y = atan2(_aim.x, _aim.z)
		_windup = float(_ranged.get("telegraphDuration", WINDUP))
		_cooldown = float(_ranged.fireCooldown)
		_refresh_aim()
		return false
	if hold_position:
		_advance_hit_flash(delta)
		return false
	if navigation_waypoint.is_finite():
		return _pursue(target, delta)
	if distance > preferred + RANGE_BAND:
		return _pursue(target, delta)
	var away := -offset.normalized() if distance > 0.000001 else -basis.z
	if distance < preferred - RANGE_BAND:
		return _pursue(position + away, delta)
	var tangent := away.rotated(Vector3.UP, PI / 2.0 if entity_id % 2 == 0 else -PI / 2.0)
	_pursue(position + tangent, delta)
	rotation.y = atan2(offset.x, offset.z)
	return false


func _refresh_aim() -> void:
	var length := float(_ranged.projectileSpeed) * Projectile.HOSTILE_TRAVEL_SECONDS
	var origin := global_position + Vector3.UP * 0.21
	# Hostile shots pass over water and past the bridge shield, but hit solid rock.
	var ray := PhysicsRayQueryParameters3D.create(origin, origin + _aim * length, 1)
	ray.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		length = origin.distance_to(hit.position)
	show_aim(true, length)


func show_aim(active: bool, length: float) -> void:
	_aim_mark.visible = active
	_aim_lane.visible = active and length > 0.0
	if _aim_lane.visible:
		_aim_lane.scale.z = length
		_aim_lane.position.z = length * 0.5


func aim_length() -> float:
	return _aim_lane.scale.z if _aim_lane.visible else 0.0


func _has_clear_shot(target: Vector3) -> bool:
	var height := Vector3.UP * 0.21
	var query := PhysicsRayQueryParameters3D.create(global_position + height, target + height, 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func interrupt_attack() -> void:
	if _windup > 0.0:
		_windup = 0.0
		show_aim(false, 0.0)
