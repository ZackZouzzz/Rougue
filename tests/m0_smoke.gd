extends SceneTree
## Run with Godot --headless --fixed-fps 60 --script res://tests/m0_smoke.gd.

const ARENA_HALF_SIZE := Vector3(8.64, 0.0, 4.8)
const EXPECTED_SPEED := 2.0
const GROUND_TOLERANCE := 0.005
const RUN_CONTAINER := ^"RunContainer"
const START_BUTTON := ^"UI/MainMenu/Entrance/Pages/home/main"
const RETURN_BUTTON := ^"UI/RunHUD/Margin/Row/ReturnToMenu"
const OVERLAY_RETURN := ^"UI/RunOverlay/Center/Panel/Actions/ExitRow/ReturnToMenu"
const DifficultyConfig = preload("res://game/content/combat_config.gd")

var _failures := 0


func _initialize() -> void:
	node_added.connect(_isolate_profile)
	_verify.call_deferred()


# The mixer runs in real time even when a fixed-FPS suite unloads a map in milliseconds.
func _finalize() -> void:
	OS.delay_msec(140)


func _isolate_profile(node: Node) -> void:
	if node.name == &"App" and "profile_path" in node:
		node.profile_path = "user://smoke-profile-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
		_use_normal_difficulty(node)


func _use_normal_difficulty(app: Node) -> void:
	# The milestone suites exercise the full combat and loadout rules.
	app.ready.connect(app.select_difficulty.bind(DifficultyConfig.NORMAL), CONNECT_ONE_SHOT)


func _verify() -> void:
	var scene_path: String = ProjectSettings.get_setting("application/run/main_scene")
	if change_scene_to_file(scene_path) != OK:
		push_error("M0: cannot load the configured main scene")
		quit(1)
		return
	await scene_changed
	await process_frame

	var run_container := current_scene.get_node_or_null(RUN_CONTAINER)
	var start_button := current_scene.get_node_or_null(START_BUTTON) as Button
	var return_button := current_scene.get_node_or_null(RETURN_BUTTON) as Button
	if not _check(run_container != null and start_button != null and return_button != null,
			"Main scene exposes the run container and both buttons"):
		quit(1)
		return

	var straight_distance := 0.0
	for round_index in range(3):
		_check(run_container.get_child_count() == 0 and start_button.is_visible_in_tree(),
			"Round %d: menu is visible and no run is loaded" % (round_index + 1))
		_click_button(start_button)
		await physics_frame
		var run := run_container.get_node_or_null(^"Run")
		var player := run_container.get_node_or_null(^"Run/Player") as CharacterBody3D
		var camera := run_container.get_node_or_null(^"Run/Camera3D") as Camera3D
		if not _check(run_container.get_child_count() == 1 and run != null
				and player != null and camera != null,
				"Round %d: start creates one run, a 3D player and a camera" % (round_index + 1)):
			quit(1)
			return
		var run_ref: WeakRef = weakref(run)
		run.get_node("Enemies").enabled = false
		_check(run.find_children("Player", "CharacterBody3D", true, false).size() == 1,
			"Round %d: exactly one player" % (round_index + 1))
		_check(player.position.is_zero_approx() and return_button.is_visible_in_tree(),
			"Round %d: center spawn and return button" % (round_index + 1))

		if round_index == 0:
			_verify_camera(camera, player.global_position)

		var camera_start_x := camera.global_position.x
		if round_index == 1:
			await _hold_keys([KEY_D, KEY_W], 60)
			var distance := Vector2(player.position.x, player.position.z).length()
			_check(player.position.x > 0.0 and player.position.z < 0.0
				and absf(distance - straight_distance) < 0.02 * straight_distance,
				"60 ticks diagonal: %.3f units, straight: %.3f units" % [distance, straight_distance])
		else:
			await _hold_keys([KEY_D], 60)
			straight_distance = player.position.x
			_check(absf(straight_distance - EXPECTED_SPEED) < 0.01
				and absf(player.position.z) <= GROUND_TOLERANCE,
				"Round %d: 60 ticks of D moved %.3f units along X" % [round_index + 1, straight_distance])
		_check(absf(player.position.y) <= GROUND_TOLERANCE,
			"Round %d: movement stays at ground height" % (round_index + 1))
		if round_index == 0:
			_check(camera.global_position.x > camera_start_x,
				"Camera follows horizontal movement")

		if round_index == 2:
			await _verify_walls(player)
		_click_button(return_button)
		await process_frame
		await process_frame
		_check(run_ref.get_ref() == null and run_container.get_child_count() == 0,
			"Round %d: return frees the run" % (round_index + 1))

	print("M0 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _verify_camera(camera: Camera3D, center: Vector3) -> void:
	_check(camera.is_current() and camera.projection == Camera3D.PROJECTION_ORTHOGONAL
		and camera.rotation_degrees.x < -10.0 and camera.rotation_degrees.x > -80.0,
		"Active camera uses a tilted orthographic view")

	var projected_center := camera.unproject_position(center)
	var projected_right := camera.unproject_position(center + Vector3.RIGHT) - projected_center
	var projected_forward := camera.unproject_position(center + Vector3.FORWARD) - projected_center
	_check(projected_right.x > 0.0 and absf(projected_right.y) < 0.1
		and projected_forward.y < 0.0 and absf(projected_forward.x) < 0.1,
		"D and W move screen-right and screen-up under the tilted camera")


func _verify_walls(player: CharacterBody3D) -> void:
	var sides := {
		KEY_A: Vector3.LEFT,
		KEY_D: Vector3.RIGHT,
		KEY_W: Vector3.FORWARD,
		KEY_S: Vector3.BACK,
	}
	for key: Key in sides:
		player.position = Vector3.ZERO
		await _hold_keys([key], 300)
		var direction: Vector3 = sides[key]
		var edge := ARENA_HALF_SIZE.dot(direction.abs())
		var reached := player.position.dot(direction)
		_check(reached > edge - 0.25 and reached < edge
			and player.position.cross(direction).length() <= GROUND_TOLERANCE and player.is_on_wall(),
			"%s stops at wall: %.3f units from center (edge %.2f)" %
			[OS.get_keycode_string(key), reached, edge])


# Traverse the visible menu hierarchy with the same input as the target.
func _navigate_to(control: Control, click: Callable) -> void:
	var menu = current_scene.entrance
	if control.is_visible_in_tree() or not menu.is_visible_in_tree() or not menu.is_ancestor_of(control):
		return
	if menu.page != "home":
		click.call(menu.actions["back_" + menu.page])
	for key in menu.pages:
		if key != "home" and menu.pages[key].is_ancestor_of(control):
			click.call(menu.actions[key])
			break
	_check(control.is_visible_in_tree(), "Reached menu control " + control.name)


func _click_button(button: Button) -> void:
	_navigate_to(button, _click_button)
	var position := button.get_global_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = position
		event.global_position = position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)


func _hold_keys(keys: Array[Key], ticks: int) -> void:
	await physics_frame
	for key in keys:
		_send_key(key, true)
	Input.flush_buffered_events()
	for tick in range(ticks):
		await physics_frame
	for key in keys:
		_send_key(key, false)
	Input.flush_buffered_events()


func _send_key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)


func _check(condition: bool, message: String) -> bool:
	if condition:
		print("PASS | ", message)
	else:
		_failures += 1
		push_error("FAIL | " + message)
	return condition
