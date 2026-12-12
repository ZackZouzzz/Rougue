extends "res://tests/m4_1_smoke.gd"


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	app._use_touch = true
	_click_button(app.get_node(FULL_BUTTON) as Button)
	await process_frame
	var run := app.active_run as Run
	var controls: Control = app.touch_controls
	var center: Vector2 = controls._move_center()

	_touch(0, center, true)
	_drag(0, center + Vector2.RIGHT * 57.0)
	await _wait_ticks(6)
	_check(run.touch_movement.x > 0.7, "Joystick drives continuous movement")

	run.progression.grant_experience(8)
	await _wait_ticks(3)
	var stopped := run._player.position
	_check(paused and not controls.visible and run.touch_movement.is_zero_approx(), "Upgrade holds movement and hides the joystick")
	_choose_card_with_touch(app)
	await process_frame
	_check(paused and run.progression.level == 2, "Second finger chooses while the movement finger stays held")
	_drag(0, center + Vector2.DOWN * 57.0)
	_choose_card_with_touch(app)
	await _wait_ticks(6)
	_check(not paused and run.progression.level == 3, "Overflow offers resume after the final card")
	_check(run.touch_movement.y > 0.7 and run._player.position.z > stopped.z, "Held joystick resumes in its updated direction")

	run.progression.grant_experience(7)
	await _wait_ticks(3)
	_touch(0, center + Vector2.DOWN * 57.0, false)
	_choose_card_with_touch(app)
	await _wait_ticks(6)
	_check(not paused and run.touch_movement.is_zero_approx(), "A finger lifted during a card stays released")

	_touch(0, center + Vector2.RIGHT * 57.0, true)
	await _wait_ticks(3)
	var lamp: Vector2 = controls._lamp_center()
	_touch(1, lamp, true)
	_touch(1, lamp, false)
	await _wait_ticks(3)
	_check(not run.objective.carrying and run.touch_movement.x > 0.7, "Second finger can still drop the lamp while moving")
	app._set_view(app.View.PAUSED)
	app._resume()
	_check(run.touch_movement.is_zero_approx(), "Manual pause clears the touch")

	print("Android touch smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _choose_card_with_touch(app: Node) -> void:
	var position: Vector2 = app.upgrade_cards[0].get_global_rect().get_center()
	_touch(1, position, true)
	_touch(1, position, false)


func _touch(index: int, point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = down
	root.push_input(event, true)


func _drag(index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	root.push_input(event, true)
