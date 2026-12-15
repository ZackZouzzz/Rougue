extends OptionButton

const Lang = preload("res://game/ui/language.gd")
## Visual preferences live beside the profile, outside gameplay saves and LAN setup.

const TIERS := ["低", "中", "高"]
const DESCRIPTIONS := ["优先流畅", "平衡画质与性能", "优先画面细节"]
var _path: String


func configure(profile_path: String, mobile: bool) -> void:
	_path = profile_path.get_basename() + "-quality.cfg"
	for i in TIERS.size():
		add_item("%s  ·  %s" % [Lang.t(TIERS[i]), Lang.t(DESCRIPTIONS[i])], i)
	get_popup().add_theme_constant_override("v_separation", 22)
	var initial := 1 if mobile else 2
	var settings := ConfigFile.new()
	if settings.load(_path) == OK:
		var saved: Variant = settings.get_value("graphics", "scene_quality", initial)
		if saved is int and saved >= 0 and saved < TIERS.size():
			initial = saved
	_display(initial)
	item_selected.connect(set_quality)


func set_quality(index: int) -> void:
	if index < 0 or index >= TIERS.size():
		return
	_display(index)
	var settings := ConfigFile.new()
	settings.set_value("graphics", "scene_quality", index)
	if settings.save(_path) != OK:
		push_warning(Lang.t("荒原画质已切换，本次设置未能保存。"))


func _display(index: int) -> void:
	select(index)
	text = Lang.t("荒原画质 · ") + Lang.t(TIERS[index])
	tooltip_text = Lang.t(DESCRIPTIONS[index]) + Lang.t("，下次进入荒原灯站时生效")
