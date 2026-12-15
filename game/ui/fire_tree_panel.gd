extends PanelContainer

signal track_requested(key: StringName)

const Lang = preload("res://game/ui/language.gd")
const Skills = preload("res://game/progression/skill_tree.gd")
const Progress = preload("res://game/progression/run_progression.gd")
const GOLD := Color("#ffcf80")
const MINT := Color("#81e3ca")
const GRAY := Color("#a1b3bb")
var refresh := Button.new()
var fusion_tab := Button.new()
var guide_buttons := {}
var _tree := VBoxContainer.new()
var _recipes := VBoxContainer.new()
var _nodes := {}
var _tiles := {}
var tabs: Array[Button] = []
var _key: StringName
var _cap := 1
var _offers: Array[StringName] = []
var _detail := Label.new()
var _goal := Label.new()
var _owned: Dictionary


func _ready() -> void:
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = 54
	offset_right = 462
	offset_top = -226
	offset_bottom = 226
	var box := StyleBoxFlat.new()
	box.bg_color = Color("#111d22")
	box.border_color = Color("#765436")
	box.set_border_width_all(1)
	box.set_corner_radius_all(12)
	box.set_content_margin_all(14)
	add_theme_stylebox_override("panel", box)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 7)
	add_child(stack)
	var heading := HBoxContainer.new()
	stack.add_child(heading)
	for i in 2:
		var tab := Button.new()
		tab.toggle_mode = true
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		tab.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		tab.pressed.connect(func(): select_tree(tab.get_meta("key")))
		heading.add_child(tab)
		tabs.append(tab)
	fusion_tab.text = Lang.t("融合")
	fusion_tab.size_flags_horizontal = SIZE_EXPAND_FILL
	fusion_tab.toggle_mode = true
	fusion_tab.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	fusion_tab.add_theme_color_override("font_pressed_color", GOLD)
	fusion_tab.pressed.connect(show_recipes)
	heading.add_child(fusion_tab)
	refresh.custom_minimum_size = Vector2(120, 44)
	refresh.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	heading.add_child(refresh)
	_tree.add_theme_constant_override("separation", 7)
	_tree.size_flags_vertical = SIZE_EXPAND_FILL
	stack.add_child(_tree)
	stack.add_child(_recipes)
	_recipes.size_flags_vertical = SIZE_EXPAND_FILL
	_recipes.add_theme_constant_override("separation", 8)
	_tree.add_child(_node(0))
	for depth in 3:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 7)
		_tree.add_child(row)
		for col in 3:
			row.add_child(_node(1 + col * 3 + depth))
	_tree.add_child(_node(10))
	_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_goal.add_theme_font_size_override("font_size", 16)
	_goal.add_theme_color_override("font_color", GOLD)
	_tree.add_child(_goal)
	_tree.add_child(HSeparator.new())
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.size_flags_vertical = SIZE_EXPAND_FILL
	_detail.add_theme_font_size_override("font_size", 16)
	_tree.add_child(_detail)


func _node(index: int) -> Button:
	var b := Button.new()
	_tiles[index] = b
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 43
	b.add_theme_font_size_override("font_size", 17)
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.pressed.connect(func(): _preview(Skills.TREES[_key][index]))
	return b


func display(p: Progress) -> void:
	visible = p.trees_enabled
	if not visible:
		return
	_owned = p.upgrade_stacks
	_cap = p.evolution_limit
	_offers = p.offer_options
	var keys := p.equipped_spells()
	for i in tabs.size():
		tabs[i].visible = i < keys.size()
		if tabs[i].visible:
			tabs[i].text = Lang.t(Skills.LABELS[keys[i]])
			tabs[i].set_meta("key", keys[i])
	refresh.text = Lang.t("换一批 · %d") % p.rerolls
	refresh.disabled = p.rerolls == 0 or Progress.GENERIC_OPTIONS.all(func(id): return id in p.offer_options)
	_build_recipes(p, Skills.recipes(keys))
	var first := Skills.spell(_offers[0])
	select_tree(first if first != &"" else keys[0])


func select_tree(key: StringName) -> void:
	_tree.show()
	_recipes.hide()
	fusion_tab.button_pressed = false
	_key = key
	for tab in tabs:
		if tab.visible:
			tab.button_pressed = tab.get_meta("key") == key
			tab.add_theme_color_override("font_pressed_color", GOLD)
	_nodes.clear()
	for i in 11:
		var tile: Button = _tiles[i]
		var id: StringName = Skills.TREES[key][i]
		_nodes[id] = tile
		tile.text = Lang.t(Skills.row(id)[0])
		tile.add_theme_font_size_override("font_size", 15 if tile.text.length() >= 11 and i != 10 else 17)
	for id in _nodes:
		var b: Button = _nodes[id]
		var learned := _owned.has(id)
		var color := MINT if learned else (GOLD if Skills.unlocked(id, _owned, _cap) else GRAY)
		var skin := StyleBoxFlat.new()
		skin.bg_color = Color("#1e4642") if learned else (Color("#483324") if color == GOLD else Color("#202c31"))
		skin.border_color = color if id in _offers else skin.bg_color
		skin.set_border_width_all(2)
		skin.set_corner_radius_all(6)
		b.add_theme_stylebox_override("normal", skin)
		b.add_theme_color_override("font_color", color)
	var goal := "炼狱需要死亡余烬和任意两列满级 · %d/2" if key == &"spell_fire" else "任意两列满级 · %d/2"
	_goal.text = Lang.t(goal) % mini(2, Skills.completed(key, _owned))
	if Skills.evolutions(_owned) >= _cap and not _owned.has(Skills.TREES[key].back()):
		_goal.text = Lang.t("本局终极进化已满")
	_detail.text = Lang.t("青色已学 · 金色可学 · 灰色未解锁\n点按技能查看效果，选左侧卡牌学习")


func show_recipes() -> void:
	if not fusion_tab.visible:
		return
	for tab in tabs:
		tab.button_pressed = false
	fusion_tab.button_pressed = true
	_tree.hide()
	_recipes.show()


func _line(parent: Control, value: String, tint: Color, size := 16) -> Label:
	var line := Label.new()
	line.text = value
	line.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_theme_color_override("font_color", tint)
	line.add_theme_font_size_override("font_size", size)
	parent.add_child(line)
	return line


func _build_recipes(p: Progress, keys: Array[StringName]) -> void:
	guide_buttons.clear()
	for child in _recipes.get_children():
		_recipes.remove_child(child)
		child.queue_free()
	fusion_tab.visible = not keys.is_empty()
	if keys.is_empty():
		return
	var available := false
	for key in keys:
		var recipe: Dictionary = Skills.Fusion.RECIPES[key]
		available = available or key in _offers or recipe.legend in _offers
		var card := PanelContainer.new()
		var skin := StyleBoxFlat.new()
		skin.bg_color = Color("#1b3537") if _owned.has(key) else Color("#202d33")
		skin.set_corner_radius_all(8)
		skin.set_content_margin_all(8)
		if key == p.tracked_recipe:
			skin.border_color = GOLD
			skin.set_border_width_all(1)
		card.add_theme_stylebox_override("panel", skin)
		_recipes.add_child(card)
		var body := VBoxContainer.new()
		body.add_theme_constant_override("separation", 2)
		card.add_child(body)
		var heading := HBoxContainer.new()
		body.add_child(heading)
		var title := Lang.t(recipe.name)
		if _owned.has(key):
			title += " · " + Lang.t("已学")
		_line(heading, title, MINT if _owned.has(key) else GOLD, 18)
		var guide := Button.new()
		guide_buttons[key] = guide
		guide.custom_minimum_size = Vector2(106, 40)
		guide.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		guide.text = Lang.t("取消追踪") if key == p.tracked_recipe else Lang.t("追踪")
		guide.add_theme_font_size_override("font_size", 16)
		guide.pressed.connect(func(): track_requested.emit(key))
		heading.add_child(guide)
		var needs := HBoxContainer.new()
		body.add_child(needs)
		for id in recipe.needs:
			_line(needs, Lang.t(Skills.row(id)[0]), MINT if _owned.has(id) else GRAY, 16)
		var info := _line(body, Lang.t(recipe.description), Color.WHITE, 15)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var state := ""
		if _owned.has(recipe.legend):
			state = Lang.t("已进化")
		elif Skills.evolutions(_owned) >= _cap:
			state = Lang.t("进化名额已满")
		else:
			state = "%d/3 + %d/3" % [mini(3, Skills.learned(Skills.spell(recipe.needs[0]), _owned)),
				mini(3, Skills.learned(Skills.spell(recipe.needs[1]), _owned))]
		_line(body, Lang.t(recipe.title) + "  ·  " + state, GOLD, 15)
		if _owned.has(key) or keys.size() == 1:
			var detail := _line(body, Lang.t(recipe.effect), MINT, 15)
			detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line(_recipes, Lang.t("追踪后优先推荐所需技能"), MINT, 15)
	_line(_recipes, Lang.t("两系各学 3 项后可进化，占用 1 个名额"), GRAY, 15)
	fusion_tab.text = Lang.t("融合") + (" +" if available else "")


func _preview(id: StringName) -> void:
	var row := Skills.row(id)
	var state := Lang.t("已习得") if _owned.has(id) else Lang.t("已解锁")
	if not _owned.has(id) and not Skills.unlocked(id, _owned, _cap):
		state = Lang.t("需要 %s") % Lang.t(Skills.row(row[2])[0]) if id != Skills.TREES[_key].back() else Lang.t("终极进化")
	_detail.text = "%s · %s\n%s" % [Lang.t(row[0]), state, Lang.t(row[1])]
