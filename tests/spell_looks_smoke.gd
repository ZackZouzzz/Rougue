extends "res://tests/battle_spells_smoke.gd"
## Run with a rendering driver and --fixed-fps 60. Set SPELL_FRAMES to a
## directory for optional inspection of real combat at the normal camera scale.
const Fuse = preload("res://game/combat/fire_fuse.gd")
const Wake = preload("res://game/combat/frost_wake.gd")


func _verify() -> void:
	if DisplayServer.get_name() == "headless":
		print("Spell looks smoke requires a rendering driver")
		quit(0)
		return
	change_scene_to_file("res://game/run/full_run.tscn")
	await scene_changed
	await process_frame
	var run := current_scene as Run
	var director := run.get_node(^"Enemies") as SpawnDirector
	director.enabled = false
	run.combat.auto_cast = false
	var display := run.combat.visuals
	var player := run.get_node(^"Player") as Node3D
	player.position = Vector3(-2, 0, 0)
	var fuse := Fuse.new(run.combat, run.objective)
	var wake := Wake.new(run.combat)
	_place_lamp(run, Vector3(.65, 0, 2))
	fuse.cast(Vector3(-2, 0, 2), Vector3.RIGHT)
	for i in 16:
		wake.sample(Vector3(-2.5 + i * .19, 0., -2.2 + sin(i * .24) * .54), true)
	wake.lay(false)
	wake.sample(Vector3(2., 0., -2.), true)
	wake.lay(false)
	var empty: Array[Node] = []
	_dummy(director, Vector3(1.45, 0., .08))
	_dummy(director, Vector3(2.6, 0., -1.))
	_dummy(director, Vector3(3.62, 0., .97))
	for tick in 165:
		await physics_frame
		fuse.advance(empty, true, Callable(), {})
		wake.advance(empty, Callable())
		match tick:
			6:
				_shoot(run, BattleConfig.FIRE, player.position, Vector3.RIGHT)
				_shoot(run, BattleConfig.ICE, player.position, Vector3(1., 0., -.235).normalized())
				_shoot(run, BattleConfig.WIND, player.position, Vector3(1., 0., .53).normalized())
			13:
				_check(display._trails.size() == 3, "Three moving spells share the canvas")
				_check(display._fields.size() == 3 and fuse.returns == 1, "Two wake shapes and reversing fuse")
			24:
				_check(display._flashes.any(func(e): return e.style == 0), "Fire opens a solar seal")
				_check(display._flashes.any(func(e): return e.style == 1), "Ice draws a crystal hit")
			32:
				_check(run.combat.elemental.cast(BattleConfig.spell(BattleConfig.VOLT)), "Lightning joins the field")
				_check(display._flashes.any(func(e): return e.style == 2), "Lightning follows the hit targets")
			75:
				_check(display._fields.size() == 2, "Both fuse passes end with the damage window")
		if tick in [13, 22, 35, 49, 61, 80, 115, 146] and OS.has_environment("SPELL_FRAMES"):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(OS.get_environment("SPELL_FRAMES").path_join("look%d.jpg" % tick), .96)
	await _clear_field(run, director)
	await process_frame
	_check(display._fields.is_empty() and display._trails.is_empty() and display._flashes.is_empty(), "All visual data expires")
	_check(not display._dirty, "No leftover surfaces or lights")
	print("Spell looks smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)
