extends SceneTree
## Fixed-step touch replay. Routes 0/1 and 2/3 are opposite directions on two ellipses.
## Route 4 follows route 0 until 90 seconds, then steers to the lamp and taps Place.
const Run = preload("res://game/run/run.gd")
var seed_id := int(OS.get_environment("ROUGUE_CIRCLE_SEED")) if OS.has_environment("ROUGUE_CIRCLE_SEED") else 9413
var failures := 0
var profile := "user://trial-circle-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var captures := OS.get_environment("ROUGUE_CIRCLE_CHECK")

func _initialize() -> void:
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = profile
			node._use_touch = true
		if node is Run:
			node.run_seed = seed_id)
	_play.call_deferred()

func _check(ok: bool, msg: String) -> void:
	if not ok:
		push_error(msg)
		failures += 1

func _touch(id: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = id
	e.pressed = down
	e.position = p
	root.push_input(e,true)

func _tap(button: Control) -> void:
	for i in 3:
		await process_frame
	var p := button.get_global_rect().get_center()
	_touch(1,p,true)
	_touch(1,p,false)
	for i in 3:
		await process_frame

func _play() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	await _tap(app.entrance.main)
	var run := app.active_run as Run
	_check(run.simple_mode and run.time_limit_seconds == 180 and run.run_seed == seed_id,"Start easy")
	var origin: Vector2 = app.touch_controls._move_center()
	var route := int(OS.get_environment("ROUGUE_CIRCLE_ROUTE"))
	var placed := -1
	var first_pick := -1
	var samples := []
	var crowd := 0
	var picks := 0
	var resumed := 0
	var next := 1800
	_touch(0,origin + Vector2.RIGHT * 55,true)
	while run.outcome == Run.Outcome.ACTIVE and run.elapsed_ticks <= 10800:
		if paused:
			if run.progression.offer_id == 0:
				_check(false, "Unexpected pause")
				break
			var tick := run.elapsed_ticks
			if first_pick < 0:
				first_pick = tick
			for i in 12:
				await process_frame
			_check(run.elapsed_ticks == tick,"Clock continued")
			await _tap(app.upgrade_cards[0])
			picks += 1
			if not paused and run.touch_movement.length() > 0.7:
				resumed += 1
			if paused:
				_check(false,"Draft did not close")
				break
		var angle := run.elapsed_ticks / 60.0 * (0.86 if route in [0, 1, 4] else 0.71)
		if route % 2 == 1:
			angle = -angle
		var target := Vector2(5.2*cos(angle),3.45*sin(angle)) if route in [0, 1, 4] else Vector2(6.9*cos(angle),3.75*sin(angle))
		if route == 4 and run.elapsed_ticks >= 5400:
			var lamp := run.objective.station.position
			target = Vector2(lamp.x,lamp.z)
			if run.objective.carrying and run.objective.near_station and placed < 0:
				var button: Vector2 = app.touch_controls._lamp_center()
				_touch(2,button,true)
				_touch(2,button,false)
				placed = run.elapsed_ticks
				print("Placed via lamp button at ",placed)
			if not run.objective.carrying:
				target += Vector2(cos(angle*2),sin(angle*2))*1.3
		var pos := run._player.position
		crowd += run._director.get_child_count()
		var drag := InputEventScreenDrag.new()
		drag.index = 0
		drag.position = origin + (target-Vector2(pos.x,pos.z)).normalized()*55.0
		root.push_input(drag,true)
		if run.elapsed_ticks >= next:
			samples.append(run.health.current_health)
			if not captures.is_empty() and DisplayServer.get_name() != "headless" and next in [3600,9000]:
				root.get_texture().get_image().save_png(captures.path_join("circle-%d.png" % next))
			next += 1800
		await physics_frame
	_touch(0,origin,false)
	await process_frame
	print("CIRCLE ", JSON.stringify({"seed": seed_id, "route": route, "ticks": run.elapsed_ticks,
		"hp": run.health.current_health, "kills": run.defeated_count, "drafts": picks, "first": first_pick,
		"resumed": resumed, "hp30": samples, "crowd": snappedf(float(crowd) / run.elapsed_ticks, 0.01),
		"outcome": Run.Outcome.keys()[run.outcome]}))
	if route == 4:
		_check(placed >= 0 and run.outcome == Run.Outcome.WON, "Return to light")
	else:
		_check(run.outcome in [Run.Outcome.TIMED_OUT, Run.Outcome.DEFEATED], "No auto-win")
	_check(picks>0 and resumed==picks and run.progression.equipped_spells()==[Run.RunSetup.Config.FIRE],"Held stick or fireball")
	if app.overlay_return.is_visible_in_tree():
		await _tap(app.overlay_return)
		_check(app.active_run==null and app.entrance.visible,"Menu after trial")
		await _tap(app.entrance.main)
		_check(app.active_run != null and app.active_run.simple_mode and app.active_run.elapsed_ticks<60,"Fresh second start")
		app._return_to_menu()
		await process_frame
	else:
		_check(false,"No result")
	var directory := profile.get_basename() + "-runs"
	if DirAccess.dir_exists_absolute(directory):
		for file in DirAccess.get_files_at(directory):
			DirAccess.remove_absolute(directory.path_join(file))
		DirAccess.remove_absolute(directory)
	for file in [profile, profile + ".bak"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	print("Circle trial finished with ",failures," failure(s).")
	quit(int(failures>0))
