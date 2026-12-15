extends RefCounted

const Lang = preload("res://game/ui/language.gd")
## Only the host advances combat. Replicas consume a frozen description of the current warning.

const Config = preload("res://game/content/combat_config.gd")
const Boss = preload("res://game/world/city_boss.gd")
const REST := -1
const BELL := 0
const BEAM := 1
const ARMOR := 2
const RECRUITS := 3
const SWEEP := 4
const MARK := 5
const GAP_COS := 0.78
const WAVE_WIDTH := 0.29
const BEAM_WIDTH := 0.50
const REACH := 9.0

var action := REST
var incoming := REST
var origin := Vector3.ZERO
var direction := Vector3.RIGHT
var beam_length := 30.0
var elapsed := 0
var warning := 0
var duration := 0
var spark := Vector3.ZERO
var interrupted := false
var _spark_until := 0
var _taken := {}
var _hit := {}
var _rest := 0
var _step := 0
var _started := false
var _second_wave := 0
var _strength := 1.0
var _smith: Node3D
var smith_position := Vector3.INF


func _ticks(seconds: float) -> int:
	return roundi(seconds * Engine.physics_ticks_per_second)


func progress() -> float:
	return minf(1.0, float(elapsed) / maxi(1, warning))


func radius() -> float:
	match action:
		BELL: return REACH * maxf(0.0, float(elapsed - warning) / maxi(1, duration))
		MARK: return 1.42
		SWEEP: return 3.3
		BEAM: return BEAM_WIDTH
		_: return 0.0


func begin_district(run: Node, index: int, point: Vector3) -> void:
	_strength = float(Config.difficulty(run.setup.difficulty_id).enemyDamageMultiplier)
	match index:
		BELL, BEAM:
			_begin(run, index, point, point)
		ARMOR:
			if not run.simple_mode:
				_smith = run._director.add_chaser(point + Vector3.FORWARD * 1.8)
				var brute = run._director.add_enemy(Config.ELITE, point + Vector3.RIGHT * 2.5)
				brute.armor_source = _smith
		RECRUITS:
			run._director.add_chaser(point + Vector3.BACK * 2.8)
			_second_wave = _ticks(3.5)


func _begin(run: Node, kind: int, source: Vector3, target: Vector3) -> void:
	action = kind
	origin = source
	direction = source.direction_to(target)
	if direction.is_zero_approx():
		direction = source.direction_to(Vector3.ZERO) if source != Vector3.ZERO else Vector3.RIGHT
	elapsed = 0
	_hit.clear()
	interrupted = false
	warning = _ticks(1.6 if run.simple_mode else 1.2)
	duration = _ticks(0.24)
	match action:
		BELL:
			warning = _ticks(2.1)
			duration = _ticks(2.6)
			direction = direction.rotated(Vector3.UP, 0.56)
		BEAM:
			origin = Vector3(10.0, 0, -6.45)
			# The street barricade only blocks the introductory shot, not throne support.
			beam_length = 30.0 if run.boss_spawned else origin.distance_to(target) + 0.9
			direction = origin.direction_to(target)
			if direction.is_zero_approx():
				direction = origin.direction_to(Vector3.ZERO)
		ARMOR:
			duration = _ticks(4.0)
		RECRUITS:
			origin = run.objective.stations[RECRUITS].position
		MARK:
			origin = target


func advance(run: Node, supports: Array[int]) -> void:
	smith_position = _smith.position if is_instance_valid(_smith) else Vector3.INF
	if not run.boss_spawned:
		if _second_wave > 0:
			_second_wave -= 1
			if _second_wave == 0:
				run._director.add_chaser(run.objective.stations[RECRUITS].position + Vector3.RIGHT * 3.2)
		if action != REST:
			_advance_action(run, null)
		return
	if not is_instance_valid(run.boss) or run.boss.health <= 0:
		return
	var boss := run.boss as Boss
	if not _started:
		_started = true
		action = REST
		_rest = _ticks(0.7)
		_second_wave = 0
	_collect_spark(run)
	if action == REST:
		_rest -= 1
		if _rest <= 0:
			var target: Node3D = run._player if run.party == null else run.party.nearest_living(boss.position)
			if target == null:
				return
			var sequence := [SWEEP, supports[0], MARK, supports[1]]
			_begin(run, sequence[_step], boss.position, target.position)
			_step = (_step + 1) % 4
	incoming = REST
	if boss.enraged:
		incoming = supports[0] if _step in [0, 1] else supports[1]
	boss.casting = action != REST and action != ARMOR
	if action != REST:
		_advance_action(run, boss)
	_display_cast(boss)


func _display_cast(boss: Boss) -> void:
	var lift := 0.0 if action == REST or interrupted else smoothstep(0.0, 0.8, progress())
	var sweep := 0.0
	if action == SWEEP:
		sweep = lerpf(-0.75, 0.95, smoothstep(0.68, 1.0, progress()))
	boss.rig.city_pose(lift, sweep, direction if action == BELL else Vector3.ZERO)


func _advance_action(run: Node, boss: Boss) -> void:
	elapsed += 1
	if elapsed == warning:
		match action:
			ARMOR: boss.armored = true
			RECRUITS:
				var count := 2 if run.simple_mode else 4
				for i in count:
					var offset := Vector3(1.3 + 0.6 * i, 0, 1.25)
					run._director.add_chaser(origin + offset)
			BEAM:
				if boss != null and _on_beam(boss.position, BEAM_WIDTH + 0.38):
					interrupted = true
					boss.status.stun_ticks = maxi(boss.status.stun_ticks, _ticks(1.5))
					run.combat.show_combat_ring(boss.position, 0.92, Color("#78e8fc"), 0.5, Lang.t("射线打断"))
	if (elapsed == warning or (action == BELL and elapsed > warning)) and action not in [ARMOR, RECRUITS]:
		_hit_players(run)
	if elapsed >= warning + duration:
		if action == ARMOR:
			boss.armored = false
			spark = boss.position
			_taken.clear()
			_spark_until = _ticks(9.0)
		_rest = _ticks(1.6 if interrupted else 0.85)
		action = REST


func _on_beam(point: Vector3, width: float) -> bool:
	var along := (point - origin).dot(direction)
	return along >= 0.0 and along <= beam_length and point.distance_to(origin + direction * along) <= width


func _on_wave(point: Vector3) -> bool:
	var offset := point - origin
	return absf(offset.length() - radius()) <= WAVE_WIDTH and offset.normalized().dot(direction) < GAP_COS


func _hit_players(run: Node) -> void:
	var targets: Array = [run._player] if run.party == null else run.party.living_players()
	for actor: Node3D in targets:
		if _hit.has(actor.get_instance_id()):
			continue
		var offset := actor.position - origin
		var hit := false
		match action:
			BELL: hit = _on_wave(actor.position)
			BEAM: hit = _on_beam(actor.position, BEAM_WIDTH)
			MARK: hit = offset.length() <= radius()
			SWEEP: hit = offset.length() <= radius() and offset.normalized().dot(direction) >= 0.0
		if hit:
			_hit[actor.get_instance_id()] = true
			run._damage_actor(actor, roundi((10 if run.simple_mode else 16) * _strength), &"city")
	if action == BELL:
		for enemy in run._director.get_children():
			if enemy.config_id not in [Config.CHASER, Config.HEAVY] or _hit.has(enemy.get_instance_id()):
				continue
			if _on_wave(enemy.position):
				enemy.push_away_from(origin, 9.0)
				_hit[enemy.get_instance_id()] = true


func spark_visible(id: int) -> bool:
	return _spark_until > 0 and not _taken.has(id)


func _collect_spark(run: Node) -> void:
	if _spark_until <= 0:
		return
	if run.party == null:
		_try_heal(1, run._player, run.health)
	else:
		for id in run.party.members:
			var member = run.party.members[id]
			_try_heal(id, member.actor, member.health)
	_spark_until -= 1


func _try_heal(id: int, actor: Node3D, health: Node) -> void:
	if spark_visible(id) and health.current_health > 0 and health.current_health < health.max_health and actor.position.distance_to(spark) < 0.9:
		health.restore_health(6)
		_taken[id] = true


func snapshot(id: int) -> Array:
	return [action, incoming, origin, direction, elapsed, warning, duration, interrupted,
		spark, beam_length, smith_position, spark_visible(id)]


func sync(data: Array, boss: Node) -> void:
	action = data[0]
	incoming = data[1]
	origin = data[2]
	direction = data[3]
	elapsed = data[4]
	warning = data[5]
	duration = data[6]
	interrupted = data[7]
	spark = data[8]
	beam_length = data[9]
	smith_position = data[10]
	if is_instance_valid(boss):
		boss.armored = action == ARMOR and elapsed >= warning
		_display_cast(boss)
