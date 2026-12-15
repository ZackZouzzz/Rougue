extends CenterContainer

signal back
signal depart(key: String)
const Lang = preload("res://game/ui/language.gd")
const Config = preload("res://game/content/combat_config.gd")
const Profile = preload("res://game/progression/player_profile.gd")
const Pathway = Config.Chapters
const GOLD := Color("#ffda90")
const MINT := Color("#87e1cd")
const PALE := Color("#ccdfdf")
const GRAY := Color("#9daeb2")
var cards := {}
var start := Button.new()
var _title: Label
var _caption: Label
var _reward: Label
var _details: Label
var _stamps: Dictionary
var _difficulty: String
var selected := ""


func _ready() -> void:
	var stack := VBoxContainer.new()
	add_child(stack)
	stack.add_theme_constant_override("separation", 10)
	_title = _label(stack, 30, GOLD)
	_caption = _label(stack, 17, PALE)
	var road := HBoxContainer.new()
	stack.add_child(road)
	road.add_theme_constant_override("separation", 28)
	for i in Pathway.STAGES.size():
		var lane := VBoxContainer.new()
		road.add_child(lane)
		lane.add_theme_constant_override("separation", 8)
		_label(lane, 17, GRAY).text = ["I", "II", "III", "IV", "V"][i]
		var group := VBoxContainer.new()
		group.alignment = BoxContainer.ALIGNMENT_CENTER
		group.size_flags_vertical = SIZE_EXPAND_FILL
		group.add_theme_constant_override("separation", 8)
		lane.add_child(group)
		for key in Pathway.STAGES[i]:
			var card := Button.new()
			group.add_child(card)
			card.custom_minimum_size = Vector2(152, 88)
			card.add_theme_font_size_override("font_size", 17)
			card.pressed.connect(_select.bind(key))
			cards[key] = card
			card.item_rect_changed.connect(queue_redraw)
	_reward = _label(stack, 21, GOLD)
	_details = _label(stack, 17, PALE)
	var actions := HBoxContainer.new()
	stack.add_child(actions)
	actions.add_theme_constant_override("separation", 12)
	var cancel := Button.new()
	cancel.text = Lang.t("返回菜单")
	cancel.pressed.connect(func(): back.emit())
	start.pressed.connect(func(): depart.emit(selected))
	for b: Button in [cancel, start]:
		actions.add_child(b)
		b.custom_minimum_size.y = 48
		b.size_flags_horizontal = SIZE_EXPAND_FILL


func _draw() -> void:
	if not is_visible_in_tree() or selected.is_empty():
		return
	for i in range(1, Pathway.STAGES.size()):
		for left in Pathway.STAGES[i - 1]:
			for right in Pathway.STAGES[i]:
				var a: Button = cards[left]
				var b: Button = cards[right]
				var from := a.global_position - global_position + Vector2(a.size.x, a.size.y * 0.5)
				var to := b.global_position - global_position + Vector2(0, b.size.y * 0.5)
				var elbow := Vector2((from.x + to.x) * 0.5, from.y)
				var line := PackedVector2Array([from, elbow, Vector2(elbow.x, to.y), to])
				var color := GOLD if _stamps.has(left) and Pathway.available(right, _stamps) else Color("#425e60")
				draw_polyline(line, color, 2.0, true)
				draw_circle(to, 3.5, color)


func _label(parent: Control, size_px: int, tint: Color) -> Label:
	var node := Label.new()
	parent.add_child(node)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.add_theme_font_size_override("font_size", size_px)
	node.add_theme_color_override("font_color", tint)
	return node


func open(profile: Profile, difficulty: StringName) -> void:
	_stamps = profile.stamps
	_difficulty = Lang.t(Config.DIFFICULTY_NAMES[difficulty])
	var done := Pathway.completed(_stamps)
	_title.text = Lang.t("灯火之旅  ·  %d / 5") % done
	_caption.text = Lang.t("第二章任选一路即可继续  ·  自由选关的普通及以上印章也计入进度")
	if done == 5:
		_caption.text = Lang.t("五章已通关  ·  可补齐分支奖励，或在主菜单切换困难与噩梦")
	_select(Pathway.suggested(_stamps))


func _select(key: String) -> void:
	selected = key
	queue_redraw()
	for id in cards:
		var card: Button = cards[id]
		var cleared := _stamps.has(id)
		var unlocked := Pathway.available(id, _stamps)
		var status := Lang.t("已盖章") if cleared else Lang.t("可挑战" if unlocked else "未解锁")
		card.text = Lang.t(Profile.STAMPS[id]) + "\n" + status
		var tint := GOLD if cleared else (MINT if unlocked else GRAY)
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#213b3d" if key == id else "#142326")
		style.border_color = GOLD if key == id else (tint.darkened(0.48))
		style.set_border_width_all(2 if key == id else 1)
		style.set_corner_radius_all(9)
		for state in ["normal", "hover", "pressed"]:
			card.add_theme_stylebox_override(state, style)
		for state in ["font_color", "font_focus_color", "font_hover_color"]:
			card.add_theme_color_override(state, tint)
	cards[key].grab_focus()
	var rule: Array = Pathway.CARDS[Pathway.card_for(key)]
	var need: StringName = rule[3]
	var condition: String
	match need:
		&"fusion": condition = Lang.t("任意融合技")
		&"evolution": condition = Lang.t("任意终极或传说进化")
		_: condition = Lang.t(Config.Skills.row(need)[0])
	_reward.text = Lang.t("已入卡池 · %s" if _stamps.has(key) else "首通奖励 · %s") % Lang.t(rule[1])
	_details.text = Lang.t("局内先学 %s") % condition + "   ·   " + Lang.t(rule[2])
	start.disabled = not Pathway.available(key, _stamps)
	if start.disabled:
		start.text = Lang.t("先通关第 %d 章") % (Pathway.completed(_stamps) + 1)
	else:
		start.text = Lang.t("出发 · %s · %s") % [_difficulty, Lang.t(Profile.STAMPS[key])]
