extends Node3D

enum Outcome { ACTIVE, WON, DEFEATED, TIMED_OUT }

signal finished(result: Outcome)
signal upgrade_offered

const GrayboxArena = preload("res://game/world/graybox_arena.gd")
const PlayerBody = preload("res://game/world/player.gd")
const Chaser = preload("res://game/world/chaser.gd")
const SpawnDirector = preload("res://game/world/spawn_director.gd")
const PlayerHealth = preload("res://game/combat/player_health.gd")
const SpellCombat = preload("res://game/combat/spell_combat.gd")
const Progression = preload("res://game/progression/run_progression.gd")
const LampObjective = preload("res://game/world/lamp_objective.gd")
const RunParty = preload("res://game/run/run_party.gd")

const CAMERA_DISTANCE := 10.0
const EDGE_MARGIN := 0.6
const PRACTICE_SEED := 3202

@export var run_seed: int = -1
@export var time_limit_seconds: int = 0
@export var full_level := false

@onready var _arena: GrayboxArena = $Arena
@onready var _player: PlayerBody = $Player
@onready var _camera: Camera3D = $Camera3D
@onready var _director: SpawnDirector = $Enemies
@onready var health: PlayerHealth = $PlayerHealth
@onready var combat: SpellCombat = $SpellCombat
@onready var progression: Progression = $Experience
@onready var objective: LampObjective = $LampObjective

var elapsed_ticks := 0
var defeated_count := 0
var outcome := Outcome.ACTIVE
var defeat_source: StringName = &""
var practice := false
var starting_spell := Progression.FIRE
var peer_ids := PackedInt32Array()
var is_replica := false
var party: RunParty
var replica_lamp_carrier := RunParty.HOST_ID
var touch_movement := Vector2.ZERO
var boss: Chaser
var boss_spawned := false
var _boss_id := 0
var _boss_defeated := false
var _lamp_toggle_requested := false


func _ready() -> void:
	_director.arena_half_size = _arena.half_size
	_director.full_level = full_level
	progression.set_arena_bounds(_arena.half_size)
	progression.include_frost_needle = full_level
	progression.set_starting_spell(starting_spell)
	if practice:
		run_seed = PRACTICE_SEED
		progression.add_starting_spell(Progression.FROST)
		_player.position = objective.station.position
		objective.charged_ticks = maxi(0, objective.required_ticks() - 2 * Engine.physics_ticks_per_second)
		_director.add_chaser(objective.station.position + Vector3(0.0, 0.0, 1.22))
	elif run_seed < 0:
		run_seed = randi()
	_director.set_run_seed(run_seed)
	progression.set_run_seed(run_seed)
	combat.enemy_died.connect(_record_enemy_death)
	_director.hostile_shot_requested.connect(combat.launch_hostile_bolt)
	objective.guards_requested.connect(_director.add_station_guards)
	objective.advance(_player.position, false)
	if not peer_ids.is_empty():
		party = RunParty.new()
		party.configure(self, peer_ids)
	if is_replica:
		set_physics_process(false)
	_update_camera()


func _physics_process(delta: float) -> void:
	if outcome != Outcome.ACTIVE or progression.offer_id != 0 or (party != null and party.waiting_for_choices()):
		return

	elapsed_ticks += 1
	health.advance_tick()
	var direction := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if health.current_health > 0:
		_player.apply_movement((direction + touch_movement).limit_length())
	if party != null:
		party.move_remote(elapsed_ticks)
	_update_camera()
	if party == null:
		objective.advance(_player.position, _lamp_toggle_requested)
	else:
		party.advance_lamp(_lamp_toggle_requested)
	_lamp_toggle_requested = false
	if full_level and objective.lit and not boss_spawned:
		boss_spawned = true
		_director.enabled = false
		boss = _director.add_boss(objective.station.position.move_toward(Vector3.ZERO, 4.7))
		_boss_id = boss.entity_id
	_director.advance(delta, _camera)
	var enemies := _director.get_children()
	combat.advance_statuses(enemies)
	var touching: Dictionary[Chaser, PlayerBody] = {}
	for enemy: Chaser in enemies:
		if enemy.health == 0:
			continue
		var target := _player if party == null else party.nearest_living(enemy.position)
		if target != null and enemy.chase(target.position, delta):
			touching[enemy] = target
	if party != null:
		combat.auto_cast = health.current_health > 0
		party.advance_spells(delta, enemies)
	combat.advance(delta, _player.position, enemies,
		progression.spell_level(Progression.FIRE), progression.spell_level(Progression.FROST),
		progression.spell_level(Progression.NEEDLE))
	var hostile_hits := combat.advance_hostile(delta)
	for target in hostile_hits:
		_damage_actor(target, hostile_hits[target], &"ranged_projectile")
	for enemy in touching:
		if enemy.health > 0:
			_damage_actor(touching[enemy], enemy.contact_damage, enemy.damage_source)
	_player.set_hurt_flash(health.current_health > 0 and health.protection_ticks % 10 > 4)
	if party != null:
		party.advance_revives()
	if _boss_defeated or (objective.lit and not full_level):
		_finish(Outcome.WON)
	elif (health.current_health == 0 if party == null else party.living_positions().is_empty()):
		_finish(Outcome.DEFEATED)
	elif time_limit_seconds > 0 and remaining_seconds() == 0:
		_finish(Outcome.TIMED_OUT)
	else:
		if party == null:
			var bonus := LampObjective.CARRY_PICKUP_BONUS if objective.carrying else 0.0
			progression.collect_near(_player.position, bonus)
		else:
			party.collect_experience()
		if next_upgrade_round():
			upgrade_offered.emit()


func request_lamp_toggle() -> void:
	_lamp_toggle_requested = true


func remaining_seconds() -> int:
	return maxi(0, time_limit_seconds - floori(float(elapsed_ticks) / Engine.physics_ticks_per_second))


func _finish(result: Outcome) -> void:
	outcome = result
	finished.emit(result)


func _damage_actor(actor: Node3D, amount: int, source: StringName) -> void:
	if actor != _player:
		if party != null and party.damage(actor, amount):
			defeat_source = source
		return
	if amount <= 0 or health.current_health == 0:
		return
	health.take_damage(amount)
	if health.current_health == 0:
		defeat_source = source


func next_upgrade_round() -> bool:
	if party != null:
		return not party.waiting_for_choices() and party.open_offers()
	return progression.open_next_offer()


func choose_upgrade(offer_id: int, option: StringName, peer_id: int = 1) -> bool:
	var member := party.members.get(peer_id) as RunParty.Member if party != null else null
	var build := member.progress if member != null else progression
	var actor := member.actor if member != null else _player
	var actor_health := member.health if member != null else health
	if not build.accept_choice(offer_id, option):
		return false

	match option:
		Progression.VITALITY:
			actor_health.increase_max_health(Progression.HEALTH_GAIN)
		Progression.HASTE:
			actor.move_speed *= Progression.SPEED_FACTOR
		Progression.REACH:
			build.pickup_radius += Progression.PICKUP_GAIN
	return true


func enemy_count() -> int:
	return _director.get_child_count()


func _record_enemy_death(entity_id: int, ground_position: Vector3) -> void:
	if boss_spawned and entity_id == _boss_id:
		_boss_defeated = true
	defeated_count += 1
	progression.drop_experience(ground_position, 1)


func _update_camera() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var aspect := viewport_size.x / maxf(1.0, viewport_size.y)
	var view_half_height := _camera.size * 0.5
	var camera_back := _camera.basis.z
	# The ground footprint is deeper than the orthographic image at a tilted pitch.
	var ground_half_view := Vector2(view_half_height * aspect, view_half_height / camera_back.y)
	var travel := (_arena.half_size + Vector2.ONE * EDGE_MARGIN - ground_half_view).max(
		Vector2.ZERO
	)
	var focus := Vector2(_player.position.x, _player.position.z).clamp(-travel, travel)
	_camera.position = Vector3(focus.x, 0.0, focus.y) + camera_back * CAMERA_DISTANCE
