extends RefCounted

const Player = preload("res://game/world/player.gd")
const Health = preload("res://game/combat/player_health.gd")
const Progress = preload("res://game/progression/run_progression.gd")
const Combat = preload("res://game/combat/spell_combat.gd")
const PLAYER_SCENE = preload("res://game/world/player.tscn")
const HOST_ID := 1
const REVIVE_RADIUS := 0.8
const REVIVE_SECONDS := 3

class Member:
	var actor: Player
	var health: Health
	var progress: Progress
	var combat: Combat
	var movement := Vector2.ZERO
	var updated_at := 0
	var revive_ticks := 0

var members: Dictionary[int, Member] = {}
var carrier := HOST_ID
var _requests: Dictionary[int, bool] = {}
var _run: Node


func configure(run: Node, ids: PackedInt32Array) -> void:
	_run = run
	var host := Member.new()
	host.actor = run.get_node("Player")
	host.health = run.health
	host.progress = run.progression
	host.combat = run.combat
	members[HOST_ID] = host
	for id in ids:
		if id == HOST_ID:
			continue
		var guest := Member.new()
		guest.actor = PLAYER_SCENE.instantiate() as Player
		guest.actor.position = host.actor.position + Vector3(0.52 * members.size(), 0.0, 0.45)
		run.add_child(guest.actor)
		guest.health = Health.new()
		run.add_child(guest.health)
		guest.progress = Progress.new()
		guest.progress.include_frost_needle = run.full_level
		guest.progress.set_run_seed(hash([run.run_seed, members.size()]))
		run.add_child(guest.progress)
		guest.combat = host.combat.duplicate(Node.DUPLICATE_SCRIPTS) as Combat
		run.add_child(guest.combat)
		guest.combat._burst_targets = host.combat._burst_targets
		guest.combat.enemy_died.connect(run._record_enemy_death)
		guest.combat.steam_burst_triggered.connect(_record_guest_burst)
		members[id] = guest
	host.progress.experience_gained.connect(_share_experience)
	run.get_node("Enemies").party_size = members.size()


func remove(id: int) -> void:
	var member := members.get(id) as Member
	if member == null:
		return
	if carrier == id:
		if _run.objective.carrying:
			_run.objective.advance(member.actor.position, true, [], true)
		carrier = HOST_ID
	_requests.erase(id)
	members.erase(id)
	_run.get_node("Enemies").party_size = members.size()
	member.actor.queue_free()
	member.health.queue_free()
	member.progress.queue_free()
	member.combat.queue_free()


func move_remote(tick: int) -> void:
	for id in members:
		if id == HOST_ID:
			continue
		var member := members[id]
		member.health.advance_tick()
		if member.health.current_health > 0:
			var fresh := tick - member.updated_at < 30
			member.actor.apply_movement(member.movement if fresh else Vector2.ZERO)
		member.actor.set_hurt_flash(member.health.current_health > 0 and member.health.protection_ticks % 10 > 4)


func living_positions() -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for member in members.values():
		if member.health.current_health > 0:
			positions.append(member.actor.position)
	return positions


func nearest_living(point: Vector3) -> Player:
	var actor: Player
	var distance := INF
	for member in members.values():
		var candidate: float = member.actor.position.distance_squared_to(point)
		if member.health.current_health > 0 and candidate < distance:
			actor = member.actor
			distance = candidate
	return actor


func damage(actor: Node3D, amount: int) -> bool:
	for member in members.values():
		if member.actor == actor and member.health.current_health > 0:
			member.health.take_damage(amount)
			return member.health.current_health == 0
	return false


func advance_lamp(host_requested: bool) -> void:
	if host_requested:
		_requests[HOST_ID] = true
	var objective = _run.objective
	var holder := members[carrier]
	if objective.carrying and holder.health.current_health == 0:
		objective.advance(holder.actor.position, true, living_positions(), true)
	var toggle := false
	var order := _requests.keys()
	order.sort()
	for id in order:
		var member := members[id]
		if member.health.current_health == 0:
			continue
		var nearby: bool = member.actor.position.distance_squared_to(objective.lamp.position) <= 0.76
		if id == carrier or (not objective.carrying and nearby):
			carrier = id
			holder = member
			toggle = true
			break
	_requests.clear()
	objective.advance(holder.actor.position, toggle, living_positions(), true)


func request_lamp(id: int) -> void:
	if members.has(id):
		_requests[id] = true


func advance_spells(delta: float, enemies: Array[Node]) -> void:
	for id in members:
		var member := members[id]
		if id == HOST_ID:
			continue
		var builds := member.progress
		member.combat.auto_cast = member.health.current_health > 0
		member.combat.advance(delta, member.actor.position, enemies,
			builds.spell_level(Progress.FIRE), builds.spell_level(Progress.FROST), builds.spell_level(Progress.NEEDLE))


func advance_revives() -> void:
	for id in members:
		var member := members[id]
		if member.health.current_health > 0:
			member.actor.set_downed(false)
			continue
		member.actor.set_downed(true)
		var teammate := nearest_living(member.actor.position)
		if teammate == null or teammate.position.distance_squared_to(member.actor.position) > REVIVE_RADIUS * REVIVE_RADIUS:
			member.revive_ticks = 0
			continue
		member.revive_ticks += 1
		if member.revive_ticks >= REVIVE_SECONDS * Engine.physics_ticks_per_second:
			member.health.revive()
			member.actor.set_downed(false)
			member.revive_ticks = 0


func collect_experience() -> void:
	var shared: Progress = _run.progression
	for id in members:
		var member := members[id]
		if member.health.current_health > 0:
			var bonus := member.progress.pickup_radius - shared.pickup_radius
			if _run.objective.carrying and id == carrier:
				bonus += _run.objective.CARRY_PICKUP_BONUS
			shared.collect_near(member.actor.position, bonus)


func _share_experience(amount: int) -> void:
	for id in members:
		if id != HOST_ID:
			members[id].progress.grant_experience(amount)


func _record_guest_burst() -> void:
	var combat := members[HOST_ID].combat
	combat.steam_burst_count += 1
	combat.steam_burst_triggered.emit()


func open_offers() -> bool:
	if not members[HOST_ID].progress.open_next_offer():
		return false
	for id in members:
		if id != HOST_ID:
			members[id].progress.open_next_offer()
	return true


func waiting_for_choices() -> bool:
	for member in members.values():
		if member.progress.offer_id != 0:
			return true
	return false
