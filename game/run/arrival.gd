extends RefCounted
## A short establishing shot. All timing belongs to this run, including pause.

const Setup = preload("res://game/run/run_setup.gd")
const DURATION := 1.2
# Focus X/Z and vertical size at 16:9.
const SHOTS := {
	Setup.WASTELAND: Vector3(0, -2.64, 16.0),
	Setup.FERRY: Vector3(0, -.81, 12.5),
	Setup.MINE: Vector3(0, -.53, 13.5),
	Setup.SALT: Vector3(0, -1.1, 14.15),
	Setup.CITY: Vector3(0, -1.31, 15.4),
	Setup.CAVERN: Vector3(-9.8, -.94, 10.4),
}

var elapsed := 0.0
var _camera: Camera3D
var _size: float
var _pose: Transform3D
var _wide: Transform3D
var _shot: Vector3


func _init(camera: Camera3D, level: StringName) -> void:
	_camera = camera
	_pose = camera.transform
	_size = camera.size
	_shot = SHOTS[level]
	var pitch := -51.0 if level == Setup.CAVERN else -44.0
	if level == Setup.WASTELAND:
		pitch = -34.0
	var axis := Basis(Vector3.RIGHT, deg_to_rad(pitch))
	_wide = Transform3D(axis, Vector3(_shot.x, 0, _shot.y) + axis.z * 17.0)
	advance(0, false)


func advance(delta: float, skip: bool) -> bool:
	elapsed += delta
	if skip or elapsed >= DURATION:
		_camera.transform = _pose
		_camera.size = _size
		return true
	var viewport := _camera.get_viewport().get_visible_rect().size
	var framing := clampf(16.0 / 9.0 * viewport.y / maxf(viewport.x, 1.0), 1.0, 1.25)
	var t := smoothstep(.18, DURATION, elapsed)
	_camera.transform = _wide.interpolate_with(_pose, t)
	_camera.size = lerpf(_shot.z * framing, _size, t)
	return false
