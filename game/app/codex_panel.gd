extends CenterContainer
signal back
const Lang = preload("res://game/ui/language.gd")
const Profile = preload("res://game/progression/player_profile.gd")
const Codex = Profile.Codex
const Skills = preload("res://game/progression/skill_tree.gd")
const GOLD := Color("#ffda90")
const MINT := Color("#93e9d8")
const PALE := Color("#cfdddd")
const COLORS := ["#ffad79", "#99e7ff", "#d4b1ff", "#84e6bb", "#ff9db4", "#ffda90"]
var profile: Profile
var tabs: Array[Button] = []
var tiles: Array[Button] = []
var grid := GridContainer.new()
var title: Label
var hint: Label
var detail: Label
var effect: Label
var confirm: Button
var cancel: Button
var selected: StringName
var page := 0
var pending := false


func _ready() -> void:
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 9)
	add_child(stack)
	title = _label(stack, GOLD, 26)
	var bar := HBoxContainer.new()
	stack.add_child(bar)
	for name_key in ["精华兑换", "战斗成就", "通关收藏"]:
		var b := _button(bar)
		b.text = Lang.t(name_key)
		b.pressed.connect(_page.bind(tabs.size()))
		tabs.append(b)
	hint = _label(stack, PALE, 16)
	stack.add_child(grid)
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 9)
	for i in 6:
		var tile := _button(grid)
		tile.add_theme_font_size_override("font_size", 17)
		tile.pressed.connect(_pick.bind(i))
		tiles.append(tile)
	detail = _label(stack, GOLD, 20)
	effect = _label(stack, PALE, 17)
	var actions := HBoxContainer.new()
	stack.add_child(actions)
	cancel = _button(actions)
	cancel.pressed.connect(close)
	confirm = _button(actions)
	confirm.pressed.connect(_act)


func _button(parent: Control) -> Button:
	var b := Button.new()
	b.custom_minimum_size.y = 46
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(b)
	return b


func _label(parent: Control, tint: Color, px: int) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", tint)
	l.add_theme_font_size_override("font_size", px)
	parent.add_child(l)
	return l


func open(data: Profile) -> void:
	profile = data
	_page(0)


func close() -> void:
	if pending:
		pending = false
		_refresh()
	else:
		back.emit()


func _page(index: int) -> void:
	page = index
	grid.columns = 2 if page == 1 else 3
	for i in tabs.size():
		tabs[i].add_theme_color_override("font_color", GOLD if i == page else PALE)
	_pick(0)


func _pick(index: int) -> void:
	pending = false
	selected = Codex.CARDS.keys()[index + (6 if page == 1 else 0)]
	_refresh()
	tiles[index].grab_focus()


func _refresh() -> void:
	var book := profile.codex
	var equipped := Lang.t(Codex.CARDS[book.equipped][1]) if book.equipped != "" else Lang.t("未带入")
	title.text = Lang.t("灯火图鉴   ·   入池  %s") % equipped
	hint.text = Lang.t(["普通 / 困难 / 噩梦通关 +3 / 4 / 5，失败满 60 秒 +1，自选 1 张加入候选池",
		"普通及以上正式地图累计，达标自动解锁。带入后仍需在局内选卡。",
		"六张正式地图的最高通关难度  ·  旧印章按普通计入"][page])
	for i in tiles.size():
		var tile := tiles[i]
		tile.visible = page != 1 or i < 4
		if not tile.visible:
			continue
		var id: StringName = Codex.CARDS.keys()[i + (6 if page == 1 else 0)]
		var row: Array = Codex.CARDS[id]
		var key: String = row[0]
		var state := Lang.t("已收录") if book.unlocked(id) else Lang.t("未解锁")
		if book.equipped == String(id):
			state = Lang.t("已带入")
		var color := Color(COLORS[i])
		tile.custom_minimum_size = Vector2(411 if page == 1 else 270, 76)
		match page:
			0:
				tile.text = "%s  ·  %d\n%s  ·  %s" % [Lang.t(Codex.ESSENCE[key]), book.wallets[key], Lang.t(row[1]), state]
			1:
				tile.text = "%s  %d / %d\n%s  ·  %s" % [Lang.t(Codex.GOALS[key]), book.records[key], Codex.TARGETS[key], Lang.t(row[1]), state]
			2:
				var rank: int = book.ranks[key]
				tile.text = Lang.t(Profile.STAMPS[key]) + "\n" + Lang.t(["未完成", "普通", "困难", "噩梦"][rank])
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#203a3d" if id == selected else "#142529")
		style.border_color = color if id == selected else Color("#385358")
		style.set_border_width_all(2 if id == selected else 1)
		style.set_corner_radius_all(8)
		for state_key in ["normal", "hover", "pressed"]:
			tile.add_theme_stylebox_override(state_key, style)
		tile.add_theme_color_override("font_color", color)
	cancel.text = Lang.t("取消兑换" if pending else "返回菜单")
	if page == 2:
		detail.text = Lang.t("普通以上 %d/6   ·   困难以上 %d/6   ·   噩梦 %d/6") % [book.cleared(1), book.cleared(2), book.cleared(3)]
		effect.text = Lang.t("已解锁荒原灯饰 · 余烬盏" if book.fire_charm else "学会点燃并通关，解锁荒原灯饰「余烬盏」")
		confirm.disabled = book.cleared(2) < 6
		confirm.text = Lang.t("六图困难通关 · 金辉披风" if confirm.disabled else ("卸下金辉披风" if book.gold else "穿上金辉披风"))
		return
	var row: Array = Codex.CARDS[selected]
	var key: String = row[0]
	var need: StringName = row[3]
	var req: String
	match need:
		&"fusion": req = Lang.t("任意融合技")
		&"evolution": req = Lang.t("任意终极或传说进化")
		_: req = Lang.t(Skills.row(need)[0])
	var source := Lang.t(Profile.STAMPS[key]) if page == 0 else Lang.t(Codex.GOALS[key])
	detail.text = source + "   ·   " + Lang.t(row[1]) + "   ·   " + Lang.t("局内先学 %s") % req
	effect.text = Lang.t(row[2])
	confirm.disabled = false
	if book.unlocked(selected):
		confirm.text = Lang.t("移出候选池" if book.equipped == String(selected) else "带入候选池")
	elif page == 1:
		confirm.disabled = true
		confirm.text = Lang.t("达标自动解锁")
	else:
		confirm.disabled = book.wallets[key] < Codex.COST
		confirm.text = Lang.t("确认兑换并带入 · %d %s" if pending else "解锁并带入 · %d %s") % [Codex.COST, Lang.t(Codex.ESSENCE[key])]


func _act() -> void:
	if confirm.disabled:
		return
	var purchase := page == 0 and not profile.codex.unlocked(selected)
	if purchase and not pending:
		pending = true
		_refresh()
		return
	var ok := profile.toggle_gold() if page == 2 else profile.choose_card(selected, purchase)
	pending = false
	_refresh()
	if not ok:
		effect.text = Lang.t("保存失败，请重试")
