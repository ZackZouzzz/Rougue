extends Control

const Lang = preload("res://game/ui/language.gd")

signal movement_changed(direction: Vector2)
signal lamp_pressed

const JOYSTICK_RADIUS := 59.0
const DEAD_ZONE := 0.13
const FULL_SPEED := 0.80
const LAMP_RADIUS := 46.0
const INSET := 32.0
const PANEL := Color(0.045, 0.076, 0.087, 0.82)
const EDGE := Color(0.50, 0.69, 0.70, 0.9)
const GOLD := Color(1.0, 0.82, 0.47)

var _move_finger := -1
var _lamp_finger := -1
var _direction := Vector2.ZERO
var _carrying := true


func set_playing(playing: bool, keep_joystick: bool) -> void:
	visible = playing
	if not playing:
		_lamp_finger = -1
		if not keep_joystick:
			clear_touches()
			return
	_update_movement()


func clear_touches() -> void:
	_move_finger = -1
	_lamp_finger = -1
	_set_direction(Vector2.ZERO)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		clear_touches()


func set_carrying(value: bool) -> void:
	if _carrying != value:
		_carrying = value
		queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if _handle_touch(event):
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == _move_finger:
		_move_at(get_global_transform_with_canvas().affine_inverse() * event.position)
		get_viewport().set_input_as_handled()


func _handle_touch(event: InputEventScreenTouch) -> bool:
	if not event.pressed or event.canceled:
		if event.index == _move_finger:
			_move_finger = -1
			_set_direction(Vector2.ZERO)
			return true
		if event.index == _lamp_finger:
			_lamp_finger = -1
			queue_redraw()
			return true
		return false

	if not is_visible_in_tree():
		return false
	var point := get_global_transform_with_canvas().affine_inverse() * event.position
	if _lamp_finger == -1 and point.distance_to(_lamp_center()) <= LAMP_RADIUS + 10.0:
		_lamp_finger = event.index
		lamp_pressed.emit()
		queue_redraw()
		return true
	if _move_finger == -1 and point.distance_to(_move_center()) <= JOYSTICK_RADIUS + 23.0:
		_move_finger = event.index
		_move_at(point)
		return true
	return false


func _move_at(point: Vector2) -> void:
	var offset := (point - _move_center()) / JOYSTICK_RADIUS
	var strength := clampf(inverse_lerp(DEAD_ZONE, FULL_SPEED, offset.length()), 0.0, 1.0)
	_set_direction(offset.normalized() * strength)


func _set_direction(value: Vector2) -> void:
	_direction = value
	_update_movement()


func _update_movement() -> void:
	movement_changed.emit(_direction if is_visible_in_tree() else Vector2.ZERO)
	queue_redraw()


func _move_center() -> Vector2:
	return Vector2(INSET + JOYSTICK_RADIUS, size.y - INSET - JOYSTICK_RADIUS)


func _lamp_center() -> Vector2:
	return size - Vector2(INSET + LAMP_RADIUS, INSET + LAMP_RADIUS)


func _draw() -> void:
	var move_center := _move_center()
	draw_circle(move_center, JOYSTICK_RADIUS, PANEL, true, -1.0, true)
	draw_arc(move_center, JOYSTICK_RADIUS, 0.0, TAU, 48, EDGE, 2.0, true)
	var knob := move_center + _direction * (JOYSTICK_RADIUS - 21.0)
	draw_circle(knob, 23.0, EDGE, true, -1.0, true)
	draw_circle(knob, 18.0, Color(0.19, 0.34, 0.36), true, -1.0, true)

	var lamp_center := _lamp_center()
	var fill := Color(0.31, 0.23, 0.11, 0.95) if _lamp_finger != -1 else PANEL
	draw_circle(lamp_center, LAMP_RADIUS, fill, true, -1.0, true)
	draw_arc(lamp_center, LAMP_RADIUS, 0.0, TAU, 48, GOLD, 2.0, true)
	var caption := Lang.t("放灯") if _carrying else Lang.t("收灯")
	var font := get_theme_default_font()
	var text_width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	draw_string(font, lamp_center + Vector2(-text_width * 0.5, 7.0), caption,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 22, GOLD)
