extends ColorRect
signal resolve(ticket: int, choice: String)
signal later
const Lang = preload("res://game/ui/language.gd")
const PendingPress = preload("res://game/ui/pending_press.gd")
const Events = preload("res://game/run/run_events.gd")
const GOLD := Color("#ffda90")
const MINT := Color("#91edd0")
const RED := Color("#ffad93")
const PALE := Color("#c1d2db")
var title: Label
var subtitle: Label
var preview: Label
var options: Array[Button] = []
var accept: Button
var skip: Button
var leave: Button
var ticket := 0
var selected := ""
var _preview_lines: Array[String] = []
var _ids: Array[String] = []
var _mode := ""


func _ready() -> void:
	color = Color(0.01, 0.04, 0.06, 0.77)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var style := _box(Color("#0d191e"), Color("#567572"))
	style.set_content_margin_all(23.0)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 730
	stack.add_theme_constant_override("separation", 13)
	panel.add_child(stack)
	title = _label(stack, GOLD, 31)
	subtitle = _label(stack, PALE, 17)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	stack.add_child(row)
	for i in 2:
		var button := Button.new()
		button.custom_minimum_size = Vector2(354, 144)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.pressed.connect(_select.bind(i))
		row.add_child(button)
		var lines := VBoxContainer.new()
		button.add_child(lines)
		lines.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		lines.alignment = BoxContainer.ALIGNMENT_CENTER
		lines.mouse_filter = MOUSE_FILTER_IGNORE
		lines.add_theme_constant_override("separation", 9)
		_label(lines, GOLD, 23)
		_label(lines, MINT, 18)
		_label(lines, RED, 17)
		options.append(button)
	preview = _label(stack, PALE, 17)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	stack.add_child(actions)
	leave = _action(actions, Lang.t("稍后再看"), PALE)
	skip = _action(actions, Lang.t("放弃本次"), RED)
	accept = _action(actions, "", GOLD)
	accept.add_theme_stylebox_override("normal", _box(Color("#214d43"), MINT.darkened(0.3)))
	accept.add_theme_stylebox_override("disabled", _box(Color("#172224"), Color("#37474a")))
	leave.pressed.connect(func(): later.emit())
	skip.pressed.connect(func(): resolve.emit(ticket, "skip"))
	accept.pressed.connect(func():
		if selected != "":
			resolve.emit(ticket, selected))


func _box(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	return style


func _action(row: Control, text: String, tint: Color) -> Button:
	var b := Button.new()
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 50
	b.text = text
	b.add_theme_color_override("font_color", tint)
	row.add_child(b)
	return b


func _label(parent: Control, tint: Color, px: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", tint)
	label.add_theme_font_size_override("font_size", px)
	parent.add_child(label)
	return label


func display(run) -> void:
	var ev: Events = run.events
	ticket = ev.ticket
	_mode = ev.kind
	_ids.assign(ev.options)
	_preview_lines.clear()
	title.text = Lang.t(Events.TITLES[_mode])
	if ev.nightmare:
		title.text += Lang.t(" · 噩梦")
	match _mode:
		"market": subtitle.text = Lang.t("选一份契约查看代价，签订后本局生效。放弃没有惩罚。")
		"camp": subtitle.text = Lang.t("任选一份补给，立即生效。")
		"trial": subtitle.text = Lang.t("完成可获 1 次免费升级，结算时地图材料 +%d。失败无惩罚。") % ev.reward()
	for i in options.size():
		var button := options[i]
		button.visible = i < _ids.size()
		if not button.visible:
			continue
		var id := _ids[i]
		button.disabled = not ev.allowed(run, id)
		var data := _description(id, ev, run.health.max_health, run.health.current_health)
		var lines := button.get_child(0)
		lines.get_child(0).text = Lang.t(Events.NAMES[id])
		lines.get_child(1).text = data[0]
		lines.get_child(2).text = data[1]
		_preview_lines.append(data[2])
	_select(-1)
	options[1 if options[0].disabled else 0].grab_focus()


func _select(index: int) -> void:
	PendingPress.cancel(accept)
	if index >= 0:
		options[index].grab_focus()
	selected = "" if index < 0 else _ids[index]
	accept.disabled = index < 0
	accept.text = Lang.t({"market": "确认签订", "trial": "接受委托", "camp": "领取补给"}[_mode])
	preview.text = Lang.t("战斗已暂停 · 选择上方一项，再确认") if index < 0 else _preview_lines[index]
	for i in options.size():
		var style := _box(Color("#223d40" if i == index else "#15272e"), GOLD if i == index else Color("#486568"))
		for state in ["normal", "hover", "pressed", "disabled"]:
			options[i].add_theme_stylebox_override(state, style)


func _description(id: String, ev: Events, hp: int, current: int) -> Array:
	var n := ev.nightmare
	var after := ev.hp_after(id, hp)
	var loss := Lang.t("生命上限 %d → %d    ·    当前生命 %d → %d") % [hp, after, current, mini(after, current)]
	match id:
		"fire":
			return [Lang.t("新火圈半径 +%d%%") % (130 if n else 100), Lang.t("火矢直击伤害 -%d%%") % (30 if n else 25), Lang.t("爆炸溅射和持续燃烧伤害不变")]
		"volt":
			return [Lang.t("电圈频率 ×%s") % ("2.5" if n else "2"), Lang.t("电圈半径 -%d%%") % (35 if n else 30), Lang.t("只改变周身电圈，不影响闪电链弹射")]
		"ice":
			return [Lang.t("冻结时长 +%d%%") % (100 if n else 80), Lang.t("移动速度 -%d%%") % (7 if n else 5), Lang.t("首领仍只减速，无法冻结")]
		"wind":
			return [Lang.t("移动速度 +%d%%") % (35 if n else 25), Lang.t("生命上限 -%d%%") % (20 if n else 15), loss]
		"glass":
			return [Lang.t("法术伤害 +%d%%") % (80 if n else 60), Lang.t("生命上限 -%d%%") % (35 if n else 30), loss]
		"heal":
			return [Lang.t("恢复 30 点生命"), Lang.t("生命已满" if hp == current else "不超过生命上限"), Lang.t("当前生命 %d → %d") % [current, mini(hp, current + 30)]]
		"roll":
			return [Lang.t("选卡刷新次数 +1"), Lang.t("仅本局有效"), Lang.t("升级时可多使用一次「换一批」")]
		"hunt":
			return [Lang.t("击败 %d 只敌人") % ev.hunt_target(), Lang.t("限时 %d 秒") % ev.seconds(id), Lang.t("从接受时开始计数，不额外刷怪")]
	return [Lang.t("坚持 %d 秒不受伤") % ev.seconds(id), Lang.t("生命受到伤害即失败"), Lang.t("护盾完全吸收的伤害不计入")]
