extends CenterContainer

signal back
signal visit(key: String)
const Profile = preload("res://game/progression/player_profile.gd")
const Config = preload("res://game/content/combat_config.gd")
const GOALS := [
	"点亮三灯，击败守门兽", "过河点亮末台，击败守门兽", "长廊折射，击败守门兽", "避开潮水，击败守门兽",
	"四区选二，击败司灯官", "契约 · 普通档巡夜人，只带霜针，可选分支", "从矿道出发，完成三段远征", "从渡口出发，完成三段远征",
	"沿溪过桥，点亮祭坛并击败守门兽"]
var cards: Array[Button] = []
var title := Label.new()
var hint := Label.new()
var start := Button.new()
var selected := 0
var _diff := ""
var _unlocked := false


func _ready() -> void:
	var stack := VBoxContainer.new()
	add_child(stack)
	stack.add_theme_constant_override("separation", 14)
	stack.custom_minimum_size.x = 756
	_caption(stack, title, 30, Color("#ffda90"))
	var info := Label.new()
	info.text = "普通及以上难度通关盖章   ·   单人和合作共用个人最佳用时   ·   再次完成可刷新纪录"
	_caption(stack, info, 16, Color("#acc6c7"))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	stack.add_child(grid)
	for i in Profile.STAMPS.size():
		var card := Button.new()
		grid.add_child(card)
		card.custom_minimum_size = Vector2(180, 86)
		card.size_flags_horizontal = SIZE_EXPAND_FILL
		card.add_theme_font_size_override("font_size", 19)
		card.pressed.connect(_select.bind(i))
		cards.append(card)
	_caption(stack, hint, 17, Color("#87e1cd"))
	var actions := HBoxContainer.new()
	stack.add_child(actions)
	actions.add_theme_constant_override("separation", 12)
	var cancel := Button.new()
	cancel.text = "返回菜单"
	cancel.pressed.connect(func(): back.emit())
	start.pressed.connect(func(): visit.emit(Profile.STAMPS.keys()[selected]))
	for button: Button in [cancel, start]:
		actions.add_child(button)
		button.custom_minimum_size.y = 46
		button.size_flags_horizontal = SIZE_EXPAND_FILL


func _caption(parent: Control, label: Label, size_px: int, tint: Color) -> void:
	parent.add_child(label)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", tint)


func open(profile: Profile, difficulty: StringName) -> void:
	_diff = Config.DIFFICULTY_NAMES[Config.NORMAL if difficulty == Config.EASY else difficulty]
	_unlocked = profile.expedition_unlocked
	title.text = "地图印章   ·   %d / %d" % [profile.stamps.size(), cards.size()]
	for i in cards.size():
		var key: String = Profile.STAMPS.keys()[i]
		var ms := int(profile.stamps.get(key, 0))
		var status := "未完成" if ms <= 0 else "%02d:%02d.%02d" % [ms / 60000, ms / 1000 % 60, ms / 10 % 100]
		cards[i].text = ("◆  " if ms else "◇  ") + Profile.STAMPS[key] + "\n" + status
		var tint := Color("#ffd78d") if ms else Color("#b0c6c8")
		for state in ["font_color", "font_hover_color", "font_focus_color"]:
			cards[i].add_theme_color_override(state, tint)
	_select(selected)


func _select(index: int) -> void:
	selected = index
	for i in cards.size():
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#18383a" if i == index else "#142529")
		style.border_color = Color("#87e1cd" if i == index else "#385358")
		style.set_border_width_all(2 if i == index else 1)
		style.set_corner_radius_all(8)
		for key in ["normal", "hover", "pressed"]:
			cards[i].add_theme_stylebox_override(key, style)
	cards[index].grab_focus()
	hint.text = GOALS[index]
	start.disabled = false
	var key: String = Profile.STAMPS.keys()[index]
	if key.begins_with("trip_"):
		start.text = "单人远征 · 优先继续存档" if _unlocked else "普通通关一张正式地图后开放"
		start.disabled = not _unlocked
	elif key == "lone_lamp":
		start.text = "挑战契约 · 选择霜针分支"
	else:
		start.text = "单人出发 · " + _diff + " · " + Profile.STAMPS.values()[index]
