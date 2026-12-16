extends CenterContainer

const Lang = preload("res://game/ui/language.gd")
const PendingPress = preload("res://game/ui/pending_press.gd")
## Solo and party itinerary, camp choices and departure review share one layout.
signal mark_route(index: int)
signal depart
signal claim(id: String)
signal back
signal abandon

const Trip = preload("res://game/progression/expedition.gd")
const Heroes = preload("res://game/content/hero_catalog.gd")
const Config = preload("res://game/content/combat_config.gd")
const GOLD := Color("#ffda90")
const INK := Color("#e2efed")
const MINT := Color("#87e1cd")
const MUTED := Color("#acc6c7")

var team := Label.new()
var title := Label.new()
var trail := HBoxContainer.new()
var status := Label.new()
var equipment := HBoxContainer.new()
var hero := OptionButton.new()
var secondary := OptionButton.new()
var row := HBoxContainer.new()
var cards: Array[Button] = []
var hint := Label.new()
var confirm := Button.new()
var cancel := Button.new()
var reset := Button.new()
var selected := 0
var mode := ""
var seed_value := 0
var difficulty: StringName
var _frost := false
var _choices: Array = []
var _trail_labels: Array[Label] = []


func _ready() -> void:
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 848
	stack.add_theme_constant_override("separation", 10)
	add_child(stack)
	_label(stack, title, 30, GOLD)
	stack.add_child(trail)
	for i in 3:
		if i:
			var arrow := Label.new()
			_label(trail, arrow, 17, MUTED)
			arrow.text = "──›"
		var step := Label.new()
		_label(trail, step, 19, INK)
		step.size_flags_horizontal = SIZE_EXPAND_FILL
		_trail_labels.append(step)
	_label(stack, status, 16, MUTED)
	stack.add_child(equipment)
	for picker: OptionButton in [hero, secondary]:
		equipment.add_child(picker)
		_style_button(picker)
		picker.alignment = HORIZONTAL_ALIGNMENT_CENTER
	hero.add_item(Lang.t("守灯人  ·  火矢"))
	hero.add_item(Lang.t("巡夜人  ·  霜针"))
	hero.item_selected.connect(func(_index: int): _secondary(secondary.get_selected_metadata()))
	stack.add_child(row)
	row.add_theme_constant_override("separation", 12)
	_label(stack, team, 16, GOLD)
	team.hide()
	_label(stack, hint, 16, MINT)
	var actions := HBoxContainer.new()
	stack.add_child(actions)
	actions.add_theme_constant_override("separation", 10)
	for button: Button in [cancel, reset, confirm]:
		actions.add_child(button)
		_style_button(button)
	confirm.add_theme_color_override("font_color", GOLD)
	confirm.size_flags_stretch_ratio = 1.5
	cancel.pressed.connect(_cancel)
	reset.pressed.connect(_ask_abandon)
	confirm.pressed.connect(_confirm)


func _style_button(button: Button) -> void:
	button.custom_minimum_size.y = 46
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _label(parent: Control, label: Label, size: int, tint: Color) -> void:
	parent.add_child(label)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)


func _begin(next_mode: String, heading: String, stage: int, route := "") -> void:
	PendingPress.cancel_in(self)
	team.hide()
	confirm.disabled = false
	hero.disabled = false
	secondary.disabled = false
	mode = next_mode
	selected = 0
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()
	cards.clear()
	title.text = heading
	trail.visible = stage >= 0
	row.visible = stage >= 0
	equipment.visible = mode == "route"
	confirm.visible = stage >= 0
	reset.visible = mode in ["claim", "ready"]
	reset.text = Lang.t("放弃远征")
	cancel.text = Lang.t("返回菜单") if not reset.visible else Lang.t("保存并退出")
	for i in 3:
		var label := _trail_labels[i]
		var origin := Lang.t("矿道 / 渡口") if route.is_empty() else (Lang.t("熄风矿道") if route == "mine" else Lang.t("断桥渡口"))
		label.text = ("✓  " if i < stage else "0%d   " % (i + 1)) + [origin, Lang.t("潮汐盐场"), Lang.t("长夜灯城")][i]
		label.add_theme_color_override("font_color", GOLD if i == stage else (MINT if i < stage else MUTED))


func message(heading: String, text: String) -> void:
	_begin("message", heading, -1)
	status.text = text
	hint.text = Lang.t("三分钟试玩和单图模式仍可从主菜单进入")
	cancel.grab_focus()


func routes(profile: RefCounted, seed_id: int, diff: StringName, hero_id: StringName, spell: StringName) -> void:
	_begin("route", Lang.t("三段远征  ·  选择起点"), 0)
	seed_value = seed_id
	difficulty = diff
	_frost = profile.frost_unlocked
	hero.select(1 if hero_id == Heroes.NIGHTWATCH else 0)
	_secondary(spell)
	status.text = Lang.t("单人  ·  %s  ·  种子 %d      终点四区选二，未点亮的两区支援司灯官") % [Lang.t(Config.DIFFICULTY_NAMES[diff]), seed_id]
	_card(Lang.t("熄风矿道"), Lang.t("点亮长廊与岔路灯，击败两名精英\n小心两翼射手，借灯芯折射"), Lang.t("归途结  ·  返阵收取经验"), MINT)
	_card(Lang.t("断桥渡口"), Lang.t("开桥或撤防，过河点末台，击败两名精英\n留意桥头挡板与浅滩追兵"), Lang.t("铜漏  ·  守圈抵挡伤害"), GOLD)
	hint.text = Lang.t("终点支援   钟楼波纹  ·  炮台射线  ·  工坊护甲  ·  驿站援军")
	_select(0)


func _secondary(preferred: StringName) -> void:
	secondary.clear()
	for id: StringName in [&""] + Config.spell_ids():
		if Heroes.allows_secondary(Heroes.initial_heroes()[hero.selected], id, _frost):
			secondary.add_item(Lang.t("副法术  ·  ") + (Lang.t("无") if id == &"" else String(Lang.t(Config.spell(id).name))))
			secondary.set_item_metadata(secondary.item_count - 1, id)
			if id == preferred:
				secondary.select(secondary.item_count - 1)


func camp(trip: Trip, preferred_index := 0) -> void:
	var d := trip.data
	var next := Lang.t("潮汐盐场") if d.stage == 1 else Lang.t("长夜灯城")
	_begin("ready" if d.ready else "claim", Lang.t("整备完成  ·  ") + next if d.ready else Lang.t("补给站  ·  任选一项"), int(d.stage), d.route)
	var spell_name := Lang.t("火矢") if d.hero == "lamplighter" else Lang.t("霜针")
	var side := "" if d.secondary == "" else " + " + String(Lang.t(Config.spell(d.secondary).name))
	status.text = Lang.t("%s%s  ·  %s     %d 级    生命 %d / %d     灯饰  %s    ·    种子 %d") % [
		spell_name, side, Lang.t(Trip.NAMES[d.branch]), d.build.level, d.build.hp, d.build.max_hp, Lang.t(Trip.NAMES[d.charm]), d.seed]
	_choices = d.candidates
	if not d.ready:
		for id in _choices:
			match id:
				"swap":
					var other := trip.other_charm()
					_card(Lang.t("换成") + Lang.t(Trip.NAMES[other]), Lang.t(Trip.DETAILS[other]) + Lang.t("\n替换当前灯饰"), Lang.t("更换灯饰"), MINT)
				"switch":
					var fork := trip.other_branch()
					_card(Lang.t("改为") + Lang.t(Trip.NAMES[fork]), Lang.t(Trip.DETAILS[fork]), Lang.t("替换当前分支"), MINT)
				"heal", "stock":
					var amount := trip.recovery_amount(id)
					var hp := int(d.build.hp)
					var preview := Lang.t("当前生命 %d → %d") % [hp, hp + amount] if amount else Lang.t("生命已满")
					var gain := Lang.t("恢复 %d 生命") % amount
					if id == "stock":
						_card(Lang.t("维持原装"), Lang.t("保留原有弹道") + "\n" + preview,
							gain if amount else Lang.t("暂不选分支"), GOLD)
					else:
						_card(gain if amount else Lang.t("保留配装"), preview, Lang.t("保留分支与灯饰"), GOLD)
				_:
					_card(Lang.t(Trip.NAMES[id]), Lang.t(Trip.DETAILS[id]), spell_name + Lang.t("分支"), MINT)
		hint.text = (Lang.t("已获得") + Lang.t(Trip.NAMES[d.charm]) + "  ·  " + Lang.t(Trip.DETAILS[d.charm]) if d.stage == 1 else Lang.t("灯城决战前最后一次补给  ·  只能选择一项"))
	else:
		var detail := Lang.t("先点西灯，再点南北任一低地灯\n涨潮时上中央盐堤，退潮返阵，最后击败两名精英")
		if d.stage == 2:
			detail = Lang.t("四区点亮两区，击败中央的长夜司灯官\n未点亮的钟楼、炮台、工坊、驿站分别提供波纹、射线、护甲、援军")
		_card(next, detail, Lang.t(Trip.NAMES[d.charm]) + "  ·  " + Lang.t(Trip.DETAILS[d.charm]), MINT)
		hint.text = Lang.t("已保存段间进度  ·  进入下一段后，中途退出会回到这里")
	_select(clampi(preferred_index, 0, cards.size() - 1))
	if trip.recovered:
		hint.text = Lang.t("已从备份恢复  ·  ") + hint.text
	if not trip.error.is_empty():
		hint.text = trip.error


func _card(name_text: String, body: String, footer: String, tint: Color) -> void:
	var card := Button.new()
	var index := cards.size()
	row.add_child(card)
	_style_button(card)
	card.custom_minimum_size.y = 184 if mode == "claim" else 160
	card.pressed.connect(_select.bind(index))
	card.accessibility_name = name_text
	cards.append(card)
	# Four rewards can share the last camp. Wrap within each button so a
	# translation cannot extend beneath the neighboring touch target.
	var box := VBoxContainer.new()
	card.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 3:
		var label := Label.new()
		_label(box, label, [21, 16, 16][i], [tint, INK, tint][i])
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if i == 1:
			label.size_flags_vertical = Control.SIZE_EXPAND_FILL
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.text = [name_text, body, footer][i]


func _select(index: int) -> void:
	PendingPress.cancel(confirm)
	selected = index
	for i in cards.size():
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#193639" if index == i else "#162528")
		style.border_color = GOLD if index == i else Color("#446267")
		style.set_border_width_all(2 if index == i else 1)
		style.set_corner_radius_all(9)
		for key in ["normal", "pressed", "hover"]:
			cards[i].add_theme_stylebox_override(key, style)
	cards[index].grab_focus()
	if mode == "route":
		confirm.text = Lang.t("出发  ·  ") + [Lang.t("熄风矿道"), Lang.t("断桥渡口")][index]
	elif mode == "party_route":
		mark_route.emit(index)
	elif mode == "claim":
		confirm.text = Lang.t("确认  ·  ") + cards[index].accessibility_name
	else:
		confirm.text = Lang.t("进入下一段")


func _ask_abandon() -> void:
	PendingPress.cancel_in(self)
	mode = "abandon"
	title.text = Lang.t("放弃本次远征？")
	hint.text = Lang.t("会清除本次远征的段间进度、装备和奖励")
	row.hide()
	reset.hide()
	confirm.text = Lang.t("确认放弃")
	cancel.text = Lang.t("保留进度")
	cancel.grab_focus()


func _cancel() -> void:
	back.emit()


func _confirm() -> void:
	match mode:
		"claim": claim.emit(_choices[selected])
		"route", "ready", "party_route": depart.emit()
		"abandon": abandon.emit()
