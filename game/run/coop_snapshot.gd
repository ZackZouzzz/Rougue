extends RefCounted

const TideShell = preload("res://game/world/tide_shell.gd")
var _ice_meshes := {}
const Run = preload("res://game/run/run.gd")
const Party = preload("res://game/run/run_party.gd")
const Player = preload("res://game/world/player.gd")
const Progress = preload("res://game/progression/run_progression.gd")
const Chaser = preload("res://game/world/chaser.gd")
const Charger = preload("res://game/world/charger.gd")
const Gatekeeper = preload("res://game/world/gatekeeper.gd")
const Ranged = preload("res://game/world/ranged_enemy.gd")
const Bomber = preload("res://game/world/bomber.gd")
const Drop = preload("res://game/progression/experience_drop.gd")
const Projectile = preload("res://game/combat/straight_projectile.gd")
const Bolt = preload("res://game/combat/configured_bolt.gd")
const Config = preload("res://game/content/combat_config.gd")
const Combat = preload("res://game/combat/spell_combat.gd")
const PLAYER_SCENE = preload("res://game/world/player.tscn")

var _fields: Dictionary = {}
var _players: Dictionary[int, Player] = {}
var _enemies: Dictionary[int, Chaser] = {}
var _bolts: Dictionary[int, Node3D] = {}
var _drops: Dictionary[int, Node3D] = {}
var _destinations: Dictionary[Node3D, Vector3] = {}
var _seen_feedback: Dictionary[int, int] = {}


static func capture(run: Run, id: int) -> Dictionary:
	var station_data: Array = []
	for station in run.objective.stations:
		station_data.append([station.charged_ticks, station.lit, station.locked])
	var player_data: Array = []
	var trails := []
	var fields := []
	if run.fire_trail:
		for field in run.fire_trail.fields:
			# Peer zero reserves a separate namespace for team-wide burning ground.
			fields.append([[0, field.uid], field.point, field.radius, run.fire_trail.visual_time(field, run.elapsed_ticks)])
	var bolt_data: Array = []
	var feedback: Array = []
	var member := run.party.members[id]
	for peer: int in run.party.members:
		var other := run.party.members[peer]
		player_data.append([peer, other.actor.position, other.actor.get_node("Mage").rotation.y,
			other.health.current_health, other.revive_ticks, other.actor.boost_until_tick, other.actor.boost_ready_tick])
		if run.tide_trial:
			player_data[-1].append(other.health.shield)
			for track in other.combat.elemental.wake.snapshot():
				trails.append([peer, track])
		elif run.setup.echo_trial:
			for line in other.combat.elemental.fuse.snapshot():
				trails.append([peer, line])
		_collect_bolts(bolt_data, other.combat.bolts, false)
		var rig := other.actor.rig
		player_data[-1].append_array([rig.cast_id, rig.last_element, other.health.protection_ticks, other.actor.sprint_until_tick])
		if run.setup.journey:
			for zone in other.combat.elemental._zones:
				if zone.has("field"):
					fields.append([[peer, zone.uid], zone.point, zone.radius, zone.time])
		for event in other.combat.feedback_events:
			if event[1] == Run.MineArena.GALLERY_REWARD:
				var personal: Array = event.duplicate()
				personal[7] = member.gallery_reward
				feedback.append(personal)
			elif event[1] != Combat.LANTERN_WAVE:
				feedback.append(event)
	_collect_bolts(bolt_data, run.combat.hostile_bolts, true)
	var enemy_data: Array = []
	for enemy: Chaser in run.get_node("Enemies").get_children():
		var warning := 0.0
		var circle := Vector3.INF
		if enemy is Charger:
			warning = enemy.visible_warning_length()
			if enemy is Gatekeeper and enemy._circle.visible:
				circle = enemy._circle.global_position
		elif enemy is Ranged:
			warning = enemy.aim_length() if enemy._aim_mark.visible else -1.0
		elif enemy is Bomber and enemy._circle.visible:
			warning = enemy.fuse_left
		enemy_data.append([enemy.entity_id, enemy.config_id, enemy.position, enemy.rotation.y, enemy.health,
			enemy.status.chill_ticks, enemy.status.burn_ticks, warning, circle, enemy.max_health,
			enemy is Gatekeeper and enemy.enraged])
		if run.tide_trial:
			enemy_data[-1].append_array([enemy.status.freeze_ticks, enemy.status.frost_slow_ticks, enemy.state if enemy is TideShell else 0])
		enemy.rig.capture_motion(enemy_data[-1])
	var drops: Array = []
	for drop: Drop in run.progression.get_children():
		drops.append([drop.get_instance_id(), drop.position, drop.value, drop.relic])
	var objective := run.objective
	var progress := member.progress
	var wake := member.combat.elemental.wake
	var hp := member.health
	return {
		"tick": run.elapsed_ticks, "outcome": run.outcome, "kills": run.defeated_count,
		"cause": run.defeat_source, "steam": run.combat.steam_burst_count, "reactions": run.combat.reaction_count,
		"stations": station_data, "lit": objective.lit_count, "station": objective.stations.find(objective.station),
		"charge_required": objective.required_ticks(),
		"lamp": objective.lamp.position, "carrying": objective.carrying, "charging": objective.charging,
		"aligned": objective.aligned, "carrier": run.party.carrier, "field_radius": objective.field_radius,
		"refracted": objective.placement_refracted, "refractions": run.stats.refractions,
		"pickups": run.stats.pickups, "hits": member.health.hits_taken,
		"bridge_shield": run.ferry != null and run.ferry.bridge_shield.active,
		"tower": run.ferry.beam.snapshot() if run.ferry != null else [],
		"tide": run.salt.tide_origin() if run.salt != null else [],
		"city": run.city.snapshot(id) if run.city != null else [],
		"health": [member.health.current_health, member.health.max_health],
		"trial": [hp.shield, hp.shield_until, hp.shield_ready, hp.outside_since, hp.shields_earned,
			wake.hits, wake.freezes, wake.boss_slows, trails] if run.tide_trial else [],
		"echo": [member.combat.elemental.fuse.stats(), trails] if run.setup.echo_trial else [],
		"charm": member.health.charm.snapshot(),
		"last_light": [hp.last_light_ready, hp.last_light_spent], "pace": run._director.wave_hint,
		"build": [progress.level, progress.experience, progress.offer_id, progress.offer_options,
			progress._spell_levels, progress.upgrade_stacks, progress.free_offer],
		"waiting": run.party.waiting_for_choices(), "paused": run.get_tree().paused,
		"players": player_data, "enemies": enemy_data, "bolts": bolt_data, "drops": drops,
		"feedback": feedback, "fields": fields, "elites": run.expedition_elites, "wave": run.elite_wave_started,
	}


static func _collect_bolts(rows: Array, root: Node3D, hostile: bool) -> void:
	for bolt: Projectile in root.get_children():
		var element := StringName(bolt.rule.element) if bolt is Bolt else (&"ICE" if bolt.element == 2 else &"FIRE")
		var boosted: bool = bolt is Bolt and bolt.empowered
		rows.append([bolt.get_instance_id(), bolt.position, bolt.rotation.y, element, hostile, boosted])


func apply(run: Run, id: int, state: Dictionary) -> void:
	run.elapsed_ticks = state.tick
	run.outcome = state.outcome
	run.defeated_count = state.kills
	run.defeat_source = state.cause
	run.combat.steam_burst_count = state.steam
	run.combat.reaction_count = state.reactions
	run.health.current_health = state.health[0]
	run.health.max_health = state.health[1]
	run.health.hits_taken = state.hits
	run.health.charm.sync(state.charm)
	run.health.last_light_ready = state.last_light[0]
	run.health.last_light_spent = state.last_light[1]
	run._director.wave_hint = state.pace
	if run.tide_trial:
		var data: Array = state.trial
		run.health.shield = data[0]
		run.health.shield_until = data[1]
		run.health.shield_ready = data[2]
		run.health.outside_since = data[3]
		run.health.shields_earned = data[4]
		var wake := run.combat.elemental.wake
		wake.hits = data[5]
		wake.freezes = data[6]
		wake.boss_slows = data[7]
		_sync_trails(run, data[8])
	elif run.setup.echo_trial:
		run.combat.elemental.fuse.sync(state.echo[0], state.echo[1])
	run.stats.pickups = state.pickups
	run.stats.refractions = state.refractions
	var build: Array = state.build
	run.progression.level = build[0]
	run.progression.experience = build[1]
	run.progression.offer_id = build[2]
	run.progression.offer_options.assign(build[3])
	var spells: Dictionary[StringName, int] = {}
	spells.assign(build[4])
	run.progression._spell_levels = spells
	run.progression.upgrade_stacks.assign(build[5])
	run.progression.free_offer = build[6]
	var objective := run.objective
	objective.replica_charge_ticks = state.charge_required
	run.replica_lamp_carrier = state.carrier
	objective.lit_count = state.lit
	objective.station = objective.stations[state.station]
	objective.carrying = state.carrying
	objective.charging = state.charging
	objective.aligned = state.aligned
	objective.placement_refracted = state.refracted
	objective.lamp.position = state.lamp
	objective.field_radius = state.field_radius
	objective.update_field_display()
	for index in objective.stations.size():
		var station := objective.stations[index]
		station.charged_ticks = state.stations[index][0]
		station.lit = state.stations[index][1]
		station.locked = state.stations[index][2]
		station.update_display(objective.required_ticks())
	if run.ferry != null:
		run.ferry.sync_objective()
		run.ferry.beam.sync(state.tower)
		run.ferry.bridge_shield.set_active(state.bridge_shield)
	if run.salt != null:
		run.salt.sync_start(state.tide[0], state.tide[1], state.tide[2], run.elapsed_ticks)
	_apply_players(run, id, state.players)
	var holder := _players.get(state.carrier) as Player
	run.objective.set_holder(holder.rig if holder != null else null)
	_apply_enemies(run, state.enemies)
	if run.city != null:
		run.city.apply_snapshot(state.city, run.boss if is_instance_valid(run.boss) else null)
	if run.setup.journey:
		run.elite_wave_started = state.wave
		var ids: Array[int] = []
		for remote_id in state.elites:
			if _enemies.has(remote_id):
				var elite := _enemies[remote_id]
				ids.append(elite.entity_id)
				if elite.entity_id not in run.expedition_elites:
					run.mark_elite(elite)
		run.expedition_elites = ids
	_sync_fields(run, state.fields)
	_apply_bolts(run, state.bolts)
	_apply_drops(run, state.drops)
	for event: Array in state.feedback:
		var uid: int = event[0]
		if not _seen_feedback.has(uid):
			_seen_feedback[uid] = run.elapsed_ticks
			run.combat.replay_feedback(event)
	for uid in _seen_feedback.keys():
		if run.elapsed_ticks - _seen_feedback[uid] > 120:
			_seen_feedback.erase(uid)
	var local := run.get_node("Player") as Player
	objective.near_station = local.position.distance_squared_to(objective.station.position) <= objective.PLACE_RADIUS * objective.PLACE_RADIUS


func interpolate(run: Run, delta: float) -> void:
	for actor in _destinations:
		if is_instance_valid(actor):
			actor.position = actor.position.lerp(_destinations[actor], minf(1.0, delta * 20.0))
	run._update_camera()
	run._advance_shake(delta)


func _sync_trails(run: Run, rows: Array) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var present := {}
	for row in rows:
		var track: Array = row[1]
		var key := Vector2i(row[0], track[0])
		present[key] = true
		if not _ice_meshes.has(key):
			_ice_meshes[key] = run.combat.elemental.wake.draw_track(track[1], track[2])
		_ice_meshes[key].material_override.set_shader_parameter("fade", minf(track[3] / 18.0, 1.0))
	for key in _ice_meshes.keys():
		if not present.has(key):
			_ice_meshes[key].queue_free()
			_ice_meshes.erase(key)


func _sync_fields(run: Run, rows: Array) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var alive := {}
	for row in rows:
		var key = row[0]
		alive[key] = true
		if not _fields.has(key):
			_fields[key] = run.combat.elemental._ember_field(row[1], row[2])
		_fields[key].mesh.material.set_shader_parameter("age", 2.0 - float(row[3]))
	for key in _fields.keys():
		if not alive.has(key):
			_fields[key].queue_free()
			_fields.erase(key)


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
				actor.set_hero(run.setup.selection_for(peer).hero_id)
			_players[peer] = actor
			actor.position = row[1]
		_destinations[actor] = row[1]
		actor.get_node("Mage").rotation.y = row[2]
		actor.set_downed(row[3] == 0)
		actor.boost_until_tick = row[5]
		actor.boost_ready_tick = row[6]
		if run.tide_trial:
			actor.show_shield(row[7] > 0)
		var start := 8 if run.tide_trial else 7
		if row.size() >= start + 4:
			actor.sprint_until_tick = row[start + 3]
			actor.update_boost_glow(run.elapsed_ticks)
			if row[start] != actor.rig.cast_id:
				actor.rig.cast_spell(row[start + 1])
				actor.rig.cast_id = row[start]
			actor.set_protection(row[start + 2] if row[3] > 0 else 0)
			if peer == id:
				run.health.protection_ticks = row[start + 2]
	_remove_absent(_players, alive)


func _apply_enemies(run: Run, rows: Array) -> void:
	var director := run.get_node("Enemies")
	var alive := {}
	for row: Array in rows:
		var id: int = row[0]
		var kind := StringName(row[1])
		alive[id] = true
		var enemy := _enemies.get(id) as Chaser
		if enemy == null:
			enemy = director.add_enemy(kind, row[2])
			_enemies[id] = enemy
			if kind == Config.GATEKEEPER:
				run.boss = enemy
				run.boss_spawned = true
		_destinations[enemy] = row[2]
		enemy.rotation.y = row[3]
		enemy.health = row[4]
		enemy.max_health = row[9]
		enemy.status.chill_ticks = row[5]
		enemy.status.burn_ticks = row[6]
		if run.tide_trial:
			enemy.status.freeze_ticks = row[11]
			enemy.status.frost_slow_ticks = row[12]
			if enemy is TideShell and enemy.state != row[13]:
				enemy.sync_state(row[13])
		enemy.update_status_marks()
		enemy.rig.sync_motion(row, 14 if run.tide_trial else 11)
		# Anchor the telegraph to the authoritative origin, not a trailing interpolated pose.
		if (enemy is Charger and row[7] > 0.0) or (enemy is Ranged and row[7] >= 0.0):
			enemy.position = row[2]
		if enemy is Charger:
			enemy.display_charge_warning(row[7])
		if enemy is Gatekeeper:
			enemy.set_enraged(row[10])
			var center: Vector3 = row[8]
			enemy._circle.visible = center.is_finite()
			if enemy._circle.visible:
				enemy._circle.global_position = center
		elif enemy is Bomber:
			if row[7] > 0.0:
				enemy.position = row[2]
			enemy.show_fuse(row[7])
		if enemy is Ranged:
			enemy.show_aim(row[7] >= 0.0, row[7])
	_remove_absent(_enemies, alive)


func _apply_bolts(run: Run, rows: Array) -> void:
	var active := {}
	for row: Array in rows:
		var id: int = row[0]
		active[id] = true
		var bolt := _bolts.get(id) as Node3D
		if bolt == null:
			var scene := run.combat.projectile_scene(row[3])
			if row[4]:
				scene = run.combat.HOSTILE_BOLT
			bolt = scene.instantiate() as Node3D
			if not row[4]:
				bolt.set_meta(&"spell_element", row[3])
			run.combat.bolts.add_child(bolt)
			bolt.position = row[1]
			_bolts[id] = bolt
		_destinations[bolt] = row[1]
		bolt.rotation.y = row[2]
		if row[5] and not bolt.has_meta(&"empowered"):
			bolt.set_meta(&"empowered", true)
			var size := float(Config.spell(Config.WIND).lanternBuff.sizeMultiplier) if row[3] == &"WIND" else 1.0
			for mesh: MeshInstance3D in bolt.get_children():
				mesh.material_override = Bolt.LAMP_GOLD
				mesh.scale *= size
	_remove_absent(_bolts, active)


func _apply_drops(run: Run, rows: Array) -> void:
	var active := {}
	for row: Array in rows:
		var id: int = row[0]
		active[id] = true
		if not _drops.has(id):
			var drop := Progress.create_drop(row[1], row[2], row[3])
			run.progression.add_child(drop)
			_drops[id] = drop
	_remove_absent(_drops, active)


func _remove_absent(nodes: Dictionary, active: Dictionary) -> void:
	for id in nodes.keys():
		if not active.has(id):
			var node: Node3D = nodes[id]
			if node is Chaser:
				node.rig.vanish()
			_destinations.erase(node)
			node.queue_free()
			nodes.erase(id)
