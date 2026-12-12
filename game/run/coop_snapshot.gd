extends RefCounted

const Run = preload("res://game/run/run.gd")
const Party = preload("res://game/run/run_party.gd")
const Player = preload("res://game/world/player.gd")
const Progress = preload("res://game/progression/run_progression.gd")
const Chaser = preload("res://game/world/chaser.gd")
const Charger = preload("res://game/world/charger.gd")
const Gatekeeper = preload("res://game/world/gatekeeper.gd")
const Ranged = preload("res://game/world/ranged_enemy.gd")
const Projectile = preload("res://game/combat/straight_projectile.gd")
const PLAYER_SCENE = preload("res://game/world/player.tscn")
const DROP_SCENE = preload("res://game/progression/experience_drop.tscn")

var _players: Dictionary[int, Player] = {}
var _enemies: Dictionary[int, Chaser] = {}
var _bolts: Dictionary[int, Node3D] = {}
var _drops: Dictionary[int, Node3D] = {}
var _destinations: Dictionary[Node3D, Vector3] = {}


static func capture(run: Run, id: int) -> Dictionary:
	var station_data: Array = []
	for station in run.objective.stations:
		station_data.append(station.charged_ticks)
	var player_data: Array = []
	var bolt_data: Array = []
	var member := run.party.members[id]
	for peer: int in run.party.members:
		var other := run.party.members[peer]
		player_data.append([peer, other.actor.position, other.actor.get_node("Mage").rotation.y,
			other.health.current_health, other.revive_ticks])
		_collect_bolts(bolt_data, other.combat.bolts, false)
	_collect_bolts(bolt_data, run.combat.hostile_bolts, true)
	var enemy_data: Array = []
	for enemy: Chaser in run.get_node("Enemies").get_children():
		var kind := 0
		var warning := 0.0
		var circle := Vector3.INF
		if enemy is Charger:
			kind = 3 if enemy is Gatekeeper else 1
			if enemy._warning.visible:
				warning = enemy._distance_left
			if enemy is Gatekeeper and enemy._circle.visible:
				circle = enemy._circle.global_position
		elif enemy is Ranged:
			kind = 2
			warning = 1.0 if enemy._aim_mark.visible else 0.0
		enemy_data.append([enemy.entity_id, kind, enemy.position, enemy.rotation.y, enemy.health,
			enemy.status.chill_ticks, enemy.status.burn_ticks, warning, circle, enemy.max_health])
	var drops: Array = []
	for drop: Node3D in run.progression.get_children():
		drops.append([drop.get_instance_id(), drop.position])
	var objective := run.objective
	var progress := member.progress
	return {
		"tick": run.elapsed_ticks, "outcome": run.outcome, "kills": run.defeated_count,
		"cause": run.defeat_source, "steam": run.combat.steam_burst_count,
		"stations": station_data, "lit": objective.lit_count, "station": objective.stations.find(objective.station),
		"lamp": objective.lamp.position, "carrying": objective.carrying, "charging": objective.charging,
		"aligned": objective.aligned, "carrier": run.party.carrier,
		"health": [member.health.current_health, member.health.max_health],
		"build": [progress.level, progress.experience, progress.offer_id, progress.offer_options, progress._spell_levels],
		"waiting": run.party.waiting_for_choices(), "paused": run.get_tree().paused,
		"players": player_data, "enemies": enemy_data, "bolts": bolt_data, "drops": drops,
	}


static func _collect_bolts(rows: Array, root: Node3D, hostile: bool) -> void:
	for bolt: Projectile in root.get_children():
		rows.append([bolt.get_instance_id(), bolt.position, bolt.rotation.y, bolt.element, hostile])


func apply(run: Run, id: int, state: Dictionary) -> void:
	run.elapsed_ticks = state.tick
	run.outcome = state.outcome
	run.defeated_count = state.kills
	run.defeat_source = state.cause
	run.combat.steam_burst_count = state.steam
	run.health.current_health = state.health[0]
	run.health.max_health = state.health[1]
	var build: Array = state.build
	run.progression.level = build[0]
	run.progression.experience = build[1]
	run.progression.offer_id = build[2]
	run.progression.offer_options.assign(build[3])
	var spells: Dictionary[StringName, int] = {}
	spells.assign(build[4])
	run.progression._spell_levels = spells
	var objective := run.objective
	run.replica_lamp_carrier = state.carrier
	objective.lit_count = state.lit
	objective.station = objective.stations[state.station]
	objective.carrying = state.carrying
	objective.charging = state.charging
	objective.aligned = state.aligned
	objective.lamp.position = state.lamp
	objective.field.visible = not objective.carrying and not objective.lit
	for index in objective.stations.size():
		var station := objective.stations[index]
		station.charged_ticks = state.stations[index]
		station.lit = station.charged_ticks >= objective.required_ticks()
		station.update_display(objective.required_ticks())
	_apply_players(run, id, state.players)
	_apply_enemies(run, state.enemies)
	_apply_bolts(run, state.bolts)
	_apply_drops(run, state.drops)
	var local := run.get_node("Player") as Player
	objective.near_station = local.position.distance_squared_to(objective.station.position) <= objective.PLACE_RADIUS * objective.PLACE_RADIUS


func interpolate(run: Run, delta: float) -> void:
	for actor in _destinations:
		if is_instance_valid(actor):
			actor.position = actor.position.lerp(_destinations[actor], minf(1.0, delta * 20.0))
	run._update_camera()


func _apply_players(run: Run, id: int, rows: Array) -> void:
	var alive := {}
	for row: Array in rows:
		var peer: int = row[0]
		alive[peer] = true
		var actor := _players.get(peer) as Player
		if actor == null:
			actor = run.get_node("Player") as Player if peer == id else PLAYER_SCENE.instantiate() as Player
			if peer != id:
				run.add_child(actor)
			_players[peer] = actor
			actor.position = row[1]
		_destinations[actor] = row[1]
		actor.get_node("Mage").rotation.y = row[2]
		actor.set_downed(row[3] == 0)
	_remove_absent(_players, alive)


func _apply_enemies(run: Run, rows: Array) -> void:
	var director := run.get_node("Enemies")
	var alive := {}
	for row: Array in rows:
		var id: int = row[0]
		var kind: int = row[1]
		alive[id] = true
		var enemy := _enemies.get(id) as Chaser
		if enemy == null:
			var scenes := [director.CHASER_SCENE, director.CHARGER_SCENE, director.RANGED_SCENE, director.BOSS_SCENE]
			enemy = director._add_enemy(scenes[kind], row[2])
			_enemies[id] = enemy
			if kind == 3:
				run.boss = enemy
				run.boss_spawned = true
		_destinations[enemy] = row[2]
		enemy.rotation.y = row[3]
		enemy.health = row[4]
		enemy.max_health = row[9]
		enemy.status.chill_ticks = row[5]
		enemy.status.burn_ticks = row[6]
		enemy.update_status_marks()
		if enemy is Charger:
			enemy._warning.visible = row[7] > 0.0
			if enemy._warning.visible:
				enemy._warning_mesh.size = Vector2(enemy.hit_radius * 2.0, row[7])
				enemy._warning.position.z = row[7] * 0.5
		if enemy is Gatekeeper:
			var center: Vector3 = row[8]
			enemy._circle.visible = center.is_finite()
			if enemy._circle.visible:
				enemy._circle.global_position = center
		if enemy is Ranged:
			enemy._aim_mark.visible = row[7] > 0.0
	_remove_absent(_enemies, alive)


func _apply_bolts(run: Run, rows: Array) -> void:
	var active := {}
	for row: Array in rows:
		var id: int = row[0]
		active[id] = true
		var bolt := _bolts.get(id) as Node3D
		if bolt == null:
			var scene := run.combat.FIRE_BOLT
			if row[4]:
				scene = run.combat.HOSTILE_BOLT
			elif row[3] == 2:
				scene = run.combat.FROST_NEEDLE
			bolt = scene.instantiate() as Node3D
			run.combat.bolts.add_child(bolt)
			bolt.position = row[1]
			_bolts[id] = bolt
		_destinations[bolt] = row[1]
		bolt.rotation.y = row[2]
	_remove_absent(_bolts, active)


func _apply_drops(run: Run, rows: Array) -> void:
	var active := {}
	for row: Array in rows:
		var id: int = row[0]
		active[id] = true
		if not _drops.has(id):
			var drop := DROP_SCENE.instantiate() as Node3D
			drop.position = row[1]
			run.progression.add_child(drop)
			_drops[id] = drop
	_remove_absent(_drops, active)


func _remove_absent(nodes: Dictionary, active: Dictionary) -> void:
	for id in nodes.keys():
		if not active.has(id):
			var node: Node3D = nodes[id]
			_destinations.erase(node)
			node.queue_free()
			nodes.erase(id)
