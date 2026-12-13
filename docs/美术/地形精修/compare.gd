extends SceneTree

const DIR := "res://docs/美术/地形精修/"
const SHOTS := ["萤溪岩窟","熔炉古桥","沉眠祭坛","荒原灯站","断桥渡口","熄风矿道","潮汐盐场","长夜灯城"]

func _initialize() -> void:
	render.call_deferred()


func render() -> void:
	var before := "before" in OS.get_cmdline_user_args()
	for level in ["cavern","full","ferry","mine","salt","city"]:
		if "cavern-only" in OS.get_cmdline_user_args() and level != "cavern":
			continue
		var prefix := "旧版-" if before else ("精修-" if level == "cavern" else "新版-")
		var run = load("res://game/run/"+level+"_run.tscn").instantiate()
		root.add_child(run)
		run.set_physics_process(false)
		var player = run.get_node("Player")
		for i in (range(3) if level=="cavern" else [["full","ferry","mine","salt","city"].find(level)+3]):
			if i in [1,2]:
				var obj = run.objective
				obj.stations[i-1].lit = true
				obj.lit_count = i
				obj.station_lit.emit(obj.stations[i-1])
				player.position = Vector3(-.45,0,.47) if i==1 else Vector3(10.44,0,0)
			if i==3:
				player.position.z = -4.76
			if i==6:
				player.position = Vector3(-3.,0,-2.2)
			run.objective.advance(player.position,false)
			run._update_camera()
			for frame in 9:
				await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(DIR+prefix+SHOTS[i]+".png")
		run.free()
		await process_frame
	quit()
