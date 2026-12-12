extends Node3D

signal experience_changed
signal experience_gained(amount: int)

const ExperienceDrop = preload("res://game/progression/experience_drop.gd")
const ExperienceField = preload("res://game/progression/experience_field.gd")
const DROP_SCENE: PackedScene = preload("res://game/progression/experience_drop.tscn")

const VITALITY := &"vitality"
const HASTE := &"haste"
const REACH := &"reach"
const FIRE := &"fire_bolt"
const FROST := &"frost_nova"
const NEEDLE := &"frost_needle"
const GENERIC_OPTIONS: Array[StringName] = [VITALITY, HASTE, REACH]
const AVAILABLE_SPELLS: Array[StringName] = [FIRE, FROST, NEEDLE]
const SPELL_SLOTS := 2
const MAX_SPELL_LEVEL := 3
const HEALTH_GAIN := 10
const SPEED_FACTOR := 1.05
const PICKUP_GAIN := 0.12

var level := 1
var experience := 0
var pickup_radius := 0.48
var offer_id := 0
var offer_options: Array[StringName] = []
var include_frost_needle := false
var _spell_levels: Dictionary[StringName, int] = {FIRE: 1}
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
	if spell in AVAILABLE_SPELLS and spell_level(spell) == 0 and _spell_levels.size() < SPELL_SLOTS:
		_spell_levels[spell] = 1


func set_starting_spell(spell: StringName) -> void:
	_spell_levels.clear()
	add_starting_spell(spell)


func experience_needed() -> int:
	return 3 + 2 * (level - 1)


func drop_experience(point: Vector3, value: int) -> void:
	var drop := DROP_SCENE.instantiate() as ExperienceDrop
	drop.value = value
	drop.position = point
	add_child(drop)


func collect_near(player_position: Vector3, radius_bonus: float = 0.0) -> void:
	var collected := 0
	var radius := pickup_radius + radius_bonus
	for drop in _experience_field.nearby(player_position, radius):
		collected += drop.value
		remove_child(drop)
		drop.queue_free()
	if collected > 0:
		grant_experience(collected)


func grant_experience(amount: int) -> void:
	experience += amount
	experience_changed.emit()
	experience_gained.emit(amount)


func open_next_offer() -> bool:
	if offer_id != 0 or experience < experience_needed():
		return false
	offer_id = _next_offer_id
	_next_offer_id += 1
	var spells: Array[StringName] = []
	for spell in AVAILABLE_SPELLS:
		if spell == NEEDLE and not include_frost_needle:
			continue
		var current := spell_level(spell)
		if current < MAX_SPELL_LEVEL and (current > 0 or _spell_levels.size() < SPELL_SLOTS):
			spells.append(spell)
	var pool := GENERIC_OPTIONS.duplicate()
	if not spells.is_empty():
		offer_options.append(spells.pop_at(_upgrade_rng.randi_range(0, spells.size() - 1)))
		pool.append_array(spells)
	while offer_options.size() < 3:
		offer_options.append(pool.pop_at(_upgrade_rng.randi_range(0, pool.size() - 1)))
	return true


func accept_choice(expected_offer: int, option: StringName) -> bool:
	if offer_id == 0 or expected_offer != offer_id or option not in offer_options:
		return false

	experience -= experience_needed()
	level += 1
	offer_id = 0
	offer_options.clear()
	if option in AVAILABLE_SPELLS:
		_spell_levels[option] = spell_level(option) + 1
	experience_changed.emit()
	return true
