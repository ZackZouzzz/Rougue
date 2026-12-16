extends Node
## Only the normal spawn budget can provide a hunt or a named elite.
const Lang = preload("res://game/ui/language.gd")
const Config = preload("res://game/content/combat_config.gd")
const Foe = preload("res://game/world/patrol_foe.gd")
const Chaser = preload("res://game/world/chaser.gd")
const Charger = preload("res://game/world/charger.gd")
const Shell = preload("res://game/world/vigil_shell.gd")
const TRAITS := ["裂壳", "引路", "双响"]
const TIPS := ["裂壳 · 锁向后绕背", "引路 · 横切追兵队列", "双响 · 连避两次红圈"]
const RADIUS := 1.15
var record := {"started":0, "won":0, "xp":0, "roles":[], "traits":[], "tasks":[]}
var routes := {}
var roster := ["crab","mirror","smith"]
var affixes := [0,1,2]
var elite: Chaser
var trait_id := -1
var target: Foe
var deadline := 0
const TASKS := ["限时击败", "灯圈内击败", "无伤击败"]
var second_task := 1
var task := 0
var _hits := 0
var _run: Node
var _rules: Dictionary
var _hz := Engine.physics_ticks_per_second
var _seen: Array[Foe] = []
var _next := 0
var _notice := ""
var _until := 0
var _shell: Shell
var _trail: Array[Vector3] = []
var _warning: MeshInstance3D
var _impact := Vector3.ZERO
var _strike := 0
var _due := 0
var _began := 0
var _closed := false


func configure(run: Node) -> void:
	_run = run
	_rules = run.encounter_rules.patrol
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run.run_seed, run.level_id, &"patrol_1"])
	for deck in [roster, affixes]:
		for i in range(deck.size()-1,0,-1):
			var other := rng.randi_range(0, i)
			var card: Variant = deck[i]
			deck[i] = deck[other]
			deck[other] = card
	second_task = rng.randi_range(1,2)
	_next = roundi(_rules.firstSeconds * _hz)
	run._director.batch_member.connect(_member)
	run.objective.recalled.connect(_recall)


func _member(actor: Chaser) -> void:
	if _closed or _run.boss_spawned or not _run._director.enabled:
		return
	var tick: int = _run.elapsed_ticks
	if actor.config_id == Config.ELITE:
		if not is_instance_valid(elite):
			_enchant(actor, tick)
		return
	if actor.config_id != Config.CHASER or record.started >= 2 or tick < _next or is_instance_valid(target):
		return
	var kind: String = roster[record.started]
	target = Foe.new()
	target.configure(actor, kind, _rules[kind])
	_seen.append(target)
	task = 0 if record.started == 0 else second_task
	_hits = _run.health.hits_taken
	record.tasks.append(task)
	record.roles.append(kind)
	record.started += 1
	deadline = tick + roundi(_rules.huntSeconds * _hz)
	_next = maxi(tick + 5 * _hz, roundi(_rules.secondSeconds * _hz))
	_until = 0


func _recall(_point: Vector3) -> void:
	for role in _seen:
		if is_instance_valid(role) and role.kind == "crab":
			role.release(_run.elapsed_ticks)


func claim(id: int) -> int:
	if not is_instance_valid(target) or id != target.host.entity_id or _run.elapsed_ticks >= deadline or _run.boss_spawned:
		return 0
	var succeeds: bool = (task == 0 or (task == 1 and _run.objective.contains(target.host.position))
		or (task == 2 and _run.health.hits_taken == _hits))
	target.unlink()
	target = null
	if not succeeds:
		_announce(Lang.t("目标在圈外 · 保留基础掉落" if task == 1 else "巡猎受伤 · 保留基础掉落"), 2)
		return 0
	record.won += 1
	var xp := _reward()
	record.xp += xp
	_announce(Lang.t("巡猎完成 · 掉落经验 +%d") % xp, 2)
	return xp


func _enchant(actor: Chaser, tick: int) -> void:
	elite = actor
	trait_id = affixes[record.traits.size() % affixes.size()]
	record.traits.append(trait_id)
	_run.mark_elite(actor, "◆ " + Lang.t(TRAITS[trait_id])).name = "PatrolTitle"
	_announce(Lang.t(TIPS[trait_id]), 3)
	_trail.clear()
	_strike = 0
	_due = tick + _hz
	if trait_id == 0:
		elite.shell_target = _run._player
		_shell = Shell.new()
		elite.add_child(_shell)
	elif trait_id == 2:
		_warning = MeshInstance3D.new()
		var plane := PlaneMesh.new()
		var material := ShaderMaterial.new()
		material.shader = preload("res://game/world/circle_warning.gdshader")
		plane.material = material
		plane.size = Vector2.ONE * RADIUS * 2.0
		_warning.mesh = plane
		_warning.top_level = true
		_warning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_warning.hide()
		elite.add_child(_warning)


func advance(enemies: Array[Node], tide_danger: bool) -> void:
	if _closed:
		return
	routes.clear()
	if _run.boss_spawned:
		_close()
		return
	var tick: int = _run.elapsed_ticks
	if is_instance_valid(target) and (tick >= deadline or (task == 2 and _run.health.hits_taken != _hits)):
		target = null
		_announce(Lang.t("巡猎结束 · 继续点灯" if tick >= deadline else "巡猎受伤 · 保留基础掉落"), 2)
	for role in _seen:
		if is_instance_valid(role) and role.host.health > 0:
			role.advance(_run, routes, enemies)
	if not is_instance_valid(elite) or elite.health <= 0:
		return
	match trait_id:
		0: _shell.advance(elite, tick)
		1: _guide(enemies)
		2: _double(enemies, tick, tide_danger)


func _guide(enemies: Array[Node]) -> void:
	if _trail.is_empty() or elite.position.distance_squared_to(_trail[0]) > 0.13:
		_trail.push_front(elite.position)
		if _trail.size() > 14:
			_trail.pop_back()
	var slot := 2
	for actor: Chaser in enemies:
		if slot >= _trail.size():
			break
		if actor.config_id != Config.CHASER or actor.health <= 0 or actor.has_node("PatrolFoe"):
			continue
		if actor.position.distance_squared_to(elite.position) > 25 or not Foe.clear_path(actor, _trail[slot]):
			continue
		routes[actor.entity_id] = _trail[slot]
		slot += 4


func _unsafe(enemies: Array[Node]) -> bool:
	if _run.city != null and _run.city.battle.action != -1:
		return true
	for actor: Chaser in enemies:
		if actor is Charger and actor.phase in [Charger.Phase.WARNING, Charger.Phase.CHARGING]:
			return true
		if actor.config_id == Config.BOMBER and actor.fuse_left > 0:
			return true
		if actor.config_id == Config.SHOOTER and actor._windup > 0.0:
			return true
	return false


func _double(enemies: Array[Node], tick: int, danger: bool) -> void:
	if _strike == 0 and tick < _due:
		return
	var player: Vector3 = _run._player.position
	var status := elite.status
	if danger or status.stun_ticks or status.freeze_ticks or status.blind_ticks or _unsafe(enemies):
		_cancel(tick + _hz)
		return
	if _strike > 0:
		if tick < _due:
			_warning.mesh.material.set_shader_parameter("fuse_progress", float(tick-_began)/(_due-_began))
			return
		if player.distance_squared_to(_impact) <= RADIUS*RADIUS and Foe.clear_path(elite, player):
			_run._damage_actor(_run._player, 12 if _strike == 1 else 6, &"elite")
		_run.combat.show_combat_ring(_impact, RADIUS, Color("#ff6944"), .22)
	if _strike == 2 or player.distance_squared_to(elite.position) > 12.25 or not Foe.clear_path(elite, player):
		_cancel(tick + (_hz * 5 if _strike else _hz / 4))
		return
	_strike += 1
	_began = tick
	_due = tick + ceili(_hz * (1.3 if _strike == 1 else 1.1))
	_impact = player
	_warning.position = player + Vector3.UP*.07
	_warning.mesh.material.set_shader_parameter("fuse_progress", 0.0)
	_warning.show()
	_announce(Lang.t("双响 · 离开红圈" if _strike == 1 else "再响 · 再次侧移"), 1)


func _cancel(next: int) -> void:
	_warning.hide()
	_strike = 0
	_due = next


func _close() -> void:
	_closed = true
	target = null
	for role in _seen:
		if is_instance_valid(role):
			role.unlink()
			role.host.shell_front = Vector3.ZERO
			role.host.shell_target = null
			role.host.damage_source = &"chaser"
			role.queue_free()
	if is_instance_valid(elite):
		elite.shell_front = Vector3.ZERO
		elite.shell_target = null
		for node in [_warning, _shell, elite.get_node_or_null("PatrolTitle")]:
			if is_instance_valid(node):
				node.hide()


func _announce(text: String, seconds: int) -> void:
	_notice = text
	_until = _run.elapsed_ticks + seconds * _hz


func banner() -> String:
	if _closed:
		return ""
	if _run.elapsed_ticks < _until:
		return _notice
	if is_instance_valid(target):
		var remaining := ceili(float(deadline-_run.elapsed_ticks)/_hz)
		return Lang.t("巡猎 · %s  %d秒") % [Lang.t(Foe.NAMES[target.kind]), remaining] + "\n" + Lang.t(TASKS[task]) + Lang.t("   +%d 经验") % _reward()
	return ""


func _reward() -> int:
	return int(_rules.bonusXp if task == 0 else _rules.challengeXp)


func pause_text() -> String:
	if _closed:
		return ""
	var lines := ""
	if is_instance_valid(target):
		lines += "\n" + Lang.t("巡猎 · %s · %s · 额外掉落 %d 经验") % [Lang.t(Foe.NAMES[target.kind]), Lang.t(TASKS[task]), _reward()]
		lines += "\n" + Lang.t(Foe.TIPS[target.kind])
	if is_instance_valid(elite):
		lines += "\n" + Lang.t(TIPS[trait_id])
	return lines
