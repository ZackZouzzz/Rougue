extends Control
## Main menu and its five subpages. App owns the profile and run lifecycle.
const Setup = preload("res://game/run/run_setup.gd")
const Mastery = preload("res://game/progression/beacon_mastery.gd")
const LEVELS := [Setup.WASTELAND, Setup.FERRY, Setup.MINE, Setup.SALT, Setup.CITY, Setup.CAVERN]
const Lang = preload("res://game/ui/language.gd")
const Preferences = preload("res://game/ui/local_preferences.gd")
const C = preload("res://game/content/combat_config.gd")
const Mark = preload("res://game/app/menu_mark.gd")
const AMBER := Color("#ffd48c")
const LIGHT := Color("#fff2cf")
const TEXT := Color("#eff4ee")
const MUTED := Color("#b3d4ce")
const TRANSPARENT := Color(0, 0, 0, 0)
const INK := Color("#182d2f")
const GOLD := Color("#ffcd78")
var app: Node
var primary_action := "trial"
var page := "home"
var pages := {}
var actions := {}
var first := {}
var cover: TextureRect
var content: Control
var main: Button
var alt: Button
var alt_label: Label
var alt_mark: Control
var journey_progress: Label
var build_detail: Label
var trip_status: Label
var trip_summary: Label
var map_notes: Array[Label] = []
var map_loadout: Label
var map_hint: Label
var checkpoint := {}
var stamps_status: Label
var easy_note: Label
var gear_tip: Label
var combinations: Label
var menu_art := ShaderMaterial.new()
var last_safe := Rect2i()
var safe_poll := 0.0
var last_action: Button
var volume_menus := {}


func _box(fill: Color, edge := TRANSPARENT, radius := 6) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(radius)
	style.border_color = edge
	style.set_border_width_all(1 if edge.a > 0 else 0)
	return style


func _label(parent: Control, txt: String, x: int, y: int, w: int, h: int, px: int, tint: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.text = txt
	label.position = Vector2(x, y)
	label.size = Vector2(w, h)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", tint)
	label.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _mark(parent: Control, id: String, x: int, y: int, color: Color, factor := 1.0) -> Control:
	var glyph := Mark.new(id, color)
	glyph.position = Vector2(x, y)
	glyph.pivot_offset = Vector2(12, 12)
	glyph.scale = Vector2.ONE * factor
	parent.add_child(glyph)
	return glyph


func _rule(parent: Control, x: int, y: int, w: int, shade: Color) -> void:
	var line := ColorRect.new()
	line.position = Vector2(x, y)
	line.size = Vector2(w, 1)
	line.color = shade
	line.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(line)


func _button(parent: Control, id: String, rect: Rect2, call: Callable, kind := "flat") -> Button:
	var b := Button.new()
	b.name = id
	b.position = rect.position
	b.size = rect.size
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var flat := _box(TRANSPARENT)
	var over := _box(Color("#32656875"), Color("#7fc0aa55"))
	var focus := _box(Color("#9eddd40b"), Color("#f5d69f9c"))
	if kind == "main":
		flat = _box(GOLD, Color("#ffe6a9"), 5)
		flat.shadow_size = 8
		flat.shadow_color = Color("#03151e50")
		over = _box(Color("#ffe1a1"), LIGHT, 5)
		focus = _box(TRANSPARENT, LIGHT, 5)
		focus.set_border_width_all(2)
	elif kind == "tile":
		flat = _box(Color("#0c2933c9"), Color("#74968f91"))
		over = _box(Color("#1a4049f0"), AMBER)
	b.add_theme_stylebox_override("normal", flat)
	b.add_theme_stylebox_override("hover", over)
	b.add_theme_stylebox_override("pressed", over)
	b.add_theme_stylebox_override("focus", focus)
	b.pressed.connect(_remember.bind(b))
	b.pressed.connect(call)
	parent.add_child(b)
	actions[id] = b
	return b


func _row(p: Control, key: String, caption: String, y: int, action: Callable) -> Button:
	var b := _button(p, key, Rect2(0, y, 280, 51), action)
	b.accessibility_name = caption
	_mark(b, key, 18, 13, AMBER).name = "Symbol"
	_label(b, caption, 59, 0, 200, 50, 18 if Lang.english else 20, TEXT).name = "Caption"
	_mark(b, "next", 242, 13, MUTED, 0.82)
	_rule(b, 9, 50, 260, Color("#99d3c92f"))
	return b


func _home() -> void:
	var p := Control.new()
	pages.home = p
	content.add_child(p)
	p.name = "home"
	p.size = Vector2(280, 540)
	var logo := _label(p, Lang.t("守 灯 人"), -20, 32, 320, 84, 38 if Lang.english else 64, LIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	var system := SystemFont.new()
	system.font_names = PackedStringArray(["Georgia", "Palatino Linotype"] if Lang.english else ["KaiTi", "STKaiti"])
	system.fallbacks = [get_theme_default_font()]
	logo.add_theme_font_override("font", system)
	logo.add_theme_color_override("font_shadow_color", Color("#002128"))
	logo.add_theme_constant_override("shadow_offset_y", 3)
	_label(p, Lang.t("L A M P L I G H T E R"), 0, 109, 280, 25, 12 if not Lang.english else 14, AMBER, HORIZONTAL_ALIGNMENT_CENTER)
	_rule(p, 12, 122, 52, Color("#dfb87d9a"))
	_rule(p, 216, 122, 52, Color("#dfb87d9a"))
	trip_summary = _label(p, "", -10, 135, 300, 24, 14, TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	main = _button(p, "main", Rect2(0, 165, 280, 57), _launch_main, "main")
	main.add_theme_font_size_override("font_size", 21)
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		main.add_theme_color_override(state, INK)
	_mark(main, "play", 23, 16, INK, 0.83)
	first.home = main
	alt = _row(p, "journey", "", 236, _launch_alt)
	alt_label = alt.get_node("Caption")
	alt_mark = alt.get_node("Symbol")
	journey_progress = _label(alt, "", 186, 0, 51, 50, 15, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_row(p, "maps", Lang.t("自由选关"), 287, open.bind("maps"))
	_row(p, "trials", Lang.t("挑战与远征"), 338, open.bind("trials"))
	var build := _row(p, "gear", Lang.t("出战配置"), 389, open.bind("gear"))
	build_detail = _label(build, "", 160, 0, 76, 50, 15, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	var items := [["codex", Lang.t("图鉴")], ["training", Lang.t("练习")], ["options", Lang.t("设置")]]
	for i in 3:
		var id: String = items[i][0]
		var call: Callable = app._open_codex if i == 0 else open.bind(id)
		var b := _button(p, id, Rect2(i * 96 - 3, 461, 94, 50), call)
		b.accessibility_name = items[i][1]
		_mark(b, id, 2 if Lang.english else 11, 13, MUTED, 0.82)
		_label(b, items[i][1], 28 if Lang.english else 40, 0, 64, 50, 14 if Lang.english else 16, TEXT)


func _page(id: String, title: String, intro: String) -> Control:
	var p := Control.new()
	content.add_child(p)
	p.size = Vector2(406, 540)
	p.name = id
	pages[id] = p
	p.hide()
	var back := _button(p, "back_" + id, Rect2(-8, 24, 112, 44), go_back)
	back.accessibility_name = Lang.t("返回")
	_mark(back, "back", 6, 10, AMBER)
	_label(back, Lang.t("返回"), 38, 0, 68, 44, 17, AMBER)
	_label(p, title, 0, 76, 420, 52, 32, LIGHT)
	_label(p, intro, 0, 132, 425, 42, 15, MUTED).name = "Intro"
	return p


func _tile(p: Control, key: String, rect: Rect2, title: String, detail: String, action: Callable) -> Button:
	var b := _button(p, key, rect, action, "tile")
	b.accessibility_name = title
	b.accessibility_description = detail
	_label(b, title, 17, 9, int(rect.size.x) - 22, 29, 18, LIGHT)
	_label(b, detail, 17, 39, int(rect.size.x) - 22, 23, 14, MUTED).name = "Detail"
	return b


func _build_maps() -> void:
	var maps := _page("maps", Lang.t("自由选关"), "")
	map_loadout = maps.get_node("Intro")
	var details := [
		Lang.t("守住三座灯台"), Lang.t("吊桥与浅滩"), Lang.t("长廊穿透"),
		Lang.t("登上盐堤避潮"), Lang.t("四区选二"), Lang.t("穿越熔炉古桥"),
	]
	for i in LEVELS.size():
		var area := Rect2((i % 2) * 206, 178 + floori(i / 2.0) * 102, 194, 93)
		var tile := _tile(maps, String(LEVELS[i]), area, Lang.t(Setup.LEVEL_NAMES[LEVELS[i]]),
			details[i], app._start_local.bind(LEVELS[i]))
		tile.set_meta("easy_detail", details[i])
		map_notes.append(_label(tile, "", 17, 62, 170, 24, 14, AMBER))
		if i == 0:
			first.maps = tile
	map_hint = _label(maps, "", 0, 479, 425, 35, 14, MUTED)


func _build_trials() -> void:
	var trials := _page("trials", Lang.t("挑战与远征"), Lang.t("选择本次要挑战的规则。"))
	first.trials = _tile(trials, "watch", Rect2(0, 182, 397, 72), Lang.t("守夜与每周挑战"), Lang.t("精英挑战、英雄专精、无尽守夜与往期回玩"), app._open_watch)
	var stamps := _tile(trials, "stamps", Rect2(0, 263, 397, 72), Lang.t("印章与契约"), "", app._open_stamps)
	stamps_status = stamps.get_node("Detail")
	var trip := _tile(trials, "trip", Rect2(0, 344, 397, 72), Lang.t("三段远征"), "", app._open_expedition)
	trip_status = trip.get_node("Detail")
	_tile(trials, "lone", Rect2(0, 425, 397, 72), Lang.t("矿道孤灯"), Lang.t("只用霜针，开局选择分支"), app._open_challenge)


func _build_training() -> void:
	var training := _page("training", Lang.t("练习与试用"), Lang.t("熟悉灯阵，试用英雄和不同法术搭配。"))
	first.training = _tile(training, "trial", Rect2(0, 182, 194, 72), Lang.t("三分钟试玩"), Lang.t("一座灯台，点亮即胜"), app._start_local.bind(Setup.TRIAL))
	_tile(training, "surf_lab", Rect2(203, 182, 194, 72), Lang.t("盐场返阵"), Lang.t("守高地，退潮抢充能"), app._start_local.bind(Setup.SURF_LAB))
	_tile(training, "practice", Rect2(0, 263, 194, 72), Lang.t("末段充能练习"), Lang.t("火矢与霜针"), app._start_local.bind(Setup.PRACTICE))
	_tile(training, "mine_lab", Rect2(203, 263, 194, 72), Lang.t("矿道折射"), Lang.t("霜针击亮两翼晶体"), app._start_local.bind(Setup.MINE_LAB))
	_tile(training, "tide", Rect2(0, 344, 194, 72), Lang.t("听潮人试用"), Lang.t("霜径与霜针"), app._start_local.bind(Setup.SALT_LAB))
	_tile(training, "ferry_lab", Rect2(203, 344, 194, 72), Lang.t("渡口破阵"), Lang.t("开桥破板或撤塔渡河"), app._start_local.bind(Setup.FERRY_LAB))
	_embed(app.echo_button, training, 0, 425, 194, 72)
	_tile(training, "city_lab", Rect2(203, 425, 194, 72), Lang.t("决战布阵"), Lang.t("点亮两区，借阵迎战"), app._start_local.bind(Setup.CITY_LAB))


func _build_gear() -> void:
	var gear := _page("gear", Lang.t("出战配置"), "")
	gear_tip = gear.get_node("Intro")
	var setup_stack := VBoxContainer.new()
	gear.add_child(setup_stack)
	setup_stack.position = Vector2(0, 178)
	setup_stack.size = Vector2(405, 300)
	setup_stack.add_theme_constant_override("separation", 13)
	for c in [app.difficulty_menu, app.menu_loadout, app.charm_menu]:
		c.reparent(setup_stack, false)
	for c in [app.difficulty_menu, app.menu_loadout.hero_menu, app.menu_loadout.secondary_spell_menu, app.charm_menu]:
		c.fit_to_longest_item = false
		c.custom_minimum_size.y = 48
	easy_note = _label(gear, "", 0, 258, 407, 108, 17, TEXT)
	combinations = _label(gear, "", 0, 444, 405, 68, 16, AMBER)
	combinations.add_theme_constant_override("line_spacing", 6)
	app.menu_loadout.selection_changed.connect(_refresh_combinations)
	first.gear = app.difficulty_menu


# The same recipe IDs and prerequisites drive tracking on the upgrade screen.
# A preview never requests a roll or modifies what the next run offers.
func _refresh_combinations(pick: Dictionary) -> void:
	combinations.visible = not easy_note.visible
	if easy_note.visible:
		gear_tip.text = Lang.t("普通及以上可更换英雄和副法术。")
		return
	var primary: StringName = app.Heroes.definition(pick.hero_id).primary_spell
	var spells := [primary]
	if pick.secondary_spell != &"":
		spells.append(pick.secondary_spell)
	var routes := PackedStringArray()
	for key in C.Skills.recipes(spells):
		var recipe: Dictionary = C.Skills.Fusion.RECIPES[key]
		var needs: Array = recipe.needs
		routes.append("%s + %s  →  %s" % [Lang.t(C.Skills.row(needs[0])[0]),
			Lang.t(C.Skills.row(needs[1])[0]), Lang.t(recipe.name)])
	if routes.is_empty():
		gear_tip.text = Lang.t("单系成长示例") if spells.size() == 1 else Lang.t("这两系独立成长，试试以下路线。")
		for spell in spells:
			if not C.Skills.TREES.has(spell):
				continue
			var branch := PackedStringArray()
			for id in C.Skills.TREES[spell].slice(0, 3):
				branch.append(Lang.t(C.Skills.row(id)[0]))
			routes.append("  →  ".join(branch))
	else:
		gear_tip.text = Lang.t("升级时打开「融合」，可追踪下方配方。")
	combinations.text = "\n".join(routes)


func _build_options() -> void:
	var options := _page("options", Lang.t("设置"), Lang.t("设置保存在本机。平稳模式关闭开场运镜和镜头震动。"))
	_embed(app.quality_menu, options, 0, 180, 380, 54)
	_embed(app.language_button, options, 0, 245, 380, 54)
	_volume_menu(options, Preferences.MUSIC, Lang.t("关卡音乐"), 310)
	_volume_menu(options, Preferences.EFFECTS, Lang.t("战斗音效"), 375)
	var motion := OptionButton.new()
	motion.name = "Camera"
	motion.alignment = HORIZONTAL_ALIGNMENT_CENTER
	motion.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	motion.get_popup().add_theme_constant_override("v_separation", 25)
	motion.add_item(Lang.t("镜头 · 标准"))
	motion.add_item(Lang.t("镜头 · 平稳"))
	motion.select(int(app.preferences.reduced_motion()))
	motion.item_selected.connect(func(index: int): app.preferences.set_reduced_motion(index == 1))
	options.add_child(motion)
	motion.position = Vector2(0, 440)
	motion.size = Vector2(380, 54)
	actions.camera = motion
	first.options = app.quality_menu


func _volume_menu(parent: Control, channel: StringName, title: String, y: int) -> void:
	var button := OptionButton.new()
	button.name = channel
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.get_popup().add_theme_constant_override("v_separation", 25)
	for percent in Preferences.LEVELS:
		var value := Lang.t("静音") if percent == 0 else str(percent) + "%"
		button.add_item(title + "  ·  " + value, percent)
	button.select(Preferences.LEVELS.find(app.preferences.volume(channel)))
	button.item_selected.connect(func(index: int):
		app.preferences.set_volume(channel, Preferences.LEVELS[index]))
	parent.add_child(button)
	button.position = Vector2(0, y)
	button.size = Vector2(380, 54)
	volume_menus[channel] = button


func _embed(button: Button, parent: Control, x: int, y: int, w: int, h: int) -> void:
	button.reparent(parent, false)
	button.set_anchors_preset(PRESET_TOP_LEFT)
	button.position = Vector2(x, y)
	button.size = Vector2(w, h)


# Insets from display pixels are converted to the current viewport, including
# stretch and letterboxing. This also handles a cutout on the right after rotation.
func _layout() -> void:
	if size.y <= 0 or size.x <= 0:
		return
	menu_art.set_shader_parameter("aspect", size.aspect())
	var usable := Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		last_safe = DisplayServer.get_display_safe_area()
		var safe := Rect2(last_safe)
		if safe.has_area():
			var local := get_screen_transform().affine_inverse() * safe
			if usable.intersects(local):
				usable = usable.intersection(local)
	_place_pages(usable)


func _process(delta: float) -> void:
	# A 180-degree rotation can move the cutout without resizing the viewport.
	if not is_visible_in_tree():
		return
	safe_poll -= delta
	if safe_poll <= 0.0:
		safe_poll = 0.4
		if last_safe != DisplayServer.get_display_safe_area():
			_layout()


func _place_pages(safe: Rect2) -> void:
	# Only the content respects insets. The illustration reaches both edges.
	var scale_factor := minf(safe.size.y / 540.0, safe.size.x / 720.0)
	content.scale = Vector2.ONE * scale_factor
	var gutter := minf(safe.size.x * 0.075, 90.0 * scale_factor)
	content.position = (safe.position + Vector2(gutter, (safe.size.y - scale_factor * 540.0) / 2.0)).round()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready() and content != null:
		_layout.call_deferred()


func _launch_main() -> void:
	if primary_action == "trip":
		app._open_expedition()
	elif primary_action == "chapters":
		app._open_chapters()
	else:
		app._start_local(Setup.TRIAL)


func _launch_alt() -> void:
	if primary_action == "chapters":
		app._start_local(Setup.TRIAL)
	else:
		app._open_chapters()


func _has_clear() -> bool:
	return app._profile.codex.cleared(1) > 0


func _refresh_maps() -> void:
	var easy: bool = app.selected_difficulty() == C.EASY
	var selection: Dictionary = app.menu_loadout.selection()
	var loadout := Lang.t("守灯人  ·  小火球")
	if not easy:
		loadout = Lang.t(app.Heroes.definition(selection.hero_id).name)
		var secondary: StringName = selection.secondary_spell
		if secondary != &"":
			loadout += "  ·  " + Lang.t(C.spell(secondary).name)
	map_loadout.text = build_detail.text + "  ·  " + loadout
	map_hint.text = Lang.t("简单模式可自由练习。普通及以上首通解锁奖励。") if easy else Lang.t("灯台精通 %d/18 · 完成目标并通关，记录最高难度") % Mastery.total(app._profile.mastery)
	for i in LEVELS.size():
		var key := String(LEVELS[i])
		var ms := int(app._profile.stamps.get(key, 0))
		if ms > 0:
			var centiseconds := roundi(ms / 10.0)
			map_notes[i].text = Lang.t("最佳  %02d:%02d.%02d") % [centiseconds / 6000, centiseconds / 100 % 60, centiseconds % 100]
		else:
			var reward: String = C.Chapters.CARDS[C.Chapters.card_for(key)][1]
			var prefix := Lang.t("普通首通  %s") if easy else Lang.t("首通  %s")
			map_notes[i].text = prefix % Lang.t(reward)
		var tile: Button = actions[key]
		var detail := tile.get_node("Detail") as Label
		var rank := int(app._profile.mastery.get(key, 0))
		detail.text = tile.get_meta("easy_detail") if easy else "%d/3  %s" % [rank, Mastery.goal(key)]
		detail.add_theme_color_override("font_color", MUTED if easy or not rank else Color("#86eed1"))
		detail.add_theme_font_size_override("font_size", 13 if Lang.english and not easy else 14)
		tile.accessibility_description = tile.get_node("Detail").text + " · " + map_notes[i].text


func refresh_difficulty() -> void:
	build_detail.text = Lang.t(C.DIFFICULTY_NAMES[app.selected_difficulty()])
	easy_note.visible = app.selected_difficulty() == C.EASY
	easy_note.text = Lang.t("守灯人   ·   小火球自动攻击\n绕圈躲怪，靠近晶体拾取经验。")
	if app._profile.frost_unlocked:
		easy_note.text += "\n" + Lang.t("霜针已解锁。切至普通，选择霜针作为副法术。")
	_refresh_combinations(app.menu_loadout.selection())


func _sync() -> void:
	if page == "home" or page == "trials":
		checkpoint = app.expedition.preview()
	var saved := checkpoint.has("stage")
	var swapped := _has_clear() and not saved
	primary_action = "trip" if saved else ("chapters" if swapped else "trial")
	main.text = Lang.t("继续远征") if saved else (Lang.t("灯火之旅") if swapped else Lang.t("三分钟试玩"))
	alt_label.text = Lang.t("三分钟试玩") if swapped else Lang.t("灯火之旅")
	alt.accessibility_name = alt_label.text
	alt_mark.symbol = "play" if swapped else "journey"
	alt_mark.queue_redraw()
	journey_progress.visible = not swapped
	journey_progress.text = "%d / 5" % C.Chapters.completed(app._profile.stamps)
	refresh_difficulty()
	if page == "maps":
		_refresh_maps()
	trip_summary.visible = saved
	if saved:
		var state := Lang.t("待出发") if checkpoint.ready else Lang.t("待选补给")
		trip_summary.text = "%d / 3  ·  %s  ·  %s" % [checkpoint.stage, Lang.t(Setup.LEVEL_NAMES[checkpoint.map]), state]
		trip_status.text = trip_summary.text
	elif checkpoint.has("error"):
		trip_status.text = Lang.t("继续点不可用，点此查看原因。")
	elif app._profile.expedition_unlocked:
		trip_status.text = Lang.t("从矿道或渡口出发，穿过盐场抵达灯城")
	else:
		trip_status.text = Lang.t("普通及以上难度通关任意正式地图后解锁")
	stamps_status.text = Lang.t("已收集 %d / %d 枚印章") % [app._profile.stamps.size(), app.PlayerProfile.STAMPS.size()]
	actions.stamps.accessibility_description = stamps_status.text
	actions.trip.accessibility_description = trip_status.text
	actions.gear.accessibility_description = build_detail.text
	alt.accessibility_description = journey_progress.text if journey_progress.visible else ""
	main.accessibility_description = trip_summary.text if saved else ""


func setup(owner_app: Node) -> void:
	app = owner_app
	name = "Entrance"
	app.main_menu.add_child(self)
	set_process(OS.has_feature("mobile"))
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	cover = TextureRect.new()
	cover.texture = preload("res://game/app/dusk.png")
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	menu_art.shader = preload("res://game/app/menu_art.gdshader")
	cover.material = menu_art
	cover.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(cover)
	cover.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade := TextureRect.new()
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.28, 0.48, 0.72])
	gradient.colors = PackedColorArray([Color("#02131c32"), Color("#02131c60"), Color("#02131c10"), TRANSPARENT])
	var field := GradientTexture2D.new()
	field.gradient = gradient
	shade.texture = field
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	content = Control.new()
	content.name = "Pages"
	add_child(content)
	_home()
	_build_maps()
	_build_trials()
	_build_training()
	_build_gear()
	_build_options()
	resized.connect(_layout)
	_layout()


func _remember(button: Button) -> void:
	last_action = button


func open(which: String) -> void:
	page = which
	for key in pages:
		pages[key].visible = which == key
	cover.modulate = Color.WHITE if which == "home" else Color(0.52, 0.62, 0.65)
	_layout()
	_sync()
	if last_action != null and last_action.is_visible_in_tree():
		last_action.grab_focus()
	else:
		first[which].grab_focus()
	if which == "home":
		for key in ["codex", "training", "options"]:
			actions[key].focus_neighbor_top = actions.gear.get_path()


func go_back() -> void:
	var last := page
	open("home")
	if actions.has(last):
		actions[last].grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or page == "home":
		return
	if event.is_action_pressed(&"pause") or event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		go_back()
