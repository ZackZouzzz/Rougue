extends RefCounted
## One instance per caster. Called on simulation ticks only. No element application or RNG draws here.
const Catalog = preload("res://game/progression/fusion_catalog.gd")
const Lang = preload("res://game/ui/language.gd")
const Chaser = preload("res://game/world/chaser.gd")
const GOLD := Color("#ffbd55")
const CYAN := Color("#99ecff")
const VIOLET := Color("#ce9eff")
var owned: Dictionary
var activations := 0
var hits := 0
var resolving := false
var _interval := maxi(1, roundi(Engine.physics_ticks_per_second * 0.5))
var _feedback := {}
var _overloads: Array[Vector3] = []
var _next_arc := 0
var _nodes := {}


func _init(stacks: Dictionary) -> void:
	owned = stacks


func _flash(magic, key: StringName, point: Vector3, radius: float, tint: Color, kind: StringName) -> void:
	activations += 1
	var now: int = magic._combat_ticks
	if now < int(_feedback.get(key, 0)):
		return
	var row: Dictionary = Catalog.RECIPES[key]
	var title := ""
	if now >= int(_feedback.get(row.legend, 0)):
		title = Lang.t(row.title if owned.has(row.legend) else row.name)
		_feedback[row.legend] = now + _interval * 5
	_feedback[key] = now + maxi(1, _interval / 3)
	magic._owner.show_combat_ring(point, radius, tint, 0.4, title, kind)


func _hit(magic, target: Chaser, amount: int) -> void:
	# The synchronous death signal still records the kill, loot and boss outcome.
	resolving = true
	if owned.has(&"book_mist"):
		target.status.chill(Engine.physics_ticks_per_second, 0.65)
	magic._owner._resolve_hit(target, roundi(amount * 1.25) if owned.has(&"chapter_fuse") else amount)
	resolving = false
	hits += 1


func on_death(enemy: Chaser) -> void:
	if owned.has(Catalog.OVERLOAD) and enemy.status.shock_ticks > 0 and (
			enemy.status.burn_ticks > 0 or enemy.status.burn_last_tick):
		_overloads.append(enemy.position)
	if owned.has(Catalog.MAGNET) and enemy.status.freeze_ticks > 0:
		# A lethal freeze still gets a final discharge at the frozen position.
		_nodes[enemy.entity_id] = enemy.position


func orbit(magic, point: Vector3, source_id: int) -> void:
	if not owned.has(Catalog.STORM) or magic._combat_ticks < _next_arc:
		return
	var plus := owned.has(Catalog.STORM_PLUS)
	var nearby: Array = magic._nearby(point, 3.0)
	var count := 0
	for enemy: Chaser in nearby:
		if enemy.entity_id == source_id:
			continue
		magic._owner.show_lightning(point, enemy.position, VIOLET)
		_hit(magic, enemy, 18 if plus else 12)
		count += 1
		if count >= (3 if plus else 1):
			break
	# Against a lone surviving enemy, ground the arc on the blade's primary target.
	if count == 0 and not nearby.is_empty():
		var primary: Chaser = nearby[0]
		magic._owner.show_lightning(magic._origin, primary.position, VIOLET)
		_hit(magic, primary, 18 if plus else 12)
		count = 1
	if count > 0:
		_next_arc = magic._combat_ticks + maxi(1, _interval / 2)
		_flash(magic, Catalog.STORM, point, 0.9, VIOLET, &"volt_pulse")


func crystal(magic, enemy: Chaser, point: Vector3) -> void:
	if not owned.has(Catalog.CRYSTAL):
		return
	var plus := owned.has(Catalog.CRYSTAL_PLUS)
	if enemy.health > 0:
		# A shard burn cannot overwrite a direct bolt or propagate another generation.
		if enemy.status.burn_ticks <= 0 or enemy.status.burn_generation == 3:
			magic.skills.count_ignite(enemy)
			enemy.status.ignite(6 * _interval, _interval, (3.0 if plus else 1.5) * (1.25 if owned.has(&"chapter_fuse") else 1.0), 3)
			enemy.update_status_marks()
	if plus:
		for other: Chaser in magic._nearby(point, 1.5):
			if other.status.crystal_ready <= magic._combat_ticks:
				other.status.crystal_ready = magic._combat_ticks + _interval
				_hit(magic, other, 12)
	_flash(magic, Catalog.CRYSTAL, point, 0.75, GOLD, &"frost_gold")


func advance(magic, tick: int, fields: Array, winds: Array, tracks: Array) -> void:
	if not _overloads.is_empty():
		_explode(magic)
	if tick % _interval != 0:
		return
	if owned.has(Catalog.MAGNET):
		_discharge(magic)
	if owned.has(Catalog.TWISTER):
		_cyclones(magic, fields, winds)
		_cyclones(magic, fields, magic._zones)
	if owned.has(Catalog.MIST):
		_steam(magic, fields, tracks)


func _explode(magic) -> void:
	var plus := owned.has(Catalog.OVERLOAD_PLUS)
	var radius := 3.5 if plus else 2.25
	var hit := {}
	for point in _overloads:
		_flash(magic, Catalog.OVERLOAD, point, radius, GOLD, &"solar_gold")
		for enemy: Chaser in magic._nearby(point, radius):
			if not hit.has(enemy):
				hit[enemy] = true
				_hit(magic, enemy, 40 if plus else 24)
	_overloads.clear()


func _discharge(magic) -> void:
	var plus := owned.has(Catalog.MAGNET_PLUS)
	for enemy: Chaser in magic._enemies:
		if enemy.health > 0 and enemy.status.freeze_ticks > 0:
			_nodes[enemy.entity_id] = enemy.position
	var struck := {}
	for id in _nodes:
		var point: Vector3 = _nodes[id]
		var count := 0
		for target: Chaser in magic._nearby(point, 3.5):
			if target.entity_id == id or struck.has(target):
				continue
			struck[target] = true
			magic._owner.show_lightning(point, target.position, CYAN)
			_hit(magic, target, 15 if plus else 9)
			count += 1
			if count >= (4 if plus else 2):
				break
		if count:
			_flash(magic, Catalog.MAGNET, point, 1.25, CYAN, &"volt_pulse")
	_nodes.clear()


func _cyclones(magic, fields: Array, winds: Array) -> void:
	var plus := owned.has(Catalog.TWISTER_PLUS)
	for zone in winds:
		if zone.get("kind", &"") not in [&"vortex", &"eye", &"spark"] and float(zone.get("pull", 0)) <= 0:
			continue
		if not zone.get("lit", false):
			for field in fields:
				if zone.point.distance_squared_to(field.point) <= pow(float(zone.radius) + float(field.radius), 2):
					zone.lit = true
					break
		if not zone.get("lit", false):
			continue
		var radius := float(zone.radius) + (1.0 if plus else 0.0)
		_flash(magic, Catalog.TWISTER, zone.point, radius, GOLD, &"fusion_whirl")
		for enemy: Chaser in magic._nearby(zone.point, radius):
			if enemy.status.cyclone_ready <= magic._combat_ticks:
				enemy.status.cyclone_ready = magic._combat_ticks + _interval
				_hit(magic, enemy, 14 if plus else 8)


func _steam(magic, fields: Array, tracks: Array) -> void:
	var plus := owned.has(Catalog.MIST_PLUS)
	var radius := 3.0 if plus else 2.0
	var hit := {}
	for field in fields:
		for track in tracks:
			var near := Geometry3D.get_closest_point_to_segment(field.point, track.a, track.b)
			if near.distance_squared_to(field.point) > pow(float(track.r) + float(field.radius), 2):
				continue
			var center := near.lerp(field.point, float(track.r) / (float(track.r) + float(field.radius)))
			_flash(magic, Catalog.MIST, center, radius, CYAN, &"fusion_mist")
			for enemy: Chaser in magic._nearby(center, radius):
				if hit.has(enemy):
					continue
				hit[enemy] = true
				enemy.status.chill(_interval + 1, 0.4 if plus else 0.6)
				_hit(magic, enemy, 10 if plus else 6)
			break
