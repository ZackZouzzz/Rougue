extends "res://game/world/chaser.gd"

enum Phase { PURSUE, WARNING, CHARGING, RECOVER }

const Arena = preload("res://game/world/graybox_arena.gd")
const Config = preload("res://game/content/combat_config.gd")
const RECOVERY_SECONDS := 0.85

@export var hit_radius := 0.42
@export var body_clearance := 0.20

@onready var _warning: MeshInstance3D = $Warning
@onready var _warning_mesh: PlaneMesh = _warning.mesh

var phase := Phase.PURSUE
var can_charge: Callable
var arena_half_size := Arena.HALF_SIZE
var _phase_left := 0.0
var _distance_left := 0.0
var _heading := Vector3.FORWARD
var _pursuit_mask: int
var _charge_rule: Dictionary = {}
var _charge_cooldown := 0.0
var _charge_damage := 0


func configure(id: StringName, rule: Dictionary, health_multiplier: float) -> void:
	super.configure(id, rule, health_multiplier)
	_charge_rule = rule.get("chargeConfig", {})
	_charge_damage = contact_damage


func _ready() -> void:
	super._ready()
	_pursuit_mask = collision_mask


func chase(target: Vector3, delta: float) -> bool:
	_charge_cooldown = maxf(0.0, _charge_cooldown - delta)
	if phase == Phase.PURSUE:
		var toward := target - position
		toward.y = 0.0
		if (_charge_cooldown <= 0.0 and not navigation_waypoint.is_finite()
				and toward.length_squared() <= pow(float(_charge_rule.triggerRange), 2)
				and (not can_charge.is_valid() or can_charge.call())):
			_charge_cooldown = float(_charge_rule.cooldown)
			_begin_warning(toward)
			return false
		return _pursue(target, delta)
	_advance_charge(delta)
	return false


func _advance_charge(delta: float) -> void:
	match phase:
		Phase.WARNING:
			_phase_left -= delta
			if _phase_left <= 0.000001:
				phase = Phase.CHARGING
				collision_mask = _charge_mask()
				_warning.hide()
			else:
				_refresh_warning()
		Phase.CHARGING:
			_charge(delta)
		Phase.RECOVER:
			_phase_left -= delta
			if _phase_left <= 0.000001:
				phase = Phase.PURSUE


func interrupt_attack() -> void:
	if phase == Phase.WARNING or phase == Phase.CHARGING:
		_end_charge()


func _begin_warning(toward: Vector3) -> void:
	phase = Phase.WARNING
	_phase_left = float(_charge_rule.telegraphDuration)
	_heading = toward.normalized() if not toward.is_zero_approx() else basis.z
	rotation.y = atan2(_heading.x, _heading.z)
	_distance_left = minf(float(_charge_rule.chargeDistance), _distance_to_wall())
	begin_area_attack()
	_refresh_warning()


func _charge_mask() -> int:
	var mask := _pursuit_mask & ~4
	return mask | BridgeShield.COLLISION_LAYER if config_id == Config.CHARGER else mask


func _refresh_warning() -> void:
	# Keep physical travel intact so the charge still collides with and breaks a shield.
	var length := minf(_distance_left, _distance_to_wall())
	if length > 0.0:
		var space := get_world_3d().direct_space_state
		var origin := global_position + Vector3.UP * 0.21
		var ray := PhysicsRayQueryParameters3D.create(origin, origin + _heading * length, _charge_mask())
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			length = origin.distance_to(hit.position)
		# A capsule can strike a corner even when the centre line misses it.
		var collider := $Collider as CollisionShape3D
		var sweep := PhysicsShapeQueryParameters3D.new()
		sweep.shape = collider.shape
		sweep.transform = collider.global_transform
		sweep.collision_mask = _charge_mask()
		sweep.motion = _heading * length
		var fraction := space.cast_motion(sweep)
		if fraction.size() == 2 and fraction[1] < 1.0:
			length = minf(length, length * fraction[1] + (collider.shape as CapsuleShape3D).radius)
	display_charge_warning(length)


func visible_warning_length() -> float:
	return _warning_mesh.size.y if _warning.visible else 0.0


func display_charge_warning(length: float) -> void:
	_warning.visible = length > 0.0
	if _warning.visible and not _warning_mesh.size.is_equal_approx(Vector2(hit_radius * 2.0, length)):
		_warning_mesh.size = Vector2(hit_radius * 2.0, length)
		_warning.position.z = length * 0.5


func _distance_to_wall() -> float:
	var limit := arena_half_size - Vector2.ONE * body_clearance
	var x_edge := limit.x if _heading.x > 0.0 else -limit.x
	var z_edge := limit.y if _heading.z > 0.0 else -limit.y
	var x := (x_edge - position.x) / _heading.x if not is_zero_approx(_heading.x) else INF
	var z := (z_edge - position.z) / _heading.z if not is_zero_approx(_heading.z) else INF
	return maxf(0.0, minf(x, z))


func _charge(delta: float) -> void:
	var from := position
	var travel := minf(float(_charge_rule.chargeSpeed) * status.speed_factor() * delta, _distance_left)
	var collision := move_and_collide(_heading * travel) if travel > 0.0 else null
	area_attack_requested.emit(self, from, position, hit_radius, _charge_damage, 0.0)
	_distance_left -= travel
	if collision != null and config_id == Config.CHARGER:
		var shield := collision.get_collider() as BridgeShield
		if shield != null:
			shield.break_on_charge()
	if collision != null or _distance_left <= 0.000001:
		_end_charge()


func _end_charge() -> void:
	_warning.hide()
	phase = Phase.RECOVER
	_phase_left = RECOVERY_SECONDS
	collision_mask = _pursuit_mask
