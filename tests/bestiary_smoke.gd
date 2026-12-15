extends SceneTree
## Run with the renderer and --fixed-fps 60, including against --main-pack.
const Config = preload("res://game/content/combat_config.gd")
const Models = preload("res://game/world/bestiary/creature_rig.gd")
const Crowd = preload("res://game/world/bestiary/chaser_batch.gd")
const CITY = preload("res://game/world/city_boss.tscn")
var failures := 0


func _initialize():
	_verify.call_deferred()


func _check(ok: bool, label: String):
	if not ok:
		failures += 1
		push_error(label)


func _verify():
	if DisplayServer.get_name() == "headless":
		print("Bestiary visuals require a rendering driver.")
		quit()
		return
	var scenes := Models.MODELS.duplicate()
	scenes[&"chaser"] = Crowd.MODEL
	for name in scenes:
		var model = scenes[name].instantiate()
		var responsive := false
		var eye := false
		for part in model.find_children("*", "MeshInstance3D", true, false):
			var arrays = part.mesh.surface_get_arrays(0)
			var count: int = arrays[Mesh.ARRAY_VERTEX].size()
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var response: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			_check(uvs.size() == count and response.size() == count and colors.size() == count, str(name," material data"))
			for uv in uvs:
				if uv.x > 1.1:
					eye = true
					break
			for color in colors:
				if color.a < .75:
					responsive = true
					break
		if name != &"brute":
			_check(eye, str(name," curved iris coordinates"))
		if name in [&"moth",&"shooter",&"charger",&"lamplord"]:
			_check(responsive, str(name," tip bend weights"))
		model.free()
	var run = load("res://game/run/full_run.tscn").instantiate()
	run.get_node("MapMusic").autoplay = false
	root.add_child(run)
	run.set_physics_process(false)
	var director = run._director
	var actors = []
	for kind in [Config.CHASER,Config.CHARGER,Config.SHOOTER,Config.BOMBER,Config.ELITE,Config.SHELL]:
		actors.append(director.add_enemy(kind, Vector3(actors.size()-3,0,0)))
	var guard = director.add_boss(Vector3(2,0,2))
	director.boss_scene = CITY
	var lord = director.add_boss(Vector3(-2,0,2))
	await RenderingServer.frame_post_draw
	_check(not guard.rig._model.get_node("Nimbus").visible, "Resting halo")
	guard.set_enraged(true)
	lord.rig.city_pose(1.,.65,Vector3.RIGHT)
	actors[5].sync_state(actors[5].State.OPEN)
	actors[2].get_node("AimMark").show()
	actors[3].status.freeze_ticks = 30
	var phase: float = actors[3].rig._flame
	for i in 22: await RenderingServer.frame_post_draw
	_check(actors[3].rig._flame == phase, "Frozen wing phase")
	_check(actors[2].rig._power > .7, "Shooter cast")
	_check(not actors[5].rig._model.get_node("Charm").visible, "Shell opens")
	_check(guard.rig._model.get_node("Nimbus").visible and guard.rig._model.get_node("Head/EyeR").visible, "Enraged eyes and halo")
	_check(lord.rig._model.get_node("Dial").rotation.x > 1. and lord.rig._power > .8, "Clock gap pose")
	actors[3].status.freeze_ticks = 0
	actors[5].sync_state(actors[5].State.ARMORED)
	await RenderingServer.frame_post_draw
	_check(actors[3].rig._flame != phase, "Wing movement resumes")
	_check(actors[5].rig._model.get_node("Charm").visible, "Shell armor restored")
	run.queue_free()
	await process_frame
	print("Bestiary smoke finished with %d failure(s)." % failures)
	quit(failures)
