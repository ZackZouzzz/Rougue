extends Node3D

signal experience_changed
signal experience_gained(amount: int)
signal relics_gained(amount: int)

const ExperienceDrop = preload("res://game/progression/experience_drop.gd")
const ExperienceField = preload("res://game/progression/experience_field.gd")
const Config = preload("res://game/content/combat_config.gd")

const VITALITY := &"vitality"
const HASTE := &"haste"
const REACH := &"reach"
const FIRE := Config.FIRE
const FROST := Config.ICE
const GENERIC_OPTIONS: Array[StringName] = [VITALITY, HASTE, REACH]
const SPELL_SLOTS := 2
const HEALTH_GAIN := 10
const SPEED_FACTOR := 1.05
const PICKUP_GAIN := 0.12

var level := 1
var experience := 0
var pickup_radius := 0.48
var early_bonus: Array = []
var offer_id := 0
var offer_options: Array[StringName] = []
var free_upgrades := 0
var free_offer := false
var simple_mode := false
var _spell_levels: Dictionary[StringName, int] = {FIRE: 1}
var upgrade_stacks: Dictionary[StringName, int] = {}
var modifiers: Dictionary = {}
var _next_offer_id := 1
var _upgrade_rng := RandomNumberGenerator.new()
@onready var _experience_field := ExperienceField.new()


func _ready() -> void:
	add_child(_experience_field, false, Node.INTERNAL_MODE_BACK)
	child_entered_tree.connect(_experience_field.register_drop)
	child_exiting_tree.connect(_experience_field.unregister_drop)
	for drop in get_children():
		_experience_field.register_drop(drop)


func set_arena_bounds(half_size: Vector2) -> void:
	_experience_field.set_arena_bounds(half_size)


func set_run_seed(value: int) -> void:
	_upgrade_rng.seed = hash([value, &"upgrade"])


func spell_level(spell: StringName) -> int:
	return _spell_levels.get(spell, 0)


func add_starting_spell(spell: StringName) -> void:
	if spell_level(spell) == 0 and _spell_levels.size() < SPELL_SLOTS and not Config.spell(spell).is_empty():
		_spell_levels[spell] = 1


func set_starting_spell(spell: StringName) -> void:
	_spell_levels.clear()
	add_starting_spell(spell)


func equipped_spells() -> Array[StringName]:
	return _spell_levels.keys()


func has_projectile() -> bool:
	for id in _spell_levels:
		if Config.spell(id).attackType in ["PROJECTILE_AOE", "PROJECTILE_PIERCE", "SPIRAL_PROJECTILE"]:
			return true
	return false


func elements() -> Array[StringName]:
	var result: Array[StringName] = []
	for id in _spell_levels:
		result.append(StringName(Config.spell(id).element))
	return result


func _can_react(team_elements: Array[StringName]) -> bool:
	var own := elements()
	for first in own:
		for second in own + team_elements:
			if first != second and not Config.reaction(first, second).is_empty():
				return true
	return false


func experience_needed() -> int:
	return 3 + 2 * (level - 1)


func drop_experience(point: Vector3, value: int, relic: bool = false) -> void:
	add_child(create_drop(point, value, relic))


static func create_drop(point: Vector3, value: int, relic: bool) -> ExperienceDrop:
	# Ordinary crystals share the field's MultiMesh. Only a relic needs its own mesh node.
	var drop := ExperienceField.DROP_SCENE.instantiate() as ExperienceDrop if relic else ExperienceDrop.new()
	drop.configure(value, relic)
	drop.position = point
	return drop


func crystal_bonus() -> float:
	return float(early_bonus[level - 1]) if level <= early_bonus.size() else 0.0


func collect_near(player_position: Vector3, radius_bonus: float = 0.0, xp_only := false, extra_xp_radius := 0.0) -> int:
	var collected := 0
	var relic_count := 0
	var radius := pickup_radius + radius_bonus
	for drop in _experience_field.nearby(player_position, radius + extra_xp_radius):
		if drop.relic and (xp_only or drop.position.distance_squared_to(player_position) > radius * radius):
			continue
		collected += drop.value
		relic_count += int(drop.relic)
		remove_child(drop)
		drop.queue_free()
	if collected > 0:
		grant_experience(collected)
	if relic_count > 0:
		grant_relics(relic_count)
	return collected


func grant_experience(amount: int) -> void:
	experience += amount
	experience_changed.emit()
	experience_gained.emit(amount)


func grant_relics(amount: int) -> void:
	free_upgrades += amount
	relics_gained.emit(amount)


func open_next_offer(team_elements: Array[StringName] = []) -> bool:
	if offer_id != 0 or (free_upgrades == 0 and experience < experience_needed()):
		return false
	free_offer = free_upgrades > 0
	offer_id = _next_offer_id
	_next_offer_id += 1
	if simple_mode:
		offer_options.assign(GENERIC_OPTIONS)
		return true
	offer_options.assign([&"", &"", &""])
	_fill_offer(team_elements)
	return true


func refresh_team_offer(team_elements: Array[StringName]) -> bool:
	if offer_id == 0 or simple_mode or _can_react(team_elements):
		return false
	# After a disconnect only replace cards that just lost their elemental partner.
	var changed := false
	for index in offer_options.size():
		if Config.upgrade(offer_options[index]).get("requires", "") == "reaction":
			offer_options[index] = &""
			changed = true
	if changed:
		offer_id = _next_offer_id
		_next_offer_id += 1
		_fill_offer(team_elements)
	return changed


func _fill_offer(team_elements: Array[StringName]) -> void:
	var projectile := has_projectile()
	var reaction := _can_react(team_elements)
	var buckets: Dictionary = {}
	for id in Config.upgrade_ids():
		var rule := Config.upgrade(id)
		if id in offer_options or int(upgrade_stacks.get(id, 0)) >= int(rule.maxStacks):
			continue
		var requirement: String = rule.get("requires", "")
		if (requirement == "projectile" and not projectile) or (requirement == "reaction" and not reaction):
			continue
		if not buckets.has(rule.rarity):
			buckets[rule.rarity] = []
		buckets[rule.rarity].append(id)
	var spare := GENERIC_OPTIONS.duplicate()
	for id in offer_options:
		spare.erase(id)
	for index in offer_options.size():
		if offer_options[index] != &"":
			continue
		if not buckets.is_empty():
			offer_options[index] = _draw_weighted(buckets)
		else:
			offer_options[index] = spare.pop_at(_upgrade_rng.randi_range(0, spare.size() - 1))


func _draw_weighted(buckets: Dictionary) -> StringName:
	var weights := Config.rarity_weights()
	var total := 0
	for rarity in buckets:
		total += int(weights[rarity])
	var roll := _upgrade_rng.randi_range(1, total)
	for rarity in buckets:
		roll -= int(weights[rarity])
		if roll > 0:
			continue
		var choices: Array = buckets[rarity]
		var selected := StringName(choices.pop_at(_upgrade_rng.randi_range(0, choices.size() - 1)))
		if choices.is_empty():
			buckets.erase(rarity)
		return selected
	return &""


func accept_choice(expected_offer: int, option: StringName) -> bool:
	if offer_id == 0 or expected_offer != offer_id or option not in offer_options:
		return false

	if free_offer:
		free_upgrades -= 1
	else:
		experience -= experience_needed()
	free_offer = false
	level += 1
	offer_id = 0
	offer_options.clear()
	grant_upgrade(option)
	experience_changed.emit()
	return true


func grant_upgrade(option: StringName) -> void:
	var upgrade := Config.upgrade(option)
	if simple_mode or upgrade.is_empty() or int(upgrade_stacks.get(option, 0)) >= int(upgrade.maxStacks):
		return
	upgrade_stacks[option] = int(upgrade_stacks.get(option, 0)) + 1
	for key in upgrade.effects:
		var effect: Variant = upgrade.effects[key]
		if effect is bool or int(upgrade.maxStacks) == 1:
			modifiers[key] = effect
		else:
			modifiers[key] = float(modifiers.get(key, 0.0)) + float(effect)
