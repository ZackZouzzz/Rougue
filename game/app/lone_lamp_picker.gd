extends CenterContainer

const Lang = preload("res://game/ui/language.gd")

signal confirmed(branch: StringName)
signal cancelled

const Branch = preload("res://game/content/frost_branch.gd")
const USES := ["双针并射，集中打单体", "双针合一，贯穿长廊", "三向扇射，覆盖两翼"]
const COLORS := ["#95d9ed", "#ffc878", "#90edd0"]

var cards: Array[Button] = []
var confirm := Button.new()
var cancel := Button.new()
var _context: Label
var _hint: Label
var _selected := 0


func _ready() -> void:
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	add_child(stack)
	stack.add_child(_label(Lang.t("熄风矿道  ·  孤灯"), 32, Color("#ffe4aa")))
	_context = _label("", 17, Color("#c8deda"))
	stack.add_child(_context)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	stack.add_child(row)
	var group := ButtonGroup.new()
	for index in Branch.IDS.size():
		var id: StringName = Branch.IDS[index]
		var rule := Branch.rule(id)
		var card := Button.new()
		card.custom_minimum_size = Vector2(228, 206)
		card.toggle_mode = true
		card.button_group = group
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.accessibility_name = Lang.t(Branch.NAMES[id])
		card.pressed.connect(_select.bind(index))
		card.draw.connect(_draw_paths.bind(card, index))
		row.add_child(card)
		cards.append(card)
		var labels := VBoxContainer.new()
		labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
		labels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		labels.offset_top = 96
		labels.add_theme_constant_override("separation", 5)
		card.add_child(labels)
		labels.add_child(_label(Lang.t(Branch.NAMES[id]), 23, Color(COLORS[index])))
		labels.add_child(_label(Lang.t(USES[index]), 16, Color("#ebf6f4")))
		var stats := Lang.t("%d 枚 × %s 伤害   穿透 %d") % [int(rule.projectileCount),
			String.num(float(rule.baseDamage), 1), int(rule.pierce)]
		labels.add_child(_label(stats, 15, Color("#b8cdce")))
	_hint = _label("", 16, Color("#b9d4d1"))
	stack.add_child(_hint)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	stack.add_child(actions)
	for button: Button in [cancel, confirm]:
		button.custom_minimum_size.y = 48
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(button)
	confirm.size_flags_stretch_ratio = 2.0
	confirm.add_theme_color_override("font_color", Color("#ffdd96"))
	cancel.pressed.connect(cancelled.emit)
	confirm.pressed.connect(func(): confirmed.emit(Branch.IDS[_selected]))


func open(branch: StringName, seed_value: int) -> void:
	show()
	_context.text = Lang.t("单人  ·  普通难度  ·  巡夜人  ·  仅带霜针")
	if seed_value >= 0:
		_context.text += Lang.t("     同种子 %d") % seed_value
	cancel.text = Lang.t("返回结算") if seed_value >= 0 else Lang.t("返回主菜单")
	_select(maxi(0, Branch.IDS.find(branch)))


func _select(index: int) -> void:
	_selected = index
	cards[index].button_pressed = true
	cards[index].grab_focus()
	for card in cards:
		card.queue_redraw()
	confirm.text = Lang.t("开始挑战  ·  ") + Lang.t(Branch.NAMES[Branch.IDS[index]])
	_hint.text = Lang.t("点亮长廊灯获得圣光折射  ·  在圈外让霜针穿过灯芯")


func _label(title: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text = title
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	return label


func _draw_paths(card: Button, index: int) -> void:
	var tint := Color(COLORS[index])
	var w := card.size.x
	var start := Vector2(w * 0.22, 54)
	if index == _selected:
		card.draw_rect(Rect2(10, card.size.y - 9, w - 20, 3), tint)
	var angles := [[-4, 4], [0], [-18, 0, 18]]
	for angle in angles[index]:
		var direction := Vector2.RIGHT.rotated(deg_to_rad(angle))
		var end := start + direction * w * 0.54
		var width := 5.0 if index == 1 else 2.0
		card.draw_line(start, end, tint, width, true)
		var base := end - direction * 12.0
		var side := direction.orthogonal() * (width + 2)
		card.draw_colored_polygon(PackedVector2Array([end + direction * 3, base + side, base - side]), tint)
	card.draw_circle(start, 5.0, tint)
	if index == 1:
		for step in 5:
			card.draw_circle(start + Vector2(17 + step * 19, 0), 6.0, tint, false, 1.5, true)
