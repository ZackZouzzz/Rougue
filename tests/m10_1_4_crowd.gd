extends SceneTree
## Needs a renderer. Can run against either exported game using --main-pack.
const Config = preload("res://game/content/combat_config.gd")
var failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _check(ok: bool, message: String) -> void:
	print("PASS | " if ok else "FAIL | ", message)
	failures += int(not ok)


func _frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw


func _verify() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("This test requires rendered frames.")
		quit(1)
		return
	var run = load("res://game/run/full_run.tscn").instantiate()
	run.get_node("MapMusic").autoplay = false
	root.add_child(run)
	run.set_physics_process(false)
	var director = run.get_node("Enemies")
	var batch = director._crowd
	var plain = director.add_chaser(Vector3(-1.5, 0, 0))
	var heavy = director.add_enemy(Config.HEAVY, Vector3(1.5, 0, 0))
	director.add_enemy(Config.CHARGER, Vector3(3, 0, 1))
	await _frame()
	_check(director.get_child_count() == 3 and batch._meshes.size() == 7, "Renderer outside combat roster")
	_check(batch._contact.visible_instance_count == 3, "One footprint per actor across species")
	_check(batch._meshes.all(func(mesh): return mesh.visible_instance_count == 2), "Only ordinary and heavy actors batched")
	var chest: MultiMesh = batch._meshes[0]
	_check(chest.use_colors and chest.get_instance_color(0).is_equal_approx(Color.WHITE),
		"Instance tint preserves the original GLB vertex colors")
	_check(chest.get_instance_transform(1).basis.get_scale().x > chest.get_instance_transform(0).basis.get_scale().x * 1.25,
		"Heavy scale preserved")
	plain.position.x += 0.1
	plain.apply_hit(1)
	heavy.status.freeze_ticks = 30
	await _frame()
	var first := chest.get_instance_custom_data(0)
	var second := chest.get_instance_custom_data(1)
	_check(first.r > 0 and first.g == 0 and second.r == 0 and second.g > 0, "Hurt and frost remain independent")
	_check(is_equal_approx(chest.get_instance_transform(0).origin.x, plain.position.x), "Transform follows actor")
	var folder := OS.get_environment("ROUGUE_CROWD_SHOTS")
	if not folder.is_empty():
		root.get_texture().get_image().save_png(folder.path_join("pose.png"))
	plain.apply_hit(plain.health)
	await _frame()
	_check(chest.visible_instance_count == 1 and chest.get_instance_custom_data(0).g > 0,
		"Compaction retains the survivor and its frost state")
	for i in 200:
		director.add_chaser(Vector3(-6.0 + 0.63 * (i % 20), 0, -3.0 + 0.65 * floori(i / 20.0)))
	await _frame()
	_check(chest.visible_instance_count == 201 and chest.instance_count >= 201, "All 201 bodies survive capacity growth")
	_check(batch._contact.visible_instance_count == 202, "Crowd and charger retain their shadows")
	if not folder.is_empty():
		root.get_texture().get_image().save_png(folder.path_join("crowd.png"))
	for actor in director.get_children():
		if actor.config_id == Config.CHASER:
			actor.apply_hit(actor.health)
	await _frame()
	_check(chest.visible_instance_count == 1 and batch._bursts.size() == batch.BURST_LIMIT,
		"Deaths clear every mesh, simultaneous spark count bounded")
	for i in 60:
		await process_frame
	_check(batch._bursts.all(func(e): return not e.visible), "Emitters return to pool")
	batch.burst(Vector3.ZERO)
	await _frame()
	_check(batch._bursts.size() == batch.BURST_LIMIT and batch._bursts[0].visible,
		"Next death reuses emitter")
	_verify_gems(run.progression)
	run.queue_free()
	await _frame()
	_check(not is_instance_valid(batch), "Leaving arena clears batch and particle pool")
	print("M10.1.4 crowd finished with %d failure(s)." % failures)
	quit(failures)


func _verify_gems(progress: Node) -> void:
	var field = progress._experience_field
	var size: int = field.PAGE_SIZE
	for i in size:
		progress.drop_experience(Vector3.RIGHT * (3.0 if i else 0.0), 1)
	progress.drop_experience(Vector3.LEFT * 4.0, 10)
	var tail = progress.get_child(size)
	_check(field._pages.size() == 2 and field._pages[0].visible_instance_count == size
		and field._pages[1].visible_instance_count == 1, "Crossing the page boundary preserves every crystal")
	progress.collect_near(Vector3.ZERO)
	_check(tail.visual_slot == 0 and field._pages[1].visible_instance_count == 0
		and field._pages[0].get_instance_transform(0).origin.is_equal_approx(Vector3(-4, 0.17, 0)),
		"Cross-page swap preserves position and clears the old tail")
	progress.drop_experience(Vector3.FORWARD * 3, 1)
	_check(field._pages.size() == 2 and field._pages[1].visible_instance_count == 1,
		"New drop reuses the empty page")
	progress.collect_near(Vector3.ZERO, 10.0)
	_check(progress.get_child_count() == 0 and progress.experience == size + 11
		and field._pages.all(func(page): return page.visible_instance_count == 0),
		"All pages empty after pickup with exact XP")
