extends ColorRect

signal depart(mode: String, hero: StringName, secondary: StringName)
signal weekly_depart(index: int)
signal back
signal decision(extract: bool)

const Profile = preload("res://game/progression/player_profile.gd")
const Watch = Profile.Watch
const Weekly = Profile.Weekly
const TABS := Watch.MODES + [Weekly.MODE]
const Config = Watch.Config
const Heroes = Watch.Heroes
const Lang = Watch.Lang
const PendingPress = preload("res://game/ui/pending_press.gd")
const GOLD := Color("#ffda90")
const MINT := Color("#91edd0")
const PALE := Color("#c1d2db")
var title: Label
var tabs: HBoxContainer
var choices: HBoxContainer
var modes: Array[Button] = []
var gate: Label
var brief: Label
var record: Label
var hero_button: Button
var spell_button: Button
var cancel: Button
var start: Button
var retry_save: Button
var profile: Profile
var hero: StringName
var secondary: StringName
var mode := Watch.ELITE
var camping := false
var week := -1
var calendar: HBoxContainer
var previous: Button
var current: Button
var following: Button


func _ready() -> void:
	color = Color(0.01, 0.04, 0.06, 0.83)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var style := _box(Color("#102127"), Color("#587979"))
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 736
	stack.add_theme_constant_override("separation", 13)
	panel.add_child(stack)
	title = _label(stack, GOLD, 30)
	tabs = _row(stack)
	for key in TABS:
		var option := _button(tabs, Lang.t("每周挑战" if key == Weekly.MODE else Watch.TITLES[key]), PALE)
		option.pressed.connect(_select.bind(key))
		modes.append(option)
	gate = _label(stack, MINT, 18)
	brief = _label(stack, PALE, 18)
	choices = _row(stack)
	hero_button = _button(choices, "", MINT)
	hero_button.pressed.connect(_change_hero)
	spell_button = _button(choices, "", MINT)
	spell_button.pressed.connect(_change_spell)
	spell_button.add_theme_color_override("font_disabled_color", GOLD)
	calendar = _row(stack)
	previous = _button(calendar, Lang.t("‹ 上一周"), PALE)
	current = _button(calendar, Lang.t("回到本周"), MINT)
	following = _button(calendar, Lang.t("下一周 ›"), PALE)
	previous.pressed.connect(func(): _show_week(week - 1))
	current.pressed.connect(func(): _show_week(Weekly.today()))
	following.pressed.connect(func(): _show_week(week + 1))
	record = _label(stack, GOLD, 17)
	var actions := _row(stack)
	cancel = _button(actions, "", PALE)
	retry_save = _button(actions, Lang.t("重试保存"), MINT)
	retry_save.name = "RetryWatchSave"
	retry_save.hide()
	start = _button(actions, "", GOLD)
	start.add_theme_stylebox_override("normal", _box(Color("#214d43"), MINT.darkened(0.3)))
	cancel.pressed.connect(func():
		if camping:
			decision.emit(true)
		else:
			back.emit())
	start.pressed.connect(func():
		if camping:
			decision.emit(false)
		elif mode == Weekly.MODE:
			if not start.disabled:
				weekly_depart.emit(week)
		elif profile.can_watch(mode):
			depart.emit(mode, hero, &"" if mode == Watch.MASTERY else secondary))


func _row(stack: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	stack.add_child(row)
	return row


func _box(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	return style


func _button(row: Control, caption: String, tint: Color) -> Button:
	var b := Button.new()
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 52
	b.text = caption
	b.add_theme_font_size_override("font_size", 19)
	b.add_theme_color_override("font_color", tint)
	row.add_child(b)
	return b


func _label(parent: Control, tint: Color, px: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", tint)
	label.add_theme_font_size_override("font_size", px)
	parent.add_child(label)
	return label


func open(data: Profile, archive_week := -1) -> void:
	profile = data
	camping = false
	retry_save.hide()
	tabs.show()
	week = Weekly.today() if archive_week < 0 else archive_week
	if archive_week >= 0:
		mode = Weekly.MODE
	hero = profile.selected_hero
	secondary = profile.secondary_spell
	title.text = Lang.t("守夜挑战")
	cancel.text = Lang.t("返回菜单")
	_select(mode)
	modes[TABS.find(mode)].grab_focus()


func _change_hero() -> void:
	var heroes := profile.unlocked_heroes
	hero = heroes[(heroes.find(hero) + 1) % heroes.size()]
	if not Heroes.allows_secondary(hero, secondary, profile.frost_unlocked):
		secondary = &""
	_select(mode)


func _change_spell() -> void:
	var spells: Array[StringName] = [&""]
	for spell in Config.spell_ids():
		if Heroes.allows_secondary(hero, spell, profile.frost_unlocked):
			spells.append(spell)
	secondary = spells[(spells.find(secondary) + 1) % spells.size()]
	_select(mode)


func _select(key: String) -> void:
	PendingPress.cancel(start)
	mode = key
	for i in modes.size():
		var selected: bool = TABS[i] == key
		if selected and (not get_viewport().gui_get_focus_owner() or get_viewport().gui_get_focus_owner() in modes):
			modes[i].grab_focus()
		modes[i].add_theme_color_override("font_color", GOLD if selected else PALE)
		modes[i].add_theme_stylebox_override("normal", _box(Color("#26434a" if selected else "#15272e"), GOLD if selected else Color("#486568")))
	calendar.visible = key == Weekly.MODE
	choices.visible = not calendar.visible
	if key == Weekly.MODE:
		_show_week(week)
		return
	title.text = Lang.t("守夜挑战")
	var unlocked := profile.can_watch(mode)
	var mastered: bool = String(hero) in profile.watch.mastered
	var spec := Watch.starter_name(hero)
	var primary: StringName = Heroes.definition(hero).primary_spell
	hero_button.text = "‹  %s   ·   %s  ›" % [Lang.t(Heroes.definition(hero).name), Lang.t(Config.spell(primary).name)]
	spell_button.disabled = mode == Watch.MASTERY
	if spell_button.disabled:
		spell_button.text = spec
	elif secondary == &"":
		spell_button.text = "‹  " + (spec if mastered else Lang.t("副法术 · 无")) + "  ›"
	else:
		spell_button.text = "‹  " + Lang.t("副法术 · %s") % Lang.t(Config.spell(secondary).name) + "  ›"
	match mode:
		Watch.ELITE:
			gate.text = Lang.t("普通以上首通任一正式地图  ·  %d / 1") % mini(profile.codex.cleared(1), 1)
			brief.text = Lang.t("三波清场计时   ·   重甲 → 双响 → 裂壳") + "\n" + Lang.t("双响要连续走位，裂壳锁定朝向后绕到背面。")
			record.text = Lang.t("最快清场  %.2f 秒") % (profile.watch.elite_ms / 1000.0) if profile.watch.elite_ms else Lang.t("暂无通关记录")
		Watch.MASTERY:
			gate.text = Lang.t("六图普通或以上通关  ·  %d / 6") % profile.codex.cleared(1)
			brief.text = Lang.t("单主法术起步，带两项专精技能击败三波精英。") + "\n" + Lang.t("成功后，正式地图可用此英雄的副法术位换取专精。")
			record.text = (Lang.t("已掌握") if mastered else Lang.t("待修习")) + "   ·   " + Lang.t(Watch.HINTS[hero])
		Watch.ENDLESS:
			gate.text = Lang.t("六图噩梦通关  ·  %d / 6") % profile.codex.cleared(3)
			brief.text = Lang.t("每三波可撤离，继续则回复 20 生命并轮换敌群。") + "\n" + Lang.t("重甲追兵起步，第 4 波起注意引路纵队。")
			record.text = _bests()
	start.disabled = not unlocked
	start.text = Lang.t("出战  ·  %s") % Lang.t(Config.DIFFICULTY_NAMES[Watch.DIFFICULTY[key]]) if unlocked else Lang.t("尚未解锁")


func _show_week(index: int) -> void:
	PendingPress.cancel(start)
	var latest := Weekly.today()
	week = clampi(index, 0, maxi(0, latest))
	previous.disabled = week <= 0
	current.disabled = week >= latest
	following.disabled = week >= latest
	title.text = Lang.t("每周挑战") + "   ·   " + Weekly.monday(week)
	gate.text = Lang.t("本周") if week == latest else Lang.t("往期")
	var score := profile.weekly.read_score(week)
	var setup := Weekly.make_setup(week)
	var unlocked := profile.can_watch(Watch.ELITE)
	start.disabled = not unlocked or score.has("error") or latest < 0
	start.text = Lang.t("尚未解锁") if not unlocked else Lang.t("开始挑战")
	if latest < 0 or score.has("error"):
		gate.text = Lang.t("请检查设备日期") if latest < 0 else Weekly.summary(score)
		brief.text = Lang.t("每周一按本机日期更新，往期可重玩。")
		record.text = ""
		start.text = Lang.t("暂不可用")
		return
	if not unlocked:
		gate.text = Lang.t("普通以上首通任一正式地图  ·  %d / 1") % 0
	else:
		gate.text += "   ·   " + Lang.t("每周一按本机日期更新，往期可重玩。")
	var pick := setup.selection_for(Weekly.Setup.HOST_ID)
	var hero_data := Heroes.definition(pick.hero_id)
	brief.text = Lang.t("%s  ·  %s  ·  种子 %d") % [Lang.t(Weekly.Setup.LEVEL_NAMES[setup.level_id]),
		Lang.t(Config.DIFFICULTY_NAMES[setup.difficulty_id]), setup.seed]
	brief.text += "\n" + Lang.t("固定装备  ·  %s  ·  %s + %s") % [Lang.t(hero_data.name),
		Lang.t(Config.spell(hero_data.primary_spell).name), Lang.t(Config.spell(pick.secondary_spell).name)]
	record.text = Weekly.summary(score)


func _bests() -> String:
	return Lang.t("最远清场  %d 波     ·     最佳撤离  %d 波") % [profile.watch.best, profile.watch.extracted]


func camp(run, data: Profile, saved: bool) -> void:
	profile = data
	camping = true
	tabs.hide()
	calendar.hide()
	choices.hide()
	var wave: int = run.watch.cleared
	title.text = Lang.t("守夜营地  ·  完成第 %d 波") % wave
	gate.text = Lang.t("生命 %d / %d    ·    击败 %d") % [run.health.current_health, run.health.max_health, run.defeated_count]
	var hp: int = run.health.current_health
	var gain: int = run.watch.camp_recovery(run.health)
	var recovery := Lang.t("继续后生命 %d → %d") % [hp, hp + gain] if gain else Lang.t("生命已满")
	brief.text = Lang.t("下三波  ·  %s") % Lang.t(Watch.PACKS[Watch.pack(wave + 1)]) + "\n" + recovery + Lang.t("  ·  战败只记录清场波数")
	record.text = _bests() if saved else Lang.t("清场纪录未保存，可以重试")
	retry_save.visible = not saved
	cancel.text = Lang.t("撤离并结算")
	start.text = Lang.t("继续守夜")
	start.disabled = false
	(start if saved else retry_save).grab_focus()
