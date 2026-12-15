extends SceneTree
## Also runs externally with --main-pack against the Xcode project's exported PCK.
const FONT := "res://game/fonts/NotoSansSC-Regular.otf"
var failed := false
var shots := OS.get_environment("ROUGUE_FONT_SHOTS")


func _initialize() -> void:
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = "user://font-test-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
			node._use_touch = true)
	_verify.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("PASS | " if ok else "FAIL | ", what)
	failed = failed or not ok


func _shot(tag: String) -> void:
	for i in 3:
		await process_frame
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(shots.path_join(tag + ".png")) == OK, tag)


func _verify() -> void:
	var font := ThemeDB.fallback_font as FontFile
	if not font or font.resource_path != FONT:
		push_error("Missing bundled Chinese font")
		quit(1)
		return
	font.allow_system_fallback = false
	var missing := ""
	for ch in "生命击败级暂停返回菜单灯台靠近放灯收灯阵灯推波守灯人火矢霜针残灯喘息强袭升级拾荒闪电链持续电击绕圈让追兵靠近电圈边缘引怪踩余焰燃烧传火回声术士引火索沿紫线收灯回响留薪蒸汽试用矿道荒原逆流双岸契约守夜裂壳☆◆◇›＋→←↑↓·0123456789%":
		if not font.has_char(ch.unicode_at(0)):
			missing += ch
	_check(missing.is_empty(), "Bundled glyphs without OS fallback, missing [%s]" % missing)
	_check(FileAccess.file_exists("res://game/fonts/OFL.txt"), "Font license present")
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	await _shot("menu")
	_check(app.entrance.actions.main.get_theme_font("font") == font, "Menu font")
	var missing_menu := ""
	for node in app.entrance.find_children("*", "Control", true, false):
		if not (node is Label or node is Button):
			continue
		for ch in node.text:
			if ch != "\n" and ch not in missing_menu and not font.has_char(ch.unicode_at(0)):
				missing_menu += ch
	_check(missing_menu.is_empty(), "All Chinese menu pages without system glyphs, missing [%s]" % missing_menu)
	app.entrance.actions.main.pressed.emit()
	await _shot("battle")
	_check(app.touch_controls.get_theme_default_font() == font, "Touch control labels")
	for widget in [app.health_label, app.defeated_label, app.xp_label, app.objective_label,
			app.ability_hint, app.pause_button, app.return_button, app.spells_label]:
		_check(widget.get_theme_font("font") == font, "HUD " + str(widget.name))
	var label := app.active_run.objective.station.get_node("Name") as Label3D
	_check(label.font == font or (label.font == null and ThemeDB.fallback_font == font), "3D lamp label")
	app.active_run.progression.grant_experience(3)
	await _shot("upgrade")
	_check(paused and app.upgrade_cards[0].get_theme_font("font") == font, "Upgrade card font")
	app._choose_upgrade(0)
	await process_frame
	app.pause_button.pressed.emit()
	await _shot("pause")
	_check(paused and app.overlay_title.get_theme_font("font") == font, "Pause overlay font")
	app._return_to_menu()
	await process_frame
	app.select_difficulty(&"normal")
	for id in [&"wasteland", &"ferry", &"mine", &"salt", &"city", &"cavern", &"echo_mine", &"echo_field_ice"]:
		app._start_local(id)
		# First visits play a 1.2 second establishing shot before the simulation clock starts.
		for frame in 85:
			if app.active_run.elapsed_ticks > 0:
				break
			await process_frame
		await _shot(String(id))
		_check(app.active_run.setup.level_id == id and app.active_run.elapsed_ticks > 0, "running map " + String(id))
		app._return_to_menu()
		await process_frame
	# Let the mixer release the last map's audio stream before SceneTree shuts down.
	OS.delay_msec(160)
	print("iOS font check finished with %d failure(s)." % int(failed))
	quit(int(failed))
