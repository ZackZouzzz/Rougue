extends Node3D

const Lang = preload("res://game/ui/language.gd")

enum Outcome { ACTIVE, WON, DEFEATED, TIMED_OUT }

signal finished(result: Outcome)
signal upgrade_offered
signal enemy_defeated(entity_id: int, ground_position: Vector3)
signal lantern_pulse(event: Array)

const GrayboxArena = preload("res://game/world/graybox_arena.gd")
const PlayerBody = preload("res://game/world/player.gd")
const Chaser = preload("res://game/world/chaser.gd")
const VigilShell = preload("res://game/world/vigil_shell.gd")
const SpawnDirector = preload("res://game/world/spawn_director.gd")
const BeaconEmber = preload("res://game/world/beacon_ember.gd")
const PlayerHealth = preload("res://game/combat/player_health.gd")
const FireTrail = preload("res://game/combat/fire_trail.gd")
const SpellCombat = preload("res://game/combat/spell_combat.gd")
const Progression = preload("res://game/progression/run_progression.gd")
const LampObjective = preload("res://game/world/lamp_objective.gd")
const RunParty = preload("res://game/run/run_party.gd")
const RunSetup = preload("res://game/run/run_setup.gd")
const Heroes = preload("res://game/content/hero_catalog.gd")
const Config = preload("res://game/content/combat_config.gd")
const FerryArena = preload("res://game/world/ferry_arena.gd")
const FerryLab = preload("res://game/world/ferry_lab.gd")
var ferry_lab: FerryLab
const SurfLab = preload("res://game/world/surf_lab.gd")
var surf_lab: SurfLab
const CityLab = preload("res://game/world/city_lab.gd")
var city_lab: CityLab
const MineArena = preload("res://game/world/mine_arena.gd")
const MineLab = preload("res://game/world/mine_lab.gd")
var mine_lab: MineLab
const SaltArena = preload("res://game/world/salt_arena.gd")
const CityArena = preload("res://game/world/city_arena.gd")
const TideShell = preload("res://game/world/tide_shell.gd")
var tide_trial := false
var shells_spawned := 0
var _last_warning := -1
const Fireflies = preload("res://game/world/firefly_crossing.gd")
var fireflies: Fireflies
const CavernArena = preload("res://game/world/cavern/cavern_arena.gd")
const Charm = preload("res://game/combat/lamp_charm.gd")

const CAMERA_DISTANCE := 10.0
const Arrival = preload("res://game/run/arrival.gd")
const EDGE_MARGIN := 0.6
const Landscape = preload("res://game/world/landscapes/landscape.gd")
const PRACTICE_SEED := 3202

@export var run_seed: int = -1
@export var time_limit_seconds: int = 0
@export var level_id := RunSetup.TRIAL

@onready var _arena: GrayboxArena = $Arena
@onready var _player: PlayerBody = $Player
@onready var _camera: Camera3D = $Camera3D
@onready var _director: SpawnDirector = $Enemies
@onready var health: PlayerHealth = $PlayerHealth
@onready var combat: SpellCombat = $SpellCombat
@onready var progression: Progression = $Experience
@onready var objective: LampObjective = $LampObjective

var events := preload("res://game/run/run_events.gd").new()
const Watch = preload("res://game/run/night_watch.gd")
var watch: Watch
var fire_trail: FireTrail
var arrival: Arrival
var station_relief: Dictionary = {}
const Patrol = preload("res://game/run/patrol.gd")
var patrol: Patrol
var encounter_rules: Dictionary = {}
var beacon_ember: BeaconEmber
var elapsed_ticks := 0
var vigil_hint_until := 0
var defeated_count := 0
var outcome := Outcome.ACTIVE
var map_settled := false
var map_save_failed := false
var defeat_source: StringName = &""
# Bounded team totals, indexed in map order. Times are combat ticks, never wall time.
var stats := {
	"first_card_tick": -1, "boss_tick": -1, "crossing_hp": -1,
	"stations": [], "damage_by_source": {}, "hits_by_source": {},
	"junction_refractions": 0, "refractions": 0, "pickups": 0,
}
var practice := false
var simple_mode: bool:
	get:
		return setup.difficulty_id == Config.EASY
var full_level: bool:
	get:
		return level_id in [RunSetup.WASTELAND, RunSetup.FERRY, RunSetup.MINE, RunSetup.SALT, RunSetup.CITY, RunSetup.CAVERN]
var cavern: CavernArena
var ferry: FerryArena
var mine: MineArena
var salt: SaltArena
var city: CityArena
var setup: RunSetup
var local_peer_id := RunSetup.HOST_ID
var is_hosted := false
var is_replica := false
var party: RunParty
var replica_lamp_carrier := RunParty.HOST_ID
var touch_movement := Vector2.ZERO
var boss: Chaser
var boss_spawned := false
var expedition_elites: Array[int] = []
var elite_wave_started := false
var short_leg: bool:
	get:
		return setup.journey and setup.expedition.stage < 2
var _boss_id := 0
var _boss_defeated := false
var _lamp_toggle_requested := false
var reduced_camera_motion := false
var _shake_left := 0.0


func _ready() -> void:
	if setup == null:
		setup = RunSetup.new(level_id)
	if setup.weekly or setup.journey or setup.watch_mode != "" or is_hosted or is_replica:
		setup.contract = ""
	tide_trial = setup.level_id == RunSetup.SALT_LAB
	practice = setup.level_id == RunSetup.PRACTICE
	if practice:
		setup.selections = {RunSetup.HOST_ID: RunSetup.practice_pick()}
		setup.difficulty_id = Config.NORMAL
	if setup.seed >= 0:
		run_seed = setup.seed
	if setup.campaign_encounters and level_id == setup.level_id and not is_hosted and not is_replica:
		encounter_rules = Config.encounter_rules(setup.difficulty_id)
		stats["beacon_rewards"] = {"xp": 0, "healing": 0}
		_director.cap_station_guards = true
	var pick := setup.selection_for(local_peer_id)
	_player.set_hero(pick.hero_id)
	_director.arena_half_size = _arena.half_size
	_director.full_level = full_level
	_director.camera = _camera
	mine = _arena as MineArena
	salt = _arena as SaltArena
	city = _arena as CityArena
	var level_rules := {}
	if level_id == RunSetup.FERRY_LAB:
		level_rules = FerryLab.SPAWN_RULES
	elif simple_mode and level_id == RunSetup.TRIAL and setup.level_id == RunSetup.TRIAL:
		level_rules = Config.EASY_TRIAL
		progression.early_bonus = level_rules.earlyPickupBonus
	elif mine != null:
		level_rules = mine.spawn_rules(setup.difficulty_id)
	elif salt != null:
		level_rules = salt.spawn_rules(setup.difficulty_id)
		if level_id == RunSetup.SURF_LAB:
			level_rules.merge(SurfLab.SPAWN_RULES, true)
	elif city != null:
		level_rules = city.spawn_rules(setup.difficulty_id)
		if level_id == RunSetup.CITY_LAB:
			level_rules.merge(CityLab.SPAWN_RULES, true)
		_director.boss_scene = CityArena.BOSS_SCENE
	_director.configure_difficulty(setup.difficulty_id, level_rules)
	if level_id == RunSetup.WASTELAND and not setup.journey:
		station_relief = Config.difficulty(setup.difficulty_id).get("wastelandRelief", {})
	progression.simple_mode = simple_mode
	progression.compact_drops = not is_hosted and not is_replica
	if full_level:
		progression.early_bonus = Config.difficulty(setup.difficulty_id).earlyPickupBonus
	combat.simple_mode = simple_mode
	progression.set_arena_bounds(_arena.half_size)
	progression.set_starting_spell(Heroes.definition(pick.hero_id).primary_spell)
	progression.add_starting_spell(pick.secondary_spell)
	progression.trees_enabled = (not simple_mode and not practice and not setup.fixed_trial
		and not setup.lone_lamp and not is_hosted and not is_replica)
	progression.evolution_limit = 1 if setup.difficulty_id == Config.NORMAL else 2
	if practice:
		run_seed = PRACTICE_SEED
		_player.position = objective.station.position
		objective.charged_ticks = maxi(0, objective.required_ticks() - 2 * Engine.physics_ticks_per_second)
		var practice_enemy := _director.add_chaser(objective.station.position + Vector3(0.0, 0.0, 1.22))
		practice_enemy.max_health = 75
		practice_enemy.health = practice_enemy.max_health
	elif run_seed < 0:
		run_seed = randi()
	setup.seed = run_seed
	_director.set_run_seed(run_seed)
	if not encounter_rules.is_empty():
		patrol = Patrol.new()
		add_child(patrol)
		patrol.configure(self)
		stats["patrol"] = patrol.record
	if level_id == RunSetup.WASTELAND and not encounter_rules.is_empty():
		beacon_ember = get_node_or_null("BeaconEmber")
		if beacon_ember != null:
			beacon_ember.bonus_percent = encounter_rules.bonus
			beacon_ember.configure(objective, _director, run_seed)
			stats["beacon_ember"] = beacon_ember.record
			enemy_defeated.connect(beacon_ember.on_defeat)
	if setup.watch_mode != "":
		watch = Watch.new()
		watch.configure(self)
	elif full_level and progression.trees_enabled and not setup.journey:
		events.configure(setup.difficulty_id, run_seed)
	progression.set_run_seed(run_seed)
	if setup.specialized and progression.trees_enabled and pick.secondary_spell == &"":
		for key in Watch.STARTERS[pick.hero_id]:
			progression.grant_upgrade(key)
	var combat_seed := int(setup.expedition.seeds[int(setup.expedition.stage)].combat) if setup.journey else run_seed
	combat.configure(objective, progression, combat_seed, _player.hero_id)
	if not simple_mode and not is_replica:
		fire_trail = FireTrail.new(combat_seed, progression)
	combat.spell_cast.connect(_player.rig.cast_spell)
	objective.set_holder(_player.rig)
	if setup.journey:
		_restore_expedition(setup.expedition, health, _player, progression, combat)
	if setup.lone_lamp:
		combat.elemental.set_frost_branch(setup.frost_branch)
	combat.enemy_died.connect(_record_enemy_death)
	combat.shake_requested.connect(_shake)
	_director.hostile_shot_requested.connect(combat.launch_hostile_bolt)
	_director.area_attack_requested.connect(_on_area_attack)
	_director.enemy_self_defeated.connect(_record_enemy_death)
	_director.attack_feedback.connect(_on_attack_feedback)
	objective.guards_requested.connect(_director.add_station_guards)
	objective.halfway_reached.connect(_on_halfway_reached)
	objective.recalled.connect(_on_lamp_recalled)
	for station in objective.stations:
		stats.stations.append({"lit_tick": -1, "charge_damage": 0})
	objective.station_lit.connect(_record_light)
	objective.refracted.connect(_record_refraction)
	configure_survival(health, _player)
	progression.experience_gained.connect(_record_pickup)
	progression.relics_gained.connect(_record_pickup)
	ferry = _arena as FerryArena
	cavern = _arena as CavernArena
	if cavern != null:
		cavern.bind_objective(objective)
		if not encounter_rules.is_empty():
			fireflies = Fireflies.new()
			add_child(fireflies)
			fireflies.configure(objective, run_seed, encounter_rules.bonus)
			stats["fireflies"] = fireflies.record
		_director.spawn_allowed = cavern.spawn_allowed
	if ferry != null:
		ferry.both_banks = setup.contract == RunSetup.BANKS
		ferry.bind_objective(objective)
		_director.spawn_allowed = ferry.spawn_allowed
		if not is_replica:
			ferry.populate(_director)
			if level_id == RunSetup.FERRY_LAB or not encounter_rules.is_empty():
				ferry_lab = FerryLab.new()
				add_child(ferry_lab)
				ferry_lab.configure(ferry, objective, combat, encounter_rules)
				stats["ferry_lab"] = ferry_lab.record
	if mine != null:
		mine.label_stations(objective)
		_director.spawn_allowed = mine.spawn_allowed
		if setup.level_id == RunSetup.MINE_LAB or not encounter_rules.is_empty():
			mine_lab = MineLab.new()
			add_child(mine_lab)
			mine_lab.configure(objective, progression, combat, encounter_rules)
			stats["mine_lab"] = mine_lab.record
		if setup.level_id != RunSetup.MINE_LAB and not is_replica:
			mine.populate(_director)
			objective.station_lit.connect(_on_mine_station_lit)
	if salt != null:
		salt.reverse_tide = setup.contract == RunSetup.REVERSE
		salt.bind_objective(objective)
		if level_id == RunSetup.SURF_LAB or not encounter_rules.is_empty():
			surf_lab = SurfLab.new()
			add_child(surf_lab)
			surf_lab.configure(salt, objective, encounter_rules)
			stats["surf_lab"] = surf_lab.record
		elif not is_replica:
			objective.station_lit.connect(_restore_station_health)
	if city != null:
		if level_id == RunSetup.CITY_LAB or not encounter_rules.is_empty():
			city_lab = CityLab.new()
			add_child(city_lab)
			city_lab.configure(city, objective, encounter_rules)
			stats["city_lab"] = city_lab.record
		city.bind_objective(objective)
		if not is_replica:
			if encounter_rules.is_empty():
				objective.station_lit.connect(_restore_station_health)
			objective.guards_requested.connect(city.begin_district.bind(self))
	objective.advance(_player.position, false)
	if is_hosted:
		party = RunParty.new()
		party.configure(self, PackedInt32Array(setup.selections.keys()))
	if setup.journey:
		if party != null:
			for id in party.members:
				if id != RunSetup.HOST_ID:
					var m := party.members[id]
					_restore_expedition(setup.team_builds[id], m.health, m.actor, m.progress, m.combat)
		if mine != null:
			_lock_station(MineArena.TERMINAL, true)
			_lock_station(MineArena.JUNCTION, true)
		elif salt != null:
			_lock_station(SaltArena.NORTH, true)
			_lock_station(SaltArena.SOUTH, true)
	elif level_id == RunSetup.WASTELAND and not simple_mode and watch == null:
		if party != null:
			for id in party.members:
				var member := party.members[id]
				_setup_charm(id, member.health, member.actor)
		else:
			_setup_charm(local_peer_id, health, _player)
	if is_replica:
		set_physics_process(false)
	_update_camera()


func configure_survival(life: PlayerHealth, actor: PlayerBody) -> void:
	var rules := Config.difficulty(setup.difficulty_id)
	life.protection_seconds = float(rules.protectionSeconds)
	life.last_light_ready = rules.lastLightEnabled and not life.last_light_spent
	life.last_light_triggered.connect(_release_last_light.bind(actor))
	life.damaged.connect(_record_damage)
	life.damaged.connect(_try_sprint.bind(life, actor))


func _release_last_light(actor: PlayerBody) -> void:
	var rule := Config.last_light()
	var radius := float(rule.radius)
	for enemy: Chaser in _director.get_children():
		if enemy.health > 0 and enemy.config_id not in [Config.GATEKEEPER, Config.ELITE] \
				and actor.position.distance_squared_to(enemy.position) <= radius * radius:
			enemy.push_away_from(actor.position, float(rule.knockbackForce))
	combat.show_combat_ring(actor.position, radius, Color("#ffcd5c"), 0.65, Lang.t("残灯 · 护身 2 秒"))


func _try_sprint(_lost: int, _source: StringName, life: PlayerHealth, actor: PlayerBody) -> void:
	if life.current_health > 0:
		actor.start_emergency_sprint(elapsed_ticks)


func _restore_expedition(trip: Dictionary, life: PlayerHealth, actor: PlayerBody, progress: Node, spells: Node) -> void:
	_bind_charm(StringName(trip.charm), life, actor)
	var seeds: Dictionary = trip.seeds[int(trip.stage)]
	progress.set_run_seed(int(seeds.upgrade))
	life.protection_ticks = Engine.physics_ticks_per_second
	var build: Dictionary = trip.build
	if build.is_empty():
		return
	life.last_light_spent = build.get("last_light_spent", false)
	if life.last_light_spent:
		life.last_light_ready = false
	life.max_health = int(build.max_hp)
	life.current_health = int(build.hp)
	actor.move_speed = float(build.speed)
	progress.pickup_radius = float(build.pickup)
	progress.level = int(build.level)
	progress.experience = int(build.xp)
	progress.free_upgrades = int(build.free)
	for spell in build.spells:
		progress._spell_levels[StringName(spell)] = int(build.spells[spell])
	progress.restore_upgrades(build.upgrades)
	# Existing solo camps earned their fire effects before the tree was introduced.
	if progress.fire_growth and not build.has("rerolls"):
		for id in [Config.FireTree.ROOT, Config.FireTree.EMBERS, Config.FireTree.SPREAD, Config.FireTree.CHAIN]:
			progress.grant_upgrade(id)
	progress.rerolls = int(build.get("rerolls", Config.FireTree.REROLLS))
	progress.tracked_recipe = StringName(build.get("recipe", ""))
	progress.skill_focus = StringName(build.get("skill_focus", build.get("fire_focus", "")))
	if trip.branch in ["ice_shuttle", "hail"]:
		spells.elemental.set_frost_branch(StringName(trip.branch))
	elif trip.branch in ["core", "ember"]:
		spells.elemental.fire_branch = StringName(trip.branch)
		spells.elemental.fire_hits = int(build.fire_hits)


func _lock_station(index: int, locked: bool) -> void:
	objective.stations[index].locked = locked
	objective.stations[index].update_display(objective.required_ticks())


func _advance_leg() -> void:
	if elite_wave_started:
		return
	if objective.lit_count == 1:
		if mine != null:
			_lock_station(MineArena.JUNCTION, false)
		elif salt != null:
			_lock_station(SaltArena.NORTH, false)
			_lock_station(SaltArena.SOUTH, false)
	if not (ferry.terminal_lit() if ferry != null else objective.lit_count >= 2):
		return
	elite_wave_started = true
	_director.enabled = false
	for i in objective.stations.size():
		if not objective.stations[i].lit:
			_lock_station(i, true)
	var points := [Vector3(0, 0, -3.6), Vector3(0, 0, 3.6)]
	if ferry != null:
		points = [Vector3(5.8, 0, -1.85), Vector3(5.8, 0, 3.1)]
	elif salt != null:
		points = [Vector3(-1.1, 0, 0), Vector3(4.0, 0, 0)]
	for point: Vector3 in points:
		var elite := _director.add_enemy(Config.ELITE, point)
		expedition_elites.append(elite.entity_id)
		mark_elite(elite)
		combat.show_combat_ring(point, 0.8, Color("#ffc15e"), 0.8)


func _advance_vigil(elite: Chaser) -> void:
	var shell := elite.get_node_or_null(^"VigilShell") as VigilShell
	if shell == null:
		elite.shell_target = _player
		vigil_hint_until = elapsed_ticks + 4 * Engine.physics_ticks_per_second
		shell = VigilShell.new()
		elite.add_child(shell)
		mark_elite(elite, "◆ " + Lang.t("裂壳"))
	shell.advance(elite, elapsed_ticks)


func mark_elite(elite: Node3D, title := "") -> Label3D:
	var mark := Label3D.new()
	mark.text = Lang.t("◆ 守关精英") if title.is_empty() else title
	mark.modulate = Color("#ffdc89")
	mark.outline_size = 8
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mark.position.y = 1.12
	mark.pixel_size = 0.0048
	elite.add_child(mark)
	return mark


func _physics_process(delta: float) -> void:
	if outcome != Outcome.ACTIVE or (watch != null and watch.waiting) or progression.offer_id != 0 or (party != null and party.waiting_for_choices()):
		return

	var direction := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if arrival != null:
		var skip := _lamp_toggle_requested or not direction.is_zero_approx() or not touch_movement.is_zero_approx()
		if not arrival.advance(delta, skip):
			return
		arrival = null
	elapsed_ticks += 1
	health.advance_tick()
	if health.current_health > 0:
		_player.apply_movement(direction + touch_movement, objective, elapsed_ticks, delta, combat.elemental.skills.speed_factor())
	if party != null:
		party.move_remote(elapsed_ticks, delta)
	_update_camera()
	if salt != null:
		salt.advance(elapsed_ticks)
		if salt.damage_due():
			if party == null:
				if salt.threatens(_player.position):
					_damage_actor(_player, SaltArena.TIDE_DAMAGE, &"tide")
			else:
				for actor in party.living_players():
					if salt.threatens(actor.position):
						_damage_actor(actor, SaltArena.TIDE_DAMAGE, &"tide")
	var previous_lit_count := objective.lit_count
	if party == null:
		objective.set_radius_bonus(float(progression.modifiers.get("lanternRadiusBonus", 0.0)))
		objective.advance(_player.position, _lamp_toggle_requested)
		if beacon_ember != null:
			beacon_ember.advance(_player.position, elapsed_ticks)
		objective.set_holder(_player.rig)
		if fireflies != null:
			fireflies.advance(_player.position, elapsed_ticks, combat)
	else:
		party.advance_lamp(_lamp_toggle_requested)
	_lamp_toggle_requested = false
	if tide_trial:
		_advance_tide_trial()
	elif surf_lab != null:
		surf_lab.advance(self)
	if not health.charm.stations.is_empty():
		if party == null:
			_advance_charm(health, _player)
		else:
			for member in party.members.values():
				_advance_charm(member.health, member.actor)
	if objective.lit_count > previous_lit_count:
		_shake()
		if short_leg:
			_advance_leg()
	if watch == null and (full_level or city_lab != null) and not short_leg and not boss_spawned and _boss_ready():
		boss_spawned = true
		stats.boss_tick = elapsed_ticks
		_director.enabled = false
		var spawn := objective.station.position.move_toward(Vector3.ZERO, 4.7)
		if ferry != null:
			spawn = objective.stations[FerryArena.TERMINAL].position + Vector3.RIGHT * 2.35
		elif mine != null:
			spawn = MineArena.BOSS_SPAWN
		elif salt != null:
			spawn = SaltArena.BOSS_SPAWN
		elif city != null:
			spawn = Vector3.ZERO
		elif cavern != null:
			spawn = CavernArena.BOSS_SPAWN
		boss = _director.add_boss(spawn)
		_boss_id = boss.entity_id
	if city_lab != null:
		city_lab.advance(self)
	elif city != null:
		city.advance(self)
	if ferry != null and boss_spawned:
		ferry.beam.advance(self)
	if ferry != null and not boss_spawned and not elite_wave_started:
		var living: Array[Vector3] = []
		if party != null:
			living = party.living_positions()
		elif health.current_health > 0:
			living.append(_player.position)
		ferry.advance_encounter(living, _director)
		if ferry_lab != null:
			ferry_lab.advance(self)
		if stats.crossing_hp < 0 and ferry.first_crossing != &"":
			stats.crossing_hp = health.current_health
			if party != null:
				for member in party.members.values():
					if member.health.current_health > 0 and member.actor.position.x > FerryArena.RIVER_HALF_WIDTH:
						stats.crossing_hp = member.health.current_health
						break
	var tide_danger := salt != null and salt.phase in [SaltArena.Phase.WARNING, SaltArena.Phase.FLOOD]
	_director.update_wave(elapsed_ticks, objective.lit_count > previous_lit_count, tide_danger)
	if watch != null:
		watch.advance(self)
	var track_trail := (full_level and not simple_mode) or _director.trial_kiting
	var rear := Vector3.ZERO
	if track_trail and (level_id == RunSetup.WASTELAND or _director.trial_kiting) and party == null and _player.velocity.length_squared() > 0.25:
		rear = _player.position - _player.velocity.normalized() * 8.0
	_director.advance(delta, _camera, objective, rear, beacon_ember.station_rate() if beacon_ember != null else 1.0)
	var enemies := _director.get_children()
	if tide_trial or surf_lab != null:
		for enemy in enemies:
			if enemy is TideShell:
				enemy.advance_tide(salt, elapsed_ticks)
	combat.advance_statuses(enemies)
	if patrol != null:
		patrol.advance(enemies, tide_danger)
	var lantern_target := Vector3.INF if objective.carrying else objective.lamp.position
	var touching: Dictionary[Chaser, PlayerBody] = {}
	for enemy: Chaser in enemies:
		if enemy.status.freeze_ticks == 0:
			enemy.advance_hazard(delta)
		if enemy.health == 0 or enemy.is_queued_for_deletion():
			continue
		var target := _player if party == null else party.nearest_living(enemy.position)
		if enemy.advance_control(delta) and target != null:
			var destination := enemy.target_point(target.position, lantern_target)
			if ferry != null:
				enemy.navigation_waypoint = ferry.waypoint(enemy.position, destination)
			elif mine != null:
				enemy.navigation_waypoint = mine.waypoint(enemy.position, destination)
			elif cavern != null:
				enemy.navigation_waypoint = cavern.waypoint(enemy.position, destination)
			elif track_trail and enemy.config_id in [Config.CHASER, Config.HEAVY]:
				# Close pursuit and contact always use the real player position.
				var follow := enemy.position.distance_squared_to(destination) > 2.25
				enemy.navigation_waypoint = target.trail_position if follow else Vector3.INF
				if watch != null and watch.followers.has(enemy.entity_id):
					enemy.navigation_waypoint = watch.followers[enemy.entity_id]
			if patrol != null and patrol.routes.has(enemy.entity_id):
				enemy.navigation_waypoint = patrol.routes[enemy.entity_id]
			if enemy.chase(destination, delta):
				touching[enemy] = target
		if enemy.config_id == Config.ELITE and setup.contract == RunSetup.VIGIL:
			_advance_vigil(enemy)
	if party != null:
		combat.auto_cast = health.current_health > 0
		party.advance_spells(delta, enemies)
	combat.advance(delta, _player.position, enemies)
	if mine_lab != null:
		mine_lab.advance(elapsed_ticks, _player.position)
	if fire_trail:
		fire_trail.advance(elapsed_ticks, enemies, combat)
		var fx := combat.elemental.skills
		fx.fusion.advance(combat.elemental, elapsed_ticks, fire_trail.fields, fx._winds, fx._trail)
	combat.elemental.skills.finish_tick(combat.elemental)
	_advance_shake(delta)
	var hostile_hits := combat.advance_hostile(delta)
	for target in hostile_hits:
		var bolt := hostile_hits[target]
		_damage_actor(target, bolt.damage, bolt.damage_source)
	for enemy in touching:
		if enemy.health > 0:
			_damage_actor(touching[enemy], enemy.contact_damage, enemy.damage_source)
	_player.set_protection(health.protection_ticks if health.current_health > 0 else 0)
	if party != null:
		party.advance_revives()
	if health.current_health > 0:
		events.advance(self)
	if setup.journey and (health.current_health <= 0 if party == null else party.living_positions().is_empty()):
		_finish(Outcome.DEFEATED)
	elif level_id == RunSetup.FERRY_LAB and ferry.terminal_lit():
		_finish(Outcome.WON)
	elif _boss_defeated or (objective.lit and not full_level) or (elite_wave_started and expedition_elites.is_empty()):
		_finish(Outcome.WON)
	elif (health.current_health == 0 if party == null else party.living_positions().is_empty()):
		_finish(Outcome.DEFEATED)
	elif time_limit_seconds > 0 and remaining_seconds() == 0:
		_finish(Outcome.TIMED_OUT)
	else:
		if party == null:
			var bonus := LampObjective.CARRY_PICKUP_BONUS if objective.carrying else 0.0
			progression.collect_near(_player.position, bonus, false, progression.crystal_bonus())
		else:
			party.collect_experience()
		if next_upgrade_round():
			if stats.first_card_tick < 0:
				stats.first_card_tick = elapsed_ticks
			upgrade_offered.emit()
		elif watch != null:
			watch.after_combat(self)


func _advance_tide_trial() -> void:
	if party == null:
		_tide_guard(health, _player)
	else:
		for member in party.members.values():
			_tide_guard(member.health, member.actor)
	if salt.phase != SaltArena.Phase.WARNING or boss_spawned or objective.lit:
		return
	var end_warning := elapsed_ticks + salt.ticks_left
	if end_warning == _last_warning:
		return
	_last_warning = end_warning
	var sign_z := -1 if salt.side == SaltArena.NORTH else 1
	var point := Vector3(-4.3, 0, sign_z * 5.9) if salt.demonstration else Vector3(-2.9, 0, sign_z * 6.0)
	_director.add_enemy(Config.SHELL, point)
	shells_spawned += 1


func _tide_guard(life: PlayerHealth, actor: PlayerBody) -> void:
	if life.advance_tide(actor, objective, elapsed_ticks):
		combat.show_combat_ring(actor.position, 0.66, Color("#6df8dd"), 0.45, Lang.t("踏浪归来 +12"))
	actor.show_shield(life.shield > 0)


func _setup_charm(id: int, life: PlayerHealth, actor: PlayerBody) -> void:
	_bind_charm(setup.selection_for(id).get("charm", &""), life, actor)


func _bind_charm(choice: StringName, life: PlayerHealth, actor: PlayerBody) -> void:
	life.charm.configure(choice, objective.stations.size())
	life.blocked.connect(func(amount: int) -> void:
		combat.show_combat_ring(actor.position, 0.6, Color("#ffd788"), 0.4, Lang.t("铜漏 · 抵挡 %d") % amount))


func _advance_charm(life: PlayerHealth, actor: PlayerBody) -> void:
	if life.charm.advance(actor, objective, life.current_health > 0, elapsed_ticks):
		var xp := progression.collect_near(actor.position, Charm.RANGE - progression.pickup_radius, true)
		life.charm.trigger(xp)
		combat.show_combat_ring(actor.position, Charm.RANGE, Color("#69ebcb"), 0.45, Lang.t("归途结 · 经验 +%d") % xp)

	if (life.charm.id == Charm.CENSER and life.charm.cooldown == 0 and fire_trail
			and life.charm.inside_ticks >= 3 * Engine.physics_ticks_per_second):
		life.charm.trigger(1)
		fire_trail._leave_field(objective.lamp.position, elapsed_ticks, combat)
		combat.show_combat_ring(objective.lamp.position, 1.4, Color("#ff994f"), 0.4, Lang.t("余烬盏"))


func _record_light(station: Node3D) -> void:
	var record: Dictionary = stats.stations[objective.stations.find(station)]
	if record.lit_tick >= 0:
		return
	record.lit_tick = elapsed_ticks
	if beacon_ember != null and station == beacon_ember.station:
		beacon_ember.on_lit(_player.position, elapsed_ticks)
	if not encounter_rules.is_empty():
		_reward_light(station)
		return
	if is_replica or station_relief.is_empty():
		return
	if party == null:
		_grant_station_relief(_player, health)
	else:
		for member in party.members.values():
			_grant_station_relief(member.actor, member.health)


# _record_light is the per-station idempotency boundary, including off-circle bonuses.
func _reward_light(station: Node3D) -> void:
	if health.current_health <= 0:
		return
	var before := health.current_health
	health.restore_health(int(encounter_rules.heal))
	var healed := health.current_health - before
	var xp := int(encounter_rules.xp) if objective.lit_count <= int(encounter_rules.lights) else 0
	if xp > 0:
		progression.grant_experience(xp, false)
	stats.beacon_rewards.xp += xp
	stats.beacon_rewards.healing += healed
	var rewards := PackedStringArray()
	if xp > 0:
		rewards.append(Lang.t("经验 +%d") % xp)
	if healed > 0:
		rewards.append(Lang.t("生命 +%d") % healed)
	if not station_relief.is_empty() and objective.lit and objective.contains(_player.position):
		health.protection_ticks = maxi(health.protection_ticks,
			roundi(float(station_relief.protectionSeconds) * Engine.physics_ticks_per_second))
		rewards.append(Lang.t("灯台护身"))
	if not rewards.is_empty():
		combat.show_combat_ring(station.position, 1.0, Color("#68f5c3"), 0.85, " · ".join(rewards))


func _grant_station_relief(actor: PlayerBody, life: PlayerHealth) -> void:
	if life.current_health <= 0 or not objective.contains(actor.position):
		return
	var before := life.current_health
	if before * 2 <= life.max_health:
		life.restore_health(int(station_relief.heal))
	var gained := life.current_health - before
	var title := Lang.t("生命 +%d") % gained
	if objective.lit:
		var duration := float(station_relief.protectionSeconds)
		life.protection_ticks = maxi(life.protection_ticks, roundi(duration * Engine.physics_ticks_per_second))
		title = Lang.t("灯台护身") if gained == 0 else Lang.t("护身 · ") + title
	elif gained == 0:
		return
	combat.show_combat_ring(actor.position, 0.8, Color("#68f5c3"), 0.55, title)


func _record_damage(amount: int, source: StringName) -> void:
	stats.damage_by_source[source] = int(stats.damage_by_source.get(source, 0)) + amount
	stats.hits_by_source[source] = int(stats.hits_by_source.get(source, 0)) + 1
	if objective.charging:
		stats.stations[objective.stations.find(objective.station)].charge_damage += amount


func _record_pickup(_amount: int) -> void:
	stats.pickups += 1


func _record_refraction(point: Vector3) -> void:
	stats.refractions += 1
	if mine != null and mine.is_junction_socket(point):
		stats.junction_refractions += 1


func request_lamp_toggle() -> void:
	_lamp_toggle_requested = true


func _on_lamp_recalled(point: Vector3) -> void:
	var caster := combat if party == null else party.members[party.carrier].combat
	caster.elemental.recall(point, _director.get_children())


func _boss_ready() -> bool:
	if ferry != null:
		return ferry.terminal_lit()
	if city != null:
		return city.locked_in()
	return objective.lit


func _restore_station_health(_station: Node3D) -> void:
	var heal := CityArena.HEAL if city != null else SaltArena.HEAL
	if party == null:
		health.restore_health(heal)
	else:
		for member in party.members.values():
			member.health.restore_health(heal)


func _on_mine_station_lit(station: Node3D) -> void:
	var gallery := not simple_mode and station == objective.stations[MineArena.GALLERY]
	var title := ""
	if party == null:
		if encounter_rules.is_empty():
			health.restore_health(MineArena.BEACON_HEAL)
		if gallery:
			title = MineArena.reward_gallery(progression)
	else:
		for member in party.members.values():
			member.health.restore_health(MineArena.BEACON_HEAL)
			if gallery:
				member.gallery_reward = MineArena.reward_gallery(member.progress)
		title = party.members[RunParty.HOST_ID].gallery_reward
	if gallery:
		mine.release_junction(_director)
		combat.show_combat_ring(station.position, 0.85, Color("#86dfcb"), 0.5, title, MineArena.GALLERY_REWARD)


func _on_halfway_reached(point: Vector3) -> void:
	if practice or simple_mode:
		return
	var living: Array[PlayerBody] = []
	if party != null:
		living = party.living_players()
	elif health.current_health > 0:
		living.append(_player)
	for actor in living:
		if actor.hero_id != Heroes.LAMPLIGHTER or not objective.contains(actor.position):
			continue
		var force := maxf(0.0, float(Config.hero_ability(Heroes.LAMPLIGHTER).get("pushForce", 8.5)))
		for enemy: Chaser in _director.get_children():
			if enemy.health > 0 and not enemy.is_queued_for_deletion() and objective.contains(enemy.position):
				enemy.push_away_from(point, force)
		var event := combat.show_combat_ring(point, objective.field_radius, Color("#fff3b6"), 0.45,
			Lang.t("阵灯推波"), SpellCombat.LANTERN_WAVE)
		_shake()
		lantern_pulse.emit(event)
		return


func _shake() -> void:
	if not reduced_camera_motion:
		_shake_left = 0.1


func _advance_shake(delta: float) -> void:
	if _shake_left <= 0.0:
		return
	_shake_left = maxf(0.0, _shake_left - delta)
	_camera.h_offset = sin(_shake_left * 185.0) * _shake_left * 0.46
	_camera.v_offset = cos(_shake_left * 170.0) * _shake_left * 0.26


func remaining_seconds() -> int:
	return maxi(0, time_limit_seconds - floori(float(elapsed_ticks) / Engine.physics_ticks_per_second))


func boss_seconds() -> float:
	if stats.boss_tick < 0:
		return 0.0
	return float(elapsed_ticks - stats.boss_tick) / Engine.physics_ticks_per_second


func _finish(result: Outcome) -> void:
	outcome = result
	if beacon_ember != null:
		beacon_ember.close()
	if result == Outcome.DEFEATED and party == null:
		_player.set_downed(true)
	finished.emit(result)


func _damage_actor(actor: Node3D, amount: int, source: StringName) -> void:
	if actor != _player:
		if party != null and party.damage(actor, amount, source):
			defeat_source = source
		return
	if amount <= 0 or health.current_health == 0:
		return
	if source != &"tide" and health.protection_ticks == 0 and combat.elemental.skills.block():
		health.protection_ticks = roundi(0.6 * Engine.physics_ticks_per_second)
		combat.show_combat_ring(actor.position, 1.3, Color("#77ffcf"), 0.4, Lang.t("风盾抵挡"))
		return
	health.take_damage(amount, source)
	if health.current_health == 0:
		defeat_source = source


func _on_area_attack(attacker: Chaser, from: Vector3, to: Vector3, radius: float, damage: int, force: float) -> void:
	var targets: Array[PlayerBody] = [_player]
	if party != null:
		targets = party.living_players()
	var start := Vector2(from.x, from.z)
	var end := Vector2(to.x, to.z)
	for actor in targets:
		var point := Vector2(actor.position.x, actor.position.z)
		var nearest := start if start.is_equal_approx(end) else Geometry2D.get_closest_point_to_segment(point, start, end)
		if point.distance_squared_to(nearest) > radius * radius or not attacker.claim_area_victim(actor):
			continue
		if damage > 0:
			_damage_actor(actor, damage, attacker.damage_source)
		if force > 0.0:
			var offset := (point - nearest).normalized()
			actor.impulse += (Vector3(offset.x, 0.0, offset.y) if not offset.is_zero_approx() else attacker.basis.z) * force


func _on_attack_feedback(point: Vector3, radius: float, tint: Color, title: String) -> void:
	combat.show_combat_ring(point, radius, tint, 0.4, title)
	if not title.is_empty():
		_shake()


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
	if elite_wave_started:
		expedition_elites.erase(entity_id)
	if boss_spawned and entity_id == _boss_id:
		_boss_defeated = true
	defeated_count += 1
	var enemy := _director.enemy_at(entity_id)
	if fire_trail and is_instance_valid(enemy) and not combat.elemental.skills.fusion.resolving:
		fire_trail.on_death(enemy)
		combat.elemental.skills.on_death(enemy)
	var xp := enemy.xp_value if is_instance_valid(enemy) else 1
	if patrol != null:
		xp += patrol.claim(entity_id)
	progression.drop_experience(ground_position, xp)
	if is_instance_valid(enemy) and enemy.drops_relic:
		var side := -1.0 if ground_position.x > 0.0 else 1.0
		progression.drop_experience(ground_position + Vector3(0.28 * side, 0.0, 0.0), 0, true)
	enemy_defeated.emit(entity_id, ground_position)


func _update_camera() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var aspect := viewport_size.x / maxf(1.0, viewport_size.y)
	var view_half_height := _camera.size * 0.5
	var camera_back := _camera.basis.z
	# The ground footprint is deeper than the orthographic image at a tilted pitch.
	var ground_half_view := Vector2(view_half_height * aspect, view_half_height / camera_back.y)
	var margin := Vector2.ONE * EDGE_MARGIN
	if cavern != null:
		margin.x = 3.3
	var travel := (_arena.half_size + margin - ground_half_view).max(
		Vector2.ZERO
	)
	var focus := Vector2(_player.position.x, _player.position.z).clamp(-travel, travel)
	if _arena is Landscape:
		var extent := _arena.half_size - ground_half_view
		var lateral := maxf(0.0, extent.x + _arena.side_margin)
		focus.x = clampf(_player.position.x, -lateral, lateral)
		focus.y = clampf(_player.position.z, minf(0., -extent.y - _arena.north_margin), maxf(0., extent.y + 1.4))
	if cavern != null:
		focus.y -= 0.65
	_camera.position = Vector3(focus.x, 0.0, focus.y) + camera_back * CAMERA_DISTANCE
