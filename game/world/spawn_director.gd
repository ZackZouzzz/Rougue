extends Node3D

const Lang = preload("res://game/ui/language.gd")

signal batch_member(enemy: CharacterBody3D)
signal hostile_shot_requested(origin: Vector3, direction: Vector3, speed: float, damage: int, source: StringName)
signal area_attack_requested(attacker: Node3D, from: Vector3, to: Vector3, radius: float, damage: int, force: float)
signal enemy_self_defeated(entity_id: int, point: Vector3)
signal attack_feedback(point: Vector3, radius: float, tint: Color, title: String)

const Config = preload("res://game/content/combat_config.gd")
const ChaserBatch = preload("res://game/world/bestiary/chaser_batch.gd")
const Chaser = preload("res://game/world/chaser.gd")
const Charger = preload("res://game/world/charger.gd")
const Shooter = preload("res://game/world/ranged_enemy.gd")
const LampObjective = preload("res://game/world/lamp_objective.gd")
const CHASER_SCENE: PackedScene = preload("res://game/world/chaser.tscn")
const CHARGER_SCENE: PackedScene = preload("res://game/world/charger.tscn")
const RANGED_SCENE: PackedScene = preload("res://game/world/ranged_enemy.tscn")
const BOMBER_SCENE: PackedScene = preload("res://game/world/bomber.tscn")
const ELITE_SCENE: PackedScene = preload("res://game/world/elite_brute.tscn")
const BOSS_SCENE: PackedScene = preload("res://game/world/gatekeeper.tscn")
const ARENA = preload("res://game/world/graybox_arena.gd")
const SCENES := {
	Config.SHELL: preload("res://game/world/tide_shell.tscn"), Config.CHASER: CHASER_SCENE, Config.HEAVY: CHASER_SCENE,
	Config.CHARGER: CHARGER_SCENE, Config.SHOOTER: RANGED_SCENE,
	Config.BOMBER: BOMBER_SCENE, Config.ELITE: ELITE_SCENE, Config.GATEKEEPER: BOSS_SCENE,
}
const WALL_INSET := 0.55
const VIEW_CLEARANCE := 0.53
const SPAWN_SPACING := 0.72
const SPAWN_ATTEMPTS := 36
const TRIAL_CAP := Config.DIFFICULTY_DEFAULTS["trialCap"]
const FULL_CAP := Config.DIFFICULTY_DEFAULTS["fullCap"]
const ATTACK_MULTIPLIERS := {
	"enemyDamageMultiplier": ["contactDamage", "damage", "explosionDamage", "projectileDamage"],
	"warningDurationMultiplier": ["telegraphDuration", "fuseDuration"],
	"attackCooldownMultiplier": ["cooldown", "fireCooldown"],
	"attackRangeMultiplier": ["width", "radius", "triggerRadius", "explosionRadius"],
	"rangedPreferredRangeMultiplier": ["preferredRange"],
	"chargeRangeMultiplier": ["triggerRange", "chargeDistance", "length"],
	"chargeSpeedMultiplier": ["chargeSpeed"],
	"projectileSpeedMultiplier": ["projectileSpeed"],
	"bossNovaProjectileCountMultiplier": ["projectileCount"],
	"bossNovaSummonCountMultiplier": ["summonCount"],
}
const WHOLE_ATTACK_VALUES := ["contactDamage", "damage", "explosionDamage", "projectileDamage", "projectileCount", "summonCount"]

@export var enabled := true
var full_level := false
var cap_station_guards := false
var party_size := 1
var arena_half_size := ARENA.HALF_SIZE
var lit_beacons := 0
var camera: Camera3D
var spawn_allowed: Callable
var difficulty_id := Config.NORMAL

var _settings: Dictionary
var _level_rules: Dictionary
var _enemy_rules: Dictionary[StringName, Dictionary] = {}
var _pools: Dictionary[int, Array] = {}
var _rng := RandomNumberGenerator.new()
var _actors: Dictionary[int, Chaser] = {}
var _next_entity_id := 1
var _spawn_left := 0.0
var _charging_number := 0
var boss_scene: PackedScene = BOSS_SCENE
var _first_surges: Dictionary[int, bool] = {}
var wave_rate := 1.0
var wave_hint := ""
var trial_kiting := false
var _paired := false
var _rest_end := 0
var _guard_quiet := 0
var _crowd: ChaserBatch


func _ready() -> void:
	configure_difficulty(difficulty_id)
	if DisplayServer.get_name() != "headless":
		_crowd = ChaserBatch.new()
		add_child(_crowd, false, Node.INTERNAL_MODE_FRONT)


func configure_difficulty(id: StringName, level_rules: Dictionary = {}) -> void:
	var normalized := Config.normalize_difficulty(id)
	if not _settings.is_empty() and difficulty_id == normalized and _level_rules == level_rules:
		return
	difficulty_id = normalized
	_level_rules = level_rules
	trial_kiting = normalized == Config.EASY and not full_level and level_rules == Config.EASY_TRIAL
	_paired = false
	_settings = Config.difficulty(difficulty_id).merged(_level_rules, true)
	_enemy_rules.clear()
	_pools.clear()
	for station in _settings.beaconPools:
		var roster: Dictionary = _settings.beaconPools[station]
		var pool: Array[StringName] = []
		for kind in roster:
			for slot in int(roster[kind]):
				pool.append(StringName(kind))
		_pools[int(station)] = pool
	_spawn_left = _interval(_charging_number)


func set_run_seed(value: int) -> void:
	_rng.seed = value


# Advance the ambient spawn budget only. Scripted guards and bosses stay on their own clocks.
func update_wave(tick: int, just_lit: bool, tide_danger: bool) -> void:
	wave_rate = 1.0
	wave_hint = ""
	if trial_kiting:
		var seconds := float(tick) / Engine.physics_ticks_per_second
		_paired = seconds >= float(_settings.pairAfterSeconds)
		if seconds >= float(_settings.restAfterSeconds):
			wave_rate = float(_settings.restRate)
		return
	var rates: Array = _settings.waveRates
	if not enabled or not full_level or rates.is_empty():
		return
	var hz := Engine.physics_ticks_per_second
	if just_lit:
		_rest_end = tick + 3 * hz
	var second := floori(float(tick - 1) / hz) % 60
	var phase := 0 if second < 20 else (1 if second < 35 else (2 if second < 45 else 3))
	wave_rate = rates[phase]
	if tick < _rest_end:
		wave_rate = rates[3]
	elif tide_danger or _guard_quiet > 0:
		wave_rate = minf(1.0, wave_rate)
	_guard_quiet = maxi(0, _guard_quiet - 1)
	if wave_rate < 1.0:
		var remaining := maxi(60 - second if phase == 3 else 0, ceili(float(_rest_end - tick) / hz))
		wave_hint = Lang.t("喘息 %d秒") % remaining
	elif wave_rate > 1.0:
		wave_hint = Lang.t("强袭") if phase == 2 else Lang.t("增援")


func advance(delta: float, view: Camera3D, objective: LampObjective = null, rear: Vector3 = Vector3.ZERO,
		station_rate := 1.0) -> void:
	camera = view
	var number := 0
	var origin := rear
	if objective != null:
		lit_beacons = objective.lit_count
		if objective.charging:
			number = objective.stations.find(objective.station) + 1
			origin = objective.station.position
	if not enabled:
		return
	if number != _charging_number:
		_charging_number = number
		_spawn_left = _interval(number)
	var pace := 1.0 if trial_kiting and number > 0 else wave_rate
	_spawn_left -= delta * pace * (station_rate if number > 0 else 1.0)
	if _spawn_left <= 0.000001:
		_spawn_left += _interval(number)
		_spawn_batch(number, origin)


func add_station_guards(point: Vector3, station_number: int) -> void:
	if _first_surges.has(station_number):
		return
	_first_surges[station_number] = true
	_guard_quiet = 2 * Engine.physics_ticks_per_second
	_charging_number = station_number
	_spawn_left = _interval(station_number)
	_spawn_batch(station_number, point, station_number >= 2)


func _interval(number: int) -> float:
	var base := float(_settings.chargingInterval if number > 0 else _settings.roamingInterval)
	if _paired and number == 0:
		base *= 2.0
	return base * float(_settings.spawnIntervalMultiplier)


func population_cap() -> int:
	return int(_settings.fullCap if full_level else _settings.trialCap) + int(_settings.partyCapBonus) * (party_size - 1)


func can_add_encounter_enemy(id: StringName) -> bool:
	return enabled and has_encounter_room(id)


func has_encounter_room(id: StringName) -> bool:
	if get_child_count() >= population_cap():
		return false
	if id == Config.CHARGER:
		return int(_special_room().get(id, 1)) > 0 and _can_charge()
	return id == Config.CHASER


func _spawn_batch(number: int, origin: Vector3, guaranteed_elite: bool = false) -> void:
	var batch: Array = _settings.chargingBatchSize if number > 0 else _settings.roamingBatchSize
	var count := _rng.randi_range(int(batch[0]), int(batch[1]))
	if number == 0 and _paired:
		count = 2
	# Reinforce the moving pack without multiplying special rolls or shortening the rest.
	var extra := int(_settings.surgeChasers) if number == 0 and wave_rate > 1.0 else 0
	var cap := population_cap()
	if guaranteed_elite and bool(_settings.guaranteedElite) and (not cap_station_guards or get_child_count() < cap):
		var elite_point := _find_spawn_position(origin, false)
		if not elite_point.is_finite():
			elite_point = _edge_away_from(origin)
		batch_member.emit(add_enemy(Config.ELITE, elite_point))
		count -= 1
	var room := _special_room()
	for index in mini(count + extra, maxi(0, cap - get_child_count())):
		# One roaming scout can still flank. The rest prefer the off-screen rear.
		var scout := number == 0 and index == 0 and (not trial_kiting or _paired)
		var point := _find_spawn_position(Vector3.ZERO if scout else origin, false)
		if not point.is_finite():
			return
		if index >= count:
			add_chaser(point)
			continue
		var id := Config.CHASER if _rng.randf() < float(_settings.roamingChaserShare) else Config.CHARGER
		if number > 0:
			var pool := _pools[number]
			id = pool[_rng.randi_range(0, pool.size() - 1)]
		if room.has(id):
			if room[id] <= 0:
				id = Config.CHASER
			else:
				room[id] -= 1
		var actor := add_enemy(id, point)
		if id == Config.CHASER:
			batch_member.emit(actor)


# Fixed sentries and bridge encounters keep their scripted roles but consume ambient slots.
func _special_room() -> Dictionary:
	var room: Dictionary = _settings.activeCaps.duplicate()
	if not room.is_empty():
		for foe: Chaser in _actors.values():
			# A defeated moth still occupies its slot until it explodes.
			if room.has(foe.config_id) and not foe.is_queued_for_deletion():
				room[foe.config_id] -= 1
	room[Config.BOMBER] = mini(int(_settings.mothsPerBatch), int(room.get(Config.BOMBER, 99)))
	return room


func _can_charge() -> bool:
	var remaining := int(_settings.simultaneousCharges)
	for foe: Chaser in _actors.values():
		if foe.config_id != Config.CHARGER or foe.health <= 0 or foe.is_queued_for_deletion():
			continue
		if (foe as Charger).phase in [Charger.Phase.WARNING, Charger.Phase.CHARGING]:
			remaining -= 1
			if remaining <= 0:
				return false
	return true


func add_chaser(point: Vector3) -> Chaser:
	return add_enemy(Config.CHASER, point)


func add_boss(point: Vector3) -> Chaser:
	return add_enemy(Config.GATEKEEPER, point)


func enemy_at(id: int) -> Chaser:
	return _actors.get(id)


func _add_enemy(scene: PackedScene, point: Vector3) -> Chaser:
	for id: StringName in SCENES:
		if SCENES[id] == scene:
			return add_enemy(id, point)
	return null


func add_enemy(config_id: StringName, point: Vector3) -> Chaser:
	var scene: PackedScene = boss_scene if config_id == Config.GATEKEEPER else SCENES[config_id]
	var creature := scene.instantiate() as Chaser
	var instance_id := _next_entity_id
	_next_entity_id += 1
	creature.position = point
	creature.entity_id = instance_id
	var rule := _enemy_rule(config_id)
	var hp_scale := float(_settings.enemyHealthMultiplier) * (1.0 + float(_settings.hpScalingPerBeaconLit) * lit_beacons)
	if config_id == Config.GATEKEEPER:
		hp_scale = float(_settings.bossHealthMultiplier) * (1.0 + 0.35 * (party_size - 1))
	creature.configure(config_id, rule, hp_scale)
	if scene == CHASER_SCENE:
		creature.get_node("Body").crowd = _crowd
	if config_id == Config.HEAVY:
		(creature.get_node("Body") as Node3D).scale *= 1.28
	if config_id == Config.CHARGER and int(_settings.simultaneousCharges) > 0:
		(creature as Charger).can_charge = _can_charge
	if creature is Charger:
		creature.arena_half_size = arena_half_size
	_actors[instance_id] = creature
	creature.tree_exiting.connect(func() -> void: _actors.erase(instance_id), CONNECT_ONE_SHOT)
	creature.hostile_shot_requested.connect(hostile_shot_requested.emit)
	creature.area_attack_requested.connect(area_attack_requested.emit)
	creature.self_defeated.connect(enemy_self_defeated.emit)
	creature.attack_feedback.connect(attack_feedback.emit)
	creature.summons_requested.connect(_summon_at_edges)
	add_child(creature)
	return creature


func _enemy_rule(id: StringName) -> Dictionary:
	if _enemy_rules.has(id):
		return _enemy_rules[id]
	var base := Config.boss(id) if id == Config.GATEKEEPER else Config.enemy(id)
	var rule := base.duplicate(true)
	# Cap pursuit after map modifiers. Slower local speeds and telegraphed dashes stay intact.
	rule.moveSpeed *= float(_settings.enemyMoveSpeedMultiplier)
	rule.moveSpeed = minf(rule.moveSpeed, float(_settings.walkSpeedCaps.get(String(id), INF)))
	rule.xpValue = roundi(float(rule.get("xpValue", 1)) * float(_settings.enemyXpMultiplier))
	var attack_settings := _settings.merged(_settings.bossAttackModifiers, true) if id == Config.GATEKEEPER else _settings
	_scale_attack(rule, attack_settings)
	if id == Config.SHOOTER and not rule.rangedConfig.has("telegraphDuration"):
		rule.rangedConfig.telegraphDuration = Shooter.WINDUP
	for key in ["chargeConfig", "rangedConfig", "explodeConfig"]:
		if rule.has(key):
			_scale_attack(rule[key], attack_settings)
	for skill: Dictionary in rule.get("skills", []):
		_scale_attack(skill, attack_settings)
	_enemy_rules[id] = rule
	return rule


func _scale_attack(rule: Dictionary, settings: Dictionary) -> void:
	for multiplier in ATTACK_MULTIPLIERS:
		for key in ATTACK_MULTIPLIERS[multiplier]:
			if rule.has(key):
				var amount := float(rule[key]) * float(settings[multiplier])
				rule[key] = roundi(amount) if key in WHOLE_ATTACK_VALUES else amount


func _summon_at_edges(config_id: StringName, count: int) -> void:
	for index in count:
		var point := _find_spawn_position(Vector3.ZERO, true)
		if not point.is_finite():
			point = _edge_away_from(Vector3.ZERO)
		add_enemy(config_id, point)


func _find_spawn_position(origin: Vector3, edge_only: bool) -> Vector3:
	var limit := arena_half_size - Vector2.ONE * WALL_INSET
	var visible_area := Rect2()
	if is_instance_valid(camera):
		var viewport_rect := camera.get_viewport().get_visible_rect()
		var padding := VIEW_CLEARANCE * viewport_rect.size.y / camera.size
		visible_area = viewport_rect.grow(padding)
	var actors := get_children()
	var best := Vector3.INF
	var distance := INF
	for attempt in SPAWN_ATTEMPTS:
		var point := Vector3(_rng.randf_range(-limit.x, limit.x), 0.0, _rng.randf_range(-limit.y, limit.y))
		if edge_only:
			point = _edge_away_from(origin)
		if spawn_allowed.is_valid() and not spawn_allowed.call(point):
			continue
		if is_instance_valid(camera) and visible_area.has_point(camera.unproject_position(to_global(point))):
			continue
		var clear := true
		for actor: Node3D in actors:
			if actor.position.distance_squared_to(point) < SPAWN_SPACING * SPAWN_SPACING:
				clear = false
				break
		if not clear:
			continue
		if origin == Vector3.ZERO:
			return point
		var gap := point.distance_squared_to(origin)
		if gap < distance:
			best = point
			distance = gap
	return best


func _edge_away_from(origin: Vector3) -> Vector3:
	var limit := arena_half_size - Vector2.ONE * WALL_INSET
	var side := _rng.randi_range(0, 3)
	var x_sign := -1.0 if origin.x > 0.0 or side == 0 else 1.0
	var z_sign := -1.0 if origin.z > 0.0 or side == 2 else 1.0
	var point := (Vector3(x_sign * limit.x, 0.0, _rng.randf_range(-limit.y, limit.y)) if side < 2
		else Vector3(_rng.randf_range(-limit.x, limit.x), 0.0, z_sign * limit.y))
	if spawn_allowed.is_valid() and not spawn_allowed.call(point):
		point.x = x_sign * limit.x
		if not spawn_allowed.call(point):
			point.x = -point.x
	return point
