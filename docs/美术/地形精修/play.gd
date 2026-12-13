extends SceneTree

func _initialize() -> void:
	_play.call_deferred()


func _play() -> void:
	var app = load("res://game/app/app.tscn").instantiate()
	root.add_child(app)
	await RenderingServer.frame_post_draw
	app.get_node("UI/MainMenu/Center/Actions/Routes/Cavern").pressed.emit()
	for i in 28:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/美术/地形精修/烬火幽窟-实玩.png")
	quit()
