extends "res://game/world/chaser.gd"

enum Phase { PURSUE, WARNING, CHARGING, RECOVER }

const Arena = preload("res://game/world/graybox_arena.gd")
const TRIGGER_RANGE := 2.9
const LINE_LENGTH := 3.7
const WARNING_SECONDS := 0.85
const RECOVERY_SECONDS := 0.85
const CHARGE_SPEED := 8.0
@export var hit_radius := 0.42
@export var body_clearance := 0.20

@onready var _warning: MeshInstance3D = $Warning
@onready var _warning_mesh: PlaneMesh = _warning.mesh

var phase := Phase.PURSUE
var arena_half_size := Arena.HALF_SIZE
var _phase_left := 0.0
var _distance_left := 0.0
var _heading := Vector3.FORWARD
var _connected := false
var _pursuit_mask: int


func _ready() -> void:
	super._ready()
	_pursuit_mask = collision_mask


func chase(target: Vector3, delta: float) -> bool:
	match phase:
		Phase.PURSUE:
			var toward := target - position
			toward.y = 0.0
			if toward.length_squared() <= TRIGGER_RANGE * TRIGGER_RANGE:
				_advance_hit_flash(delta)
				_begin_warning(toward)
			else:
				super.chase(target, delta)
		Phase.WARNING:
			_advance_hit_flash(delta)
			_phase_left -= delta
			if _phase_left <= 0.0:
				phase = Phase.CHARGING
				collision_mask = 1
				_warning.hide()
		Phase.CHARGING:
			_advance_hit_flash(delta)
			return _charge(target, delta)
		Phase.RECOVER:
			_advance_hit_flash(delta)
			_phase_left -= delta
			if _phase_left <= 0.0:
				phase = Phase.PURSUE
	return false


func _begin_warning(toward: Vector3) -> void:
	phase = Phase.WARNING
	_phase_left = WARNING_SECONDS
	_heading = toward.normalized() if not toward.is_zero_approx() else basis.z
	rotation.y = atan2(_heading.x, _heading.z)
	_distance_left = minf(LINE_LENGTH, _distance_to_wall())
	_connected = false
	_warning_mesh.size = Vector2(hit_radius * 2.0, maxf(0.01, _distance_left))
	_warning.position.z = _distance_left * 0.5
	_warning.show()


func _distance_to_wall() -> float:
	var limit := arena_half_size - Vector2.ONE * body_clearance
	var x_edge := limit.x if _heading.x > 0.0 else -limit.x
	var z_edge := limit.y if _heading.z > 0.0 else -limit.y
	var x := (x_edge - position.x) / _heading.x if not is_zero_approx(_heading.x) else INF
	var z := (z_edge - position.z) / _heading.z if not is_zero_approx(_heading.z) else INF
	return maxf(0.0, minf(x, z))


func _charge(target: Vector3, delta: float) -> bool:
	var from := Vector2(position.x, position.z)
	var travel := minf(CHARGE_SPEED * status.speed_factor() * delta, _distance_left)
	var collision := move_and_collide(_heading * travel) if travel > 0.0 else null
	var to := Vector2(position.x, position.z)
	var player := Vector2(target.x, target.z)
	var nearest := from if from.is_equal_approx(to) else Geometry2D.get_closest_point_to_segment(player, from, to)
	var hit := not _connected and nearest.distance_squared_to(player) <= hit_radius * hit_radius
	if hit:
		_connected = true
	_distance_left -= travel
	if collision != null or _distance_left <= 0.0:
		phase = Phase.RECOVER
		_phase_left = RECOVERY_SECONDS
		collision_mask = _pursuit_mask
	return hit
