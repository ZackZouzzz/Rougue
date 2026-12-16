extends RefCounted

const Lang = preload("res://game/ui/language.gd")
var mine_lab: Node3D

const Config = preload("res://game/content/combat_config.gd")
const FrostBranch = preload("res://game/content/frost_branch.gd")
const EmberShader = preload("res://game/combat/ember_field.gdshader")
const Bolt = preload("res://game/combat/configured_bolt.gd")
const Chaser = preload("res://game/world/chaser.gd")
const Lamp = preload("res://game/world/lamp_objective.gd")
const Progress = preload("res://game/progression/run_progression.gd")
const Heroes = preload("res://game/content/hero_catalog.gd")
const SHOT_HEIGHT := Vector3(0.0, 0.21, 0.0)
const MULTICAST_SPREAD := 8.0
const WIND_AIM_RANGE := 6.0
const RECALL_SLOW := 0.5
const RELAY_COLOR := Color("#79eee8")

const FrostWake = preload("res://game/combat/frost_wake.gd")
const SkillEffects = preload("res://game/combat/skill_effects.gd")
var skills: SkillEffects
const FireFuse = preload("res://game/combat/fire_fuse.gd")
var fuse: FireFuse
var wake: FrostWake
var cooldowns: Dictionary[StringName, float] = {}
var frost_branch: StringName = &""
var frost_rule: Dictionary = {}
var frost_casts := 0
var frost_hits := 0
var fire_branch: StringName = &""
var fire_hits := 0
var ember_zones := 0
# A single clock per caster, independent of jumps, hits and cooldown resets.
var fire_direct_scale := 1.0
var pulse_period := 1.0
var pulse_range := 1.0
var pulse_ticks := 0
var _next_pulse := 0
var _pulse_boosted := false
var _pulse_damage := 0
var first_pulse_tick := -1
var _combat_ticks := 0
var _owner: Node3D
var _objective: Lamp
var _progress: Progress
var _enemies: Array[Node] = []
var _ground_points := PackedVector2Array()
var _zones: Array[Dictionary] = []
var _origin := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _hero_id := Heroes.LAMPLIGHTER
var _simple_mode := false
const FireVolley = preload("res://game/combat/fire_volley.gd")
var _volley: FireVolley


func configure(owner: Node3D, objective: Lamp, progress: Progress, seed_value: int,
		hero_id: StringName, simple_mode: bool = false) -> void:
	_owner = owner
	_objective = objective
	_progress = progress
	skills = SkillEffects.new(progress.upgrade_stacks)
	_hero_id = hero_id
	if hero_id == Heroes.ECHO:
		fuse = FireFuse.new(owner, objective)
	if hero_id == Heroes.TIDEKEEPER:
		wake = FrostWake.new(owner)
		cooldowns[Config.WAKE] = Config.WAKE_RULE.cooldown
	_simple_mode = simple_mode
	_rng.seed = hash([seed_value, &"combat"])


func set_frost_branch(id: StringName) -> void:
	frost_branch = id
	frost_rule = FrostBranch.rule(id)


func advance(delta: float, origin: Vector3, enemies: Array[Node], auto_cast: bool,
		query: PhysicsRayQueryParameters3D) -> void:
	_enemies = enemies
	_origin = origin
	_advance_zones(delta)
	if delta > 0.0:
		_combat_ticks += 1
		if fuse != null:
			fuse.advance(enemies, auto_cast, _apply_spell, _progress.modifiers)
		skills.advance(self, _combat_ticks, origin)
		if pulse_ticks <= 0 and skills.owned.has(&"volt_pulse"):
			pulse_ticks = 1
			_pulse_boosted = false
			_pulse_damage = int(Config.spell(Config.VOLT).pulse.damage)
			if _next_pulse <= 0:
				_next_pulse = _pulse_interval(Config.spell(Config.VOLT).pulse)
		if pulse_ticks > 0:
			_advance_pulse()
	if wake != null:
		wake.sample(origin, auto_cast)
	var rate := 1.0
	if not _simple_mode and _objective.contains(origin):
		rate += float(Config.lantern().insideCastSpeedBonus) + float(_progress.modifiers.get("insideCastSpeedBonus", 0.0))
	for id in _progress.equipped_spells():
		var factor := 1.0
		if id == Config.WIND and skills.owned.has(&"wind_pressure"):
			factor += 0.35
		if id == Config.ICE and skills.owned.has(&"ice_chill"):
			factor += 0.35
		if id == Config.VOLT and skills.owned.has(&"volt_shock"):
			factor += 0.2
		if id == Config.FIRE:
			if _progress.upgrade_stacks.has(Config.FireTree.EMBERS):
				factor += 0.25
			if _progress.upgrade_stacks.has(Config.FireTree.CHAIN):
				factor += 0.25
		cooldowns[id] = maxf(0.0, cooldowns.get(id, 0.0) - delta * rate * factor)
		if auto_cast and cooldowns[id] <= 0.000001:
			var rule := Config.spell(id)
			cooldowns[id] = float(rule.cooldown)
			if not cast(rule):
				cooldowns[id] = 0.0
	if wake != null:
		wake.advance(enemies, _apply_spell)
	# Movement has finished. Many simultaneous area hits can share the ground positions,
	# but health and cover must be checked live, in the original enemy order.
	if enemies.size() >= 64 and _owner.bolts.get_child_count() >= 32:
		_ground_points.resize(enemies.size())
		for index in enemies.size():
			var enemy := enemies[index] as Chaser
			var point := enemy.position
			_ground_points[index] = Vector2(point.x, point.z)
	for bolt: Node3D in _owner.bolts.get_children():
		if bolt is Bolt and not bolt.is_queued_for_deletion():
			bolt.step(delta, origin, _objective, enemies, query, _on_bolt_hit, _refract, not _simple_mode)
	_ground_points.clear()


func cast(rule: Dictionary) -> bool:
	if rule.id == Config.WAKE:
		if wake == null:
			return false
		wake.lay(_objective.contains(_origin))
		_owner.spell_cast.emit(&"ICE")
		return true
	var challenge: bool = not frost_rule.is_empty() and rule.id == Config.ICE
	if challenge:
		rule = frost_rule
	if rule.id == Config.ICE and skills.owned.has(&"ice_pierce"):
		rule = rule.duplicate()
		rule.pierce = int(rule.pierce) + 2
		if skills.owned.has(&"ice_shuttle"):
			rule.speed = float(rule.speed) * 1.25
			rule.baseDamage = float(rule.baseDamage) * 1.3
	elif rule.id == Config.WIND and skills.owned.has(&"wind_pressure"):
		rule = rule.duplicate()
		rule.windScale = 1.2
		rule.baseDamage = float(rule.baseDamage) * 1.25
	var kind: String = rule.attackType
	var reach := float(rule.get("searchRadius", rule.get("range", Bolt.DEFAULT_REACH)))
	if kind == "SPIRAL_PROJECTILE":
		reach = WIND_AIM_RANGE
	var target := _nearest(_origin, reach, {}, Vector2.ZERO, kind == "CHAIN_LIGHTNING" or rule.id == Config.FUSE)
	# Only refractable projectiles may target an empty socket. Chains still need a living target.
	var aim_socket: bool = (mine_lab != null and (rule.id == Config.ICE or
		(mine_lab.campaign and rule.id in [Config.FIRE, Config.WIND])) and mine_lab.can_aim(_origin, reach))
	if target == null and not aim_socket:
		return false
	_owner.spell_cast.emit(StringName(rule.element))
	if _simple_mode:
		var direction := _ground_direction(_origin, target.position)
		if direction.is_zero_approx():
			direction = Vector3.FORWARD
		spawn_bolt(rule, {}, float(rule.get("simpleDamage", rule.baseDamage)), _origin + SHOT_HEIGHT, direction, false, false)
		return true
	if rule.id == Config.FUSE:
		var direction := _ground_direction(_origin, target.position)
		fuse.cast(_origin, Vector3.FORWARD if direction.is_zero_approx() else direction)
		return true
	var mods := _progress.modifiers.duplicate()
	if challenge:
		frost_casts += 1
	var damage := float(rule.baseDamage) * (1.0 + float(mods.get("damageMultiplierDelta", 0.0)))
	var count := int(rule.projectileCount) + int(mods.get("bonusProjectileCount", 0))
	var twin: bool = rule.id == Config.WIND and _progress.trees_enabled
	if twin:
		count += 1
	if rule.id == Config.WIND and skills.owned.has(&"wind_pressure"):
		count += 1 if twin else 2
	if rule.id == Config.ICE and skills.owned.has(&"ice_split"):
		mods.splitCount = int(mods.get("splitCount", 0)) + 2
		mods.splitDamageRatio = 0.5
		mods.splitAngleDeg = 36.0
	if kind == "CHAIN_LIGHTNING":
		if skills.owned.has(&"volt_jumps"):
			count += 2
		_chain(rule, damage, target, int(rule.chainCount) + count - 1)
		return true

	var outside := not _objective.carrying and not _objective.contains(_origin)
	var aim := _objective.lamp.position if aim_socket else target.position
	var may_refract := outside and bool(mods.get("enableLanternRefract", false))
	var lamp_in_range := _ground_distance(_origin, _objective.lamp.position) <= reach * reach
	if not aim_socket and may_refract and lamp_in_range and _objective.contains(target.position):
		aim = _objective.lamp.position
	var heading := _ground_direction(_origin, aim)
	if heading.is_zero_approx():
		heading = Vector3.FORWARD
	# Aim the first blade at the nearest target, accounting for its curved flight.
	var bias := 0.0
	if twin:
		var chord := sqrt(_ground_distance(_origin, aim))
		bias = asin(clampf(chord * Bolt.WIND_TURN_SPEED / (2.0 * float(rule.speed)), 0.0, 1.0))
	for index in count:
		var spread := (index - (count - 1) * 0.5) * deg_to_rad(MULTICAST_SPREAD)
		if twin:
			spread = -bias
			if index > 0:
				spread += (1.0 if index % 2 == 0 else -1.0) * TAU * ceilf(index * 0.5) / count
		if challenge and frost_branch == FrostBranch.HAIL:
			spread = FrostBranch.hail_angle(index)
		elif may_refract and index == count / 2:
			spread = 0.0
		spawn_bolt(rule, mods, damage, _origin + SHOT_HEIGHT, heading.rotated(Vector3.UP, spread), may_refract)
	return true


func spawn_bolt(rule: Dictionary, mods: Dictionary, amount: float, origin: Vector3, heading: Vector3,
		may_refract: bool, may_split: bool = true) -> Bolt:
	var scene: PackedScene = _owner.projectile_scene(StringName(rule.element))
	var bolt: Bolt
	if not _simple_mode and rule.id == Config.FIRE and DisplayServer.get_name() != "headless":
		if _volley == null:
			_volley = FireVolley.new(scene)
			_owner.bolts.add_child(_volley, false, Node.INTERNAL_MODE_FRONT)
		bolt = Bolt.new()
		bolt.batched_fire = true
	else:
		bolt = scene.instantiate() as Bolt
	bolt.configure(rule, mods, amount, origin, heading, may_refract, may_split)
	if rule.has("windScale"):
		bolt.scale *= float(rule.windScale)
	if frost_branch == FrostBranch.SHUTTLE and rule.id == Config.ICE:
		bolt.scale = Vector3(1.35, 1.35, 1.8)
	_owner.bolts.add_child(bolt)
	return bolt


func _on_bolt_hit(bolt: Bolt, target: Chaser, point: Vector3) -> void:
	if bolt.modifiers.get("shard", false):
		skills.shard_hit(_owner, target, roundi(bolt.hit_damage))
		skills.fusion.crystal(self, target, point)
		return
	if bolt.rule.id == Config.ICE:
		_owner.show_combat_ring(point, 0.45, Color("#38ceff"), 0.46, "", &"frost_gold" if bolt.empowered else &"frost_hit")
	elif _simple_mode and bolt.rule.id == Config.FIRE and _owner.visuals:
		_owner.visuals.impact(point, 0.38, false, false)
	if not frost_rule.is_empty() and bolt.rule.id == Config.ICE:
		frost_hits += 1
	if _simple_mode:
		_owner._resolve_hit(target, maxi(1, roundi(bolt.hit_damage)), true)
		return
	var rule := bolt.rule
	var mods := bolt.modifiers
	var amount := bolt.hit_damage
	var empowered := bolt.empowered
	if rule.attackType == "PROJECTILE_AOE":
		var radius := float(rule.aoeRadius)
		if empowered:
			radius *= float(rule.lanternBuff.aoeRadiusMultiplier)
		var direct := amount
		if rule.id == Config.FIRE and fire_branch == &"core":
			radius *= 0.75
			direct *= 1.35
		elif rule.id == Config.FIRE and fire_branch == &"ember":
			direct *= 0.85
			fire_hits += 1
			if fire_hits % 3 == 0:
				ember_zones += 1
				_zones.append({"point": point, "radius": radius, "damage": amount * 0.25,
					"time": 2.0, "next": 0.5, "interval": 0.5, "pull": 0.0,
					"uid": ember_zones, "field": _ember_field(point, radius)})
		if rule.id == Config.FIRE:
			direct *= fire_direct_scale
		_owner.show_combat_ring(point, radius, Color("#ff8542"), 0.28, "", &"solar_gold" if empowered else &"solar")
		for enemy: Chaser in _nearby(point, radius):
			_apply_spell(rule, enemy, direct if enemy == target else amount, empowered, false, mods, point)
	else:
		_apply_spell(rule, target, amount, empowered, false, mods, bolt.global_position - bolt._direction)
	if mods.get("ice_fragment", false):
		skills.fusion.crystal(self, target, point)
	if bolt.may_split:
		bolt.may_split = false
		var count := int(mods.get("splitCount", 0))
		if count > 0:
			_split(bolt, target, point, count)


func _split(bolt: Bolt, target: Chaser, point: Vector3, count: int) -> void:
	var radius := deg_to_rad(float(bolt.modifiers.splitAngleDeg))
	var damage := bolt.hit_damage * float(bolt.modifiers.splitDamageRatio)
	var fragment := bolt.modifiers
	if bolt.rule.id == Config.ICE and skills.owned.has(Config.Skills.Fusion.CRYSTAL):
		fragment = fragment.duplicate()
		fragment.ice_fragment = true
	for index in count:
		var angle := lerpf(-radius * 0.5, radius * 0.5, float(index) / maxf(1.0, count - 1))
		var heading := bolt._direction.rotated(Vector3.UP, angle)
		var shard := spawn_bolt(bolt.rule, fragment, damage, point + heading * 0.05, heading, false, false)
		shard.exclude_enemy(target)
		if bolt.empowered:
			shard.empower()


func _refract(bolt: Bolt) -> void:
	var count := int(bolt.modifiers.refractDirections)
	var damage := bolt.hit_damage * float(bolt.modifiers.refractDamageRatio)
	var center := _objective.lamp.position
	_owner.show_combat_ring(center, 0.8, Color("#ffd166"), 0.28, Lang.t("圣光折射"), &"refraction")
	for index in count:
		var direction := bolt._direction.rotated(Vector3.UP, TAU * index / count)
		var fragment := spawn_bolt(bolt.rule, bolt.modifiers, damage, center + SHOT_HEIGHT, direction, false, false)
		fragment.empower()
		if mine_lab != null and (mine_lab.campaign or bolt.rule.id == Config.ICE):
			mine_lab.track(fragment, center)


func _chain(rule: Dictionary, damage: float, target: Chaser, extra_jumps: int) -> void:
	var used: Dictionary[int, bool] = {}
	var point := _origin
	var empowered := false
	var bonus_left := 4 if skills.owned.has(&"volt_relay") else 0
	var remaining := extra_jumps + 1
	var radius := float(rule.chainRadius) + (2.0 if skills.owned.has(&"book_arc") else 0.0)
	var relay_available := (_hero_id == Heroes.THUNDERCALLER
		and StringName(rule.id) == Config.VOLT and not _objective.carrying)
	while target != null and remaining > 0:
		if bonus_left > 0 and target.status.shock_ticks > 0:
			bonus_left -= 1
			remaining += 1
		var next_point := target.position
		if not empowered and _objective.intersects(point, next_point, _objective.field_radius):
			empowered = true
			remaining += int(rule.lanternBuff.bonusChainCount)
		var critical := empowered and _rng.randf() < float(rule.lanternBuff.bonusCritChance)
		var amount := damage * float(rule.lanternBuff.critMultiplier) if critical else damage
		var arc_color := Color("#c297ff") if _hero_id == Heroes.THUNDERCALLER else Color("#8ac7fc")
		_owner.show_lightning(point, next_point, Color("#ffd166") if empowered else arc_color)
		_apply_spell(rule, target, amount, empowered, critical, _progress.modifiers, point)
		used[target.entity_id] = true
		point = next_point
		remaining -= 1
		if remaining == 0:
			break
		target = _nearest(point, radius, used, Vector2.ZERO, true)
		if target == null and relay_available:
			var lamp := _objective.lamp.position
			var through_lamp := Vector2(lamp.x - point.x, lamp.z - point.z)
			if through_lamp.length_squared() <= radius * radius:
				target = _nearest(lamp, radius, used, through_lamp, true)
				if target != null:
					_owner.show_lightning(point, lamp, RELAY_COLOR)
					_owner.show_combat_ring(lamp, 0.65, RELAY_COLOR, 0.32, Lang.t("灯芯中继"))
					# The lamp changes the next segment's origin and doesn't count as a hit.
					point = lamp
					relay_available = false
	if rule.id == Config.VOLT and not _simple_mode and not used.is_empty():
		skills.longest_chain = maxi(skills.longest_chain, used.size())
		var pulse: Dictionary = rule.pulse
		if pulse_ticks == 0 and (not skills.owned.has(&"volt_pulse") or _next_pulse <= 0):
			_next_pulse = _pulse_interval(pulse)
		pulse_ticks = _ticks(float(pulse.duration))
		_pulse_boosted = empowered
		_pulse_damage = maxi(1, roundi(float(pulse.damage) * damage / float(rule.baseDamage)))


func _pulse_interval(pulse: Dictionary) -> int:
	return maxi(1, roundi(float(pulse.interval) * pulse_period * Engine.physics_ticks_per_second))


func shorten_pulse() -> void:
	if _next_pulse > 0:
		_next_pulse = mini(_next_pulse, _pulse_interval(Config.spell(Config.VOLT).pulse))


func _advance_pulse() -> void:
	pulse_ticks -= 1
	_next_pulse -= 1
	if _next_pulse > 0:
		return
	var rule := Config.spell(Config.VOLT)
	var pulse: Dictionary = rule.pulse
	_next_pulse = _pulse_interval(pulse)
	var radius := float(pulse.radius) + (1.0 if skills.owned.has(&"volt_field") else 0.0)
	var limit := int(pulse.targets) + (2 if skills.owned.has(&"volt_pulse") else 0)
	if _pulse_boosted:
		radius += float(rule.lanternBuff.bonusPulseRadius)
		limit += int(rule.lanternBuff.bonusPulseTargets)
	radius *= pulse_range
	var used: Dictionary[int, bool] = {}
	var tint := Color("#afa2ff") if _pulse_boosted else Color("#59dfff")
	for index in limit:
		var target := _nearest(_origin, radius, used, Vector2.ZERO, true)
		if target == null:
			break
		if index == 0:
			if first_pulse_tick < 0:
				first_pulse_tick = _combat_ticks
			_owner.show_combat_ring(_origin, radius, tint, 0.28, "", &"volt_pulse")
		used[target.entity_id] = true
		_owner.show_lightning(_origin, target.position, tint)
		# Secondary hits can kill and drop XP, but never apply an aura or start a chain.
		if skills.owned.has(&"volt_mark"):
			target.status.shock_ticks = _ticks(5.0)
		_owner._resolve_hit(target, _pulse_damage + (3 if skills.owned.has(&"volt_pulse") else 0), true)


func _apply_spell(rule: Dictionary, enemy: Chaser, amount: float, empowered: bool, critical: bool,
		mods: Dictionary, source: Vector3) -> void:
	if enemy.health <= 0:
		return
	if rule.id == Config.VOLT and skills.owned.has(&"volt_shock"):
		if enemy.status.shock_ticks > 0:
			amount += 4
			if skills.owned.has(&"volt_discharge"):
				amount += 12
		enemy.status.shock_ticks = _ticks(5.0 if skills.owned.has(&"volt_mark") else 3.0)
	elif rule.id == Config.ICE:
		amount += skills.needle_hit(enemy)
	elif rule.id == Config.WIND:
		skills.pull(self, enemy.position)
	var reaction := enemy.status.apply_element(StringName(rule.element), _ticks(float(rule.statusDuration)))
	# Ignite before resolving lethal damage so a finishing fire bolt also leaves embers.
	if rule.id == Config.FIRE and not _simple_mode and (not _progress.fire_growth or _progress.upgrade_stacks.has(Config.FireTree.ROOT)):
		var fire: Dictionary = rule.lanternBuff if empowered else rule
		var owned := _progress.upgrade_stacks
		var deep := owned.has(Config.FireTree.DEEP)
		var power := 1.4 if owned.has(Config.FireTree.SCORCH) else 1.0
		skills.count_ignite(enemy)
		var extra := 2.0 if owned.has(&"book_flare") else 0.0
		enemy.status.ignite(_ticks(float(fire.burnDuration) + float(deep) + extra), _ticks(float(rule.burnInterval)),
			float(fire.burnDamagePerSec) * float(rule.burnInterval) * power, 0, deep, owned.has(Config.FireTree.MELT))
	_owner._resolve_hit(enemy, maxi(1, roundi(amount)), true, critical)
	if enemy.health > 0:
		if fuse != null:
			fuse.register_hit(enemy, rule.id)
		match rule.element:
			"ICE":
				if wake != null:
					wake.register_hit(enemy, rule.id)
				if wake == null or enemy.config_id != Config.GATEKEEPER:
					var slow := float(rule.lanternBuff.slowPercentOverride) if empowered else float(rule.slowPercent)
					if skills.owned.has(&"ice_chill"):
						slow += 0.15
					enemy.status.chill(_ticks(float(rule.slowDuration)), 1.0 - slow)
			"WIND":
				var pursuit := enemy.config_id in [Config.CHASER, Config.HEAVY]
				var force := 5.5 if _progress.trees_enabled and pursuit else float(rule.knockbackForce)
				enemy.push_away_from(source, force)
		enemy.update_status_marks()
	if not reaction.is_empty():
		_trigger_reaction(reaction, enemy.position, amount, mods)


func _trigger_reaction(rule: Dictionary, point: Vector3, triggering_damage: float, mods: Dictionary) -> void:
	var amount := triggering_damage * float(rule.damageMultiplier) * (1.0 + float(mods.get("reactionDamageBonus", 0.0)))
	var radius := float(rule.radius) * (1.0 + float(mods.get("reactionRadiusBonus", 0.0)))
	var effects: Dictionary = rule.effects
	var id := StringName(rule.id)
	_owner.record_reaction(id, Lang.t(rule.name), point, radius, float(rule.get("duration", 0.8)))
	var reduction := float(_progress.modifiers.get("cooldownReduceOnReaction", 0.0))
	if reduction > 0.0:
		for spell in cooldowns:
			cooldowns[spell] = maxf(0.0, cooldowns[spell] - reduction)
	match id:
		&"react_tornado":
			_zones.append({"point": point, "radius": radius, "damage": amount, "time": float(rule.duration),
				"next": float(rule.tickInterval), "interval": float(rule.tickInterval), "pull": float(effects.pullForce)})
		&"react_storm":
			_strike_storm(point, radius, amount, int(effects.lightningStrikes), bool(effects.prioritizeHighestHp))
		_:
			for enemy: Chaser in _nearby(point, radius):
				_owner._resolve_hit(enemy, maxi(1, roundi(amount)))
				if enemy.health > 0:
					_apply_reaction_control(enemy, point, effects)


func _apply_reaction_control(enemy: Chaser, point: Vector3, effects: Dictionary) -> void:
	enemy.push_away_from(point, float(effects.get("knockbackForce", 0.0)))
	if effects.has("blindDuration"):
		enemy.status.blind_ticks = maxi(enemy.status.blind_ticks, _ticks(float(effects.blindDuration)))
	if effects.has("stunDuration"):
		enemy.status.stun_ticks = maxi(enemy.status.stun_ticks, _ticks(float(effects.stunDuration)))
	if effects.has("blindDuration") or effects.get("interruptCharge", false):
		enemy.interrupt_attack()
	if effects.has("vulnerableBonus"):
		enemy.status.vulnerable_ticks = _ticks(float(effects.vulnerableDuration))
		enemy.status.vulnerable_bonus = float(effects.vulnerableBonus)
	if effects.has("slowPercent"):
		enemy.status.chill(_ticks(float(effects.slowDuration)), 1.0 - float(effects.slowPercent))


func _strike_storm(point: Vector3, radius: float, damage: float, count: int, highest_hp: bool) -> void:
	var remaining := _nearby(point, radius)
	for index in count:
		if remaining.is_empty():
			remaining = _nearby(point, radius)
		if remaining.is_empty():
			break
		if highest_hp:
			remaining.sort_custom(func(a: Chaser, b: Chaser) -> bool:
				return a.entity_id < b.entity_id if a.health == b.health else a.health > b.health)
		var selection := 0 if highest_hp else _rng.randi_range(0, remaining.size() - 1)
		var target := remaining.pop_at(selection) as Chaser
		_owner.show_lightning(point, target.position, Color("#b4d0ff"))
		_owner._resolve_hit(target, maxi(1, roundi(damage)))


func _ember_field(point: Vector3, radius: float) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless":
		return null
	var field := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.0
	var material := ShaderMaterial.new()
	material.shader = EmberShader
	plane.material = material
	field.mesh = plane
	field.position = Vector3(point.x, 0.045, point.z)
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_owner.add_child(field)
	return field


func _advance_zones(delta: float) -> void:
	for index in range(_zones.size() - 1, -1, -1):
		var zone := _zones[index]
		zone.time -= delta
		zone.next -= delta
		if zone.has("field"):
			if is_instance_valid(zone.field):
				zone.field.mesh.material.set_shader_parameter("age", 2.0 - float(zone.time))
			if zone.next > 0.000001:
				continue
		var nearby := _nearby(zone.point, zone.radius)
		if zone.pull > 0.0:
			for enemy: Chaser in nearby:
				if enemy.damage_source != &"gatekeeper":
					enemy.status.pull_velocity += _ground_direction(enemy.position, zone.point) * float(zone.pull)
		if zone.next <= 0.000001:
			zone.next += zone.interval
			for enemy: Chaser in nearby:
				_owner._resolve_hit(enemy, maxi(1, roundi(float(zone.damage))))
		if zone.time <= 0.000001:
			if is_instance_valid(zone.get("field")):
				zone.field.queue_free()
			_zones.remove_at(index)


func recall(point: Vector3, enemies: Array[Node]) -> void:
	if fuse != null:
		fuse.recall(point)
	var mods := _progress.modifiers
	if not bool(mods.get("enableRecallNova", false)):
		return
	_enemies = enemies
	var radius := float(mods.novaRadius)
	_owner.show_combat_ring(point, radius, Color("#ffdf82"), 0.35, Lang.t("紧急撤离"))
	_owner.shake_requested.emit()
	for enemy: Chaser in _nearby(point, radius):
		enemy.push_away_from(point, float(mods.novaKnockback))
		enemy.status.chill(_ticks(float(mods.novaSlowDuration)), 1.0 - RECALL_SLOW)


func _nearest(origin: Vector3, radius: float, used: Dictionary, forward: Vector2,
		respect_cover: bool) -> Chaser:
	var best: Chaser
	var nearest := radius * radius
	var one_side := not forward.is_zero_approx()
	for enemy: Chaser in _enemies:
		if enemy.health <= 0 or used.has(enemy.entity_id) or enemy.is_queued_for_deletion():
			continue
		var offset := Vector2(enemy.position.x - origin.x, enemy.position.z - origin.z)
		var distance := offset.length_squared()
		if distance > nearest or (one_side and offset.dot(forward) <= 0.0):
			continue
		if respect_cover and (enemy.blocks_spell_from(origin) or (fuse != null and not fuse.visible_from(origin, enemy.position))):
			continue
		if best == null or distance < nearest or enemy.entity_id < best.entity_id:
			best = enemy
			nearest = distance
	return best


func _nearby(point: Vector3, radius: float) -> Array[Chaser]:
	var result: Array[Chaser] = []
	var radius_squared := radius * radius
	if not _ground_points.is_empty():
		var center := Vector2(point.x, point.z)
		for index in _ground_points.size():
			if center.distance_squared_to(_ground_points[index]) > radius_squared:
				continue
			var enemy := _enemies[index] as Chaser
			if enemy.health > 0 and not enemy.blocks_spell_from(point):
				result.append(enemy)
		return result
	for enemy: Chaser in _enemies:
		if (enemy.health > 0 and _ground_distance(point, enemy.position) <= radius_squared
				and not enemy.blocks_spell_from(point)):
			result.append(enemy)
	return result


func _ground_direction(from: Vector3, to: Vector3) -> Vector3:
	return Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()


func _ground_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length_squared()


func _ticks(duration: float) -> int:
	return ceili(duration * Engine.physics_ticks_per_second)
