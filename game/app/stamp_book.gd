extends CenterContainer

const Lang = preload("res://game/ui/language.gd")

signal back
signal visit(key: String)
const Profile = preload("res://game/progression/player_profile.gd")
const Config = preload("res://game/content/combat_config.gd")
const Setup = Profile.Setup
const GOALS := [
	"点亮三灯，击败守门兽", "过河点亮末台，击败守门兽", "长廊折射，击败守门兽", "避开潮水，击败守门兽",
	"四区选二，击败司灯官", "契约 · 普通档巡夜人，只带霜针，可选分支", "从矿道出发，完成三段远征", "从渡口出发，完成三段远征",
	"沿溪过桥，点亮祭坛并击败守门兽",
	"逆流 · 首潮方向对调，仍有 3 秒预警。西灯起手先淹南侧。",
	"双岸 · 桥头灯、塔下灯都点亮后，才能给渡口末台充能。",
	"守夜 · 精英每 2 秒转向。橙色正面减伤 35%，绕到青色背面增伤 65%。"]
var cards: Array[Button] = []
var title := Label.new()
var hint := Label.new()
var start := Button.new()
var selected := 0
var _diff := ""
var _unlocked := false
var _profile: Profile
var difficulty_button := Button.new()
var contract_difficulty := Config.NORMAL


func _ready() -> void:
	var stack := VBoxContainer.new()
	add_child(stack)
	stack.add_theme_constant_override("separation", 10)
	stack.custom_minimum_size.x = 756
	_caption(stack, title, 30, Color("#ffda90"))
	var info := Label.new()
	info.text = Lang.t("普通及以上难度通关盖章   ·   再次完成可刷新个人最佳用时")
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
		card.add_theme_font_size_override("font_size", 17)
		card.pressed.connect(_select.bind(i))
		cards.append(card)
	_caption(stack, hint, 17, Color("#87e1cd"))
	var actions := HBoxContainer.new()
	stack.add_child(actions)
	actions.add_theme_constant_override("separation", 12)
	var cancel := Button.new()
	cancel.text = Lang.t("返回菜单")
	cancel.pressed.connect(func(): back.emit())
	start.pressed.connect(func(): visit.emit(Profile.STAMPS.keys()[selected]))
	difficulty_button.pressed.connect(func():
		var options := Setup.CONTRACT_DIFFICULTIES
		contract_difficulty = options[(options.find(contract_difficulty) + 1) % options.size()]
		_update_difficulty())
	for button: Button in [cancel, difficulty_button, start]:
		actions.add_child(button)
		button.custom_minimum_size.y = 46
		button.size_flags_horizontal = SIZE_EXPAND_FILL


func _caption(parent: Control, label: Label, size_px: int, tint: Color) -> void:
	parent.add_child(label)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", tint)


func open(profile: Profile, difficulty: StringName) -> void:
	_profile = profile
	contract_difficulty = difficulty if difficulty in Setup.CONTRACT_DIFFICULTIES else Config.NORMAL
	_update_difficulty()
	_diff = Lang.t(Config.DIFFICULTY_NAMES[contract_difficulty])
	_unlocked = profile.expedition_unlocked
	title.text = Lang.t("地图印章   ·   %d / %d") % [profile.stamps.size(), cards.size()]
	for i in cards.size():
		var key: String = Profile.STAMPS.keys()[i]
		var ms := int(profile.stamps.get(key, 0))
		var status := Lang.t("未完成") if ms <= 0 else "%02d:%02d.%02d" % [ms / 60000, ms / 1000 % 60, ms / 10 % 100]
		var contract := key in Setup.CONTRACTS
		if contract and not profile.can_contract(key):
			status = Lang.t("尚未解锁")
		cards[i].text = ("◆  " if ms else ("☆  " if contract else "◇  ")) + Lang.t(Profile.STAMPS[key]) + "\n" + status
		var tint := Color("#ffd78d") if ms else (Color("#90ebd3") if contract else Color("#b0c6c8"))
		for state in ["font_color", "font_hover_color", "font_focus_color"]:
			cards[i].add_theme_color_override(state, tint)
	_select(selected)


func _update_difficulty() -> void:
	difficulty_button.text = Lang.t("难度 · %s") % Lang.t(Config.DIFFICULTY_NAMES[contract_difficulty]) + "  ›"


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
	hint.text = Lang.t(GOALS[index])
	start.disabled = false
	var key: String = Profile.STAMPS.keys()[index]
	difficulty_button.visible = key in Setup.CONTRACTS
	if difficulty_button.visible:
		var unlocked := _profile.can_contract(key)
		var stage := Lang.t(Setup.LEVEL_NAMES[Setup.CONTRACTS[key]])
		difficulty_button.disabled = not unlocked
		start.disabled = not unlocked
		start.text = Lang.t("挑战契约 · %s") % stage if unlocked else Lang.t("先通关%s") % stage
	elif key.begins_with("trip_"):
		start.text = Lang.t("单人远征 · 优先继续存档") if _unlocked else Lang.t("普通通关一张正式地图后开放")
		start.disabled = not _unlocked
	elif key == "lone_lamp":
		start.text = Lang.t("挑战契约 · 选择霜针分支")
	else:
		start.text = Lang.t("单人出发 · ") + _diff + " · " + Lang.t(Profile.STAMPS.values()[index])
