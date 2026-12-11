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

const CAMERA_DISTANCE := 10.0
const EDGE_MARGIN := 0.6
const PRACTICE_SEED := 3202

@export var run_seed: int = -1
@export var time_limit_seconds: int = 0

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
var practice := false
var _lamp_toggle_requested := false


func _ready() -> void:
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
	objective.guards_requested.connect(_director.add_station_guards)
	objective.advance(_player.position, false)
	_update_camera()


func _physics_process(delta: float) -> void:
	if outcome != Outcome.ACTIVE or health.current_health == 0 or progression.offer_id != 0:
		return

	elapsed_ticks += 1
	health.advance_tick()
	var direction := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	_player.apply_movement(direction)
	_update_camera()
	objective.advance(_player.position, _lamp_toggle_requested)
	_lamp_toggle_requested = false
	_director.advance(delta, _camera)
	var enemies := _director.get_children()
	combat.advance_statuses(enemies)
	var touching: Array[Chaser] = []
	for enemy: Chaser in enemies:
		if enemy.health > 0 and enemy.chase(_player.position, delta):
			touching.append(enemy)
	combat.advance(delta, _player.position, enemies,
		progression.spell_level(Progression.FIRE), progression.spell_level(Progression.FROST))
	for enemy in touching:
		if enemy.health > 0:
			health.take_damage(enemy.contact_damage)
	_player.set_hurt_flash(health.current_health > 0 and health.protection_ticks % 10 > 4)
	if objective.lit:
		_finish(Outcome.WON)
	elif health.current_health == 0:
		_finish(Outcome.DEFEATED)
	elif time_limit_seconds > 0 and remaining_seconds() == 0:
		_finish(Outcome.TIMED_OUT)
	else:
		var bonus := LampObjective.CARRY_PICKUP_BONUS if objective.carrying else 0.0
		progression.collect_near(_player.position, bonus)
		if progression.open_next_offer():
			upgrade_offered.emit()


func request_lamp_toggle() -> void:
	_lamp_toggle_requested = true


func remaining_seconds() -> int:
	return maxi(0, time_limit_seconds - floori(float(elapsed_ticks) / Engine.physics_ticks_per_second))


func _finish(result: Outcome) -> void:
	outcome = result
	finished.emit(result)


func choose_upgrade(offer_id: int, option: StringName) -> bool:
	if not progression.accept_choice(offer_id, option):
		return false

	match option:
		Progression.VITALITY:
			health.increase_max_health(Progression.HEALTH_GAIN)
		Progression.HASTE:
			_player.move_speed *= Progression.SPEED_FACTOR
		Progression.REACH:
			progression.pickup_radius += Progression.PICKUP_GAIN
	return true


func enemy_count() -> int:
	return _director.get_child_count()


func _record_enemy_death(_entity_id: int, ground_position: Vector3) -> void:
	defeated_count += 1
	progression.drop_experience(ground_position, 1)


func _update_camera() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var aspect := viewport_size.x / maxf(1.0, viewport_size.y)
	var view_half_height := _camera.size * 0.5
	var camera_back := _camera.basis.z
	# The ground footprint is deeper than the orthographic image at a tilted pitch.
	var ground_half_view := Vector2(view_half_height * aspect, view_half_height / camera_back.y)
	var travel := (GrayboxArena.HALF_SIZE + Vector2.ONE * EDGE_MARGIN - ground_half_view).max(
		Vector2.ZERO
	)
	var focus := Vector2(_player.position.x, _player.position.z).clamp(-travel, travel)
	_camera.position = Vector3(focus.x, 0.0, focus.y) + camera_back * CAMERA_DISTANCE
