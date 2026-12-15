extends VBoxContainer

const Lang = preload("res://game/ui/language.gd")

signal selection_changed(pick: Dictionary)

const Heroes = preload("res://game/content/hero_catalog.gd")
const Config = preload("res://game/content/combat_config.gd")
const Profile = preload("res://game/progression/player_profile.gd")
const RunSetup = preload("res://game/run/run_setup.gd")

@onready var hero_menu: OptionButton = $HeroPicker
@onready var primary_spell_label: Label = $PrimarySpell
@onready var secondary_spell_menu: OptionButton = $SecondarySpell

var secondary_ids: Array[StringName] = []
var _profile: Profile


func _ready() -> void:
	hero_menu.item_selected.connect(_on_hero_selected)
	secondary_spell_menu.item_selected.connect(func(_index: int) -> void: selection_changed.emit(selection()))


func show_choices(profile: Profile, hero_id: StringName, secondary_spell: StringName) -> void:
	_profile = profile
	hero_menu.clear()
	for hero in profile.unlocked_heroes:
		var definition := Heroes.definition(hero)
		var source := Lang.t("初始开放") if definition.source == &"initial" else Lang.t("已通关解锁")
		hero_menu.add_item("%s · %s" % [Lang.t(definition.name), source])
	if Heroes.THUNDERCALLER not in profile.unlocked_heroes:
		var index := hero_menu.item_count
		hero_menu.add_item(Lang.t("引雷师 · 通关正式关卡解锁"))
		hero_menu.set_item_disabled(index, true)
	hero_menu.select(maxi(0, profile.unlocked_heroes.find(hero_id)))
	_rebuild_secondary(secondary_spell)


func selection() -> Dictionary:
	return RunSetup.player_pick(_selected_hero(), secondary_ids[secondary_spell_menu.selected])


func _selected_hero() -> StringName:
	var index := hero_menu.selected
	return _profile.unlocked_heroes[index] if index >= 0 and index < _profile.unlocked_heroes.size() else Heroes.LAMPLIGHTER


func set_editable(editable: bool) -> void:
	hero_menu.disabled = not editable
	secondary_spell_menu.disabled = not editable


func _on_hero_selected(_index: int) -> void:
	_rebuild_secondary(secondary_ids[secondary_spell_menu.selected])
	selection_changed.emit(selection())


func _rebuild_secondary(preference: StringName) -> void:
	var hero := _selected_hero()
	primary_spell_label.text = Lang.t("第一法术 · ") + Lang.t(Config.spell(Heroes.definition(hero).primary_spell).name)
	secondary_spell_menu.clear()
	secondary_ids.assign([&""])
	var solo := Lang.t("副法术 · 无")
	if String(hero) in _profile.watch.mastered:
		solo = Lang.t("专精 · ") + Profile.Watch.starter_name(hero)
	secondary_spell_menu.add_item(solo)
	for spell in Config.spell_ids():
		if Heroes.allows_secondary(hero, spell, _profile.frost_unlocked):
			secondary_ids.append(spell)
			secondary_spell_menu.add_item(Lang.t("副法术 · ") + Lang.t(Config.spell(spell).name))
	secondary_spell_menu.select(maxi(0, secondary_ids.find(preference)))
