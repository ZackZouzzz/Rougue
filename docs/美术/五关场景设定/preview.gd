extends SceneTree
## Launch with --fixed-fps 30, and pass -- film to also export a sequence of JPEGs.

const LEVELS := ["full","ferry","mine","salt","city"]
const SHOTS := ["荒原灯站","断桥渡口","熄风矿道","潮汐盐场","长夜灯城"]
const TARGETS := [Vector3(-1.4,0,-6.6),Vector3(.32,0,-.7),Vector3(-6.91,0,-.8),Vector3(-5.6,0,-5.2),Vector3(.1,0,-4.16)]
const FULL_SIZE := [16.0,12.5,13.5,14.15,15.4]
const DEST := "res://docs/美术/五关场景设定/"
const TEMP := "res://dist/land_frames/"


func _initialize() -> void:
	render.call_deferred()


func render() -> void:
	var movie := "film" in OS.get_cmdline_user_args()
	if movie:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEMP))
		FileAccess.open(TEMP + ".gdignore", FileAccess.WRITE).close()
	for i in LEVELS.size():
		var run = load("res://game/run/"+LEVELS[i]+"_run.tscn").instantiate()
		root.add_child(run)
		run.set_physics_process(false)
		var camera: Camera3D = run._camera
		for frame in 6:
			await RenderingServer.frame_post_draw
		var prefix := DEST+"实机-0%d-%s" % [i+1,SHOTS[i]]
		root.get_texture().get_image().save_png(prefix+"-开局.png")
		var player = run._player
		if i == 0:
			player.position.z = -2.36
		if i == 2:
			player.position.x = -10.28
		if i == 4:
			player.position.z = 1.75
		player.rig.rotation.y = PI
		for frame in (range(150) if movie else [0,10,20]):
			var t := smoothstep(.16,.99,frame/149.)
			camera.rotation.x = deg_to_rad(lerpf(-44.,-50.,t))
			camera.size = lerpf(FULL_SIZE[i], [8.7,8.85,7.65,8.7,9.82][i], t)
			var focus := Vector3(0.,0.,[-1.67,-.81,-.53,-1.1,-1.31][i])
			camera.position = camera.basis.z * 17. + focus.lerp(TARGETS[i],t)
			if movie and frame==73 and i in [1,4]:
				var station = run.objective.stations[0]
				station.lit = true
				run.objective.lit_count = 1
				station.update_display(run.objective.required_ticks())
				run.objective.station_lit.emit(station)
			if movie and i==3 and frame>=42:
				run.salt.sync_start(0,1,false,480+(frame-42)*2)
			await RenderingServer.frame_post_draw
			if frame==10:
				root.get_texture().get_image().save_png(prefix+".png")
			if movie:
				root.get_texture().get_image().save_jpg(TEMP+"%04d.jpg" % (i*150+frame),.96)
		run.free()
		await process_frame
	quit()
