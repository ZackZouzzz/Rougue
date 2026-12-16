extends RefCounted
## One encounter at a time. All clocks are combat ticks, including the second strike.
const Lang = preload("res://game/ui/language.gd")
const Config = preload("res://game/content/combat_config.gd")
const Heroes = preload("res://game/content/hero_catalog.gd")
const ELITE := "elite"
const MASTERY := "mastery"
const ENDLESS := "endless"
const MODES := [ELITE, MASTERY, ENDLESS]
const TITLES := {ELITE: "精英挑战", MASTERY: "英雄专精", ENDLESS: "无尽守夜"}
const DIFFICULTY := {ELITE: Config.NORMAL, MASTERY: Config.HARD, ENDLESS: Config.NIGHTMARE}
const STARTERS := {
	Heroes.LAMPLIGHTER: [&"fire_ignite", &"fire_embers"],
	Heroes.NIGHTWATCH: [&"ice_chill", &"ice_pierce"],
	Heroes.THUNDERCALLER: [&"volt_shock", &"volt_jumps"],
}
const PACKS := ["重甲追兵", "追兵与冲锋", "重甲与投射", "追兵与灯蛾", "冲锋与投射", "重甲与灯蛾"]
const TRAITS := ["重甲", "双响", "裂壳", "引路"]
const TIPS := ["绕行避开重甲", "双响 · 离开两次落点", "裂壳 · 锁向后绕背", "引路 · 避开纵队"]
const RADIUS := 1.65
const CAMP_HEAL := 20
const HINTS := {
	Heroes.LAMPLIGHTER: "提灯绕行，引追兵踩进余烬火圈",
	Heroes.NIGHTWATCH: "穿过灯阵加速，拉直怪群让霜针贯穿",
	Heroes.THUNDERCALLER: "先放灯，让灯芯中继连接散开的怪群",
}
signal checkpoint
var mode: String
var wave := 1
var cleared := 0
var waiting := false
var pending: Array[StringName] = []
var next_tick := 0
var total := 0
var elite: Node3D
var _attack_tick := 0
var _strike := 0
var _point := Vector3.ZERO
var _warning: MeshInstance3D
var _began := 0
var _trail: Array[Vector3] = []
var followers := {}
var _cap := 0


static func starter_name(hero: StringName) -> String:
	var pair: Array = STARTERS[hero]
	return Lang.t(Config.upgrade(pair[0]).name) + " + " + Lang.t(Config.upgrade(pair[1]).name)


static func pack(number: int) -> int:
	return floori(float(number - 1) / 3) % PACKS.size()


func trait_index() -> int:
	if wave == 1:
		return 0
	return 1 + (wave - 2) % 3


func configure(run) -> void:
	mode = run.setup.watch_mode
	run.time_limit_seconds = 0
	run._director.enabled = false
	_cap = int(Config.difficulty(run.setup.difficulty_id).fullCap)
	for station in run.objective.stations:
		station.locked = true
		station.hide()
	_prepare(run)


func _prepare(run) -> void:
	wave = cleared + 1
	elite = null
	_trail.clear()
	_strike = 0
	next_tick = run.elapsed_ticks + Engine.physics_ticks_per_second * 2
	total = mini(_cap, 6 + wave * 2)
	var group := pack(wave)
	pending.assign([Config.ELITE])
	if group in [1, 4]:
		pending.append(Config.CHARGER)
	if group in [2, 4]:
		pending.append(Config.SHOOTER)
	if group in [3, 5]:
		pending.append(Config.BOMBER)
	while pending.size() < total:
		var heavy := group in [0, 2, 5] and pending.size() % 5 == 0
		pending.append(Config.HEAVY if heavy else Config.CHASER)


func _spawn(run) -> void:
	var director = run._director
	var count := mini(4 + wave / 3, pending.size())
	for i in count:
		if director.get_child_count() >= _cap:
			break
		var point: Vector3 = director._find_spawn_position(run._player.position, false)
		if not point.is_finite():
			break
		var enemy = director.add_enemy(pending.pop_front(), point)
		var scale_hp := 1.0 + 0.08 * (wave - 1)
		if enemy.config_id == Config.ELITE:
			elite = enemy
			run.mark_elite(elite, "◆ " + Lang.t(TRAITS[trait_index()]))
			_attack_tick = run.elapsed_ticks + Engine.physics_ticks_per_second * 2
			if trait_index() == 2:
				enemy.shell_target = run._player
			if trait_index() in [1, 2]:
				_add_warning()
		enemy.max_health = roundi(enemy.max_health * scale_hp)
		enemy.health = enemy.max_health
	next_tick = run.elapsed_ticks + Engine.physics_ticks_per_second


func _add_warning() -> void:
	# Parent to the elite for automatic cancellation on death. The target stays in world space.
	_warning = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	var material := ShaderMaterial.new()
	var shell := trait_index() == 2
	material.shader = preload("res://game/world/shell_warning.gdshader") if shell else preload("res://game/world/circle_warning.gdshader")
	plane.material = material
	plane.size = Vector2.ONE * (2.25 if shell else RADIUS * 2)
	_warning.mesh = plane
	_warning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_warning.top_level = true
	_warning.hide()
	elite.add_child(_warning)


func _double_strike(run) -> void:
	if run.elapsed_ticks < _attack_tick:
		if _strike > 0:
			var progress := float(run.elapsed_ticks - _began) / (_attack_tick - _began)
			_warning.mesh.material.set_shader_parameter("fuse_progress", progress)
		return
	var hz := Engine.physics_ticks_per_second
	if _strike > 0:
		if _point.distance_squared_to(run._player.position) <= RADIUS * RADIUS:
			run._damage_actor(run._player, 16 if _strike == 1 else 8, &"elite")
		run.combat.show_combat_ring(_point, RADIUS, Color("#ff553c"), 0.22)
	if _strike == 2:
		_warning.hide()
		_attack_tick = run.elapsed_ticks + hz * 4
		_strike = 0
		return
	_strike += 1
	_began = run.elapsed_ticks
	_point = run._player.position
	_attack_tick = _began + (ceili(hz * 1.2) if _strike == 1 else hz)
	_warning.position = _point + Vector3.UP * 0.07
	_warning.mesh.material.set_shader_parameter("fuse_progress", 0.0)
	_warning.show()
	run.combat.show_combat_ring(_point, 0.6, Color("#ffce68"), 0.25, Lang.t("双响" if _strike == 1 else "再响"))


func _guide(run) -> void:
	if _trail.is_empty() or elite.position.distance_squared_to(_trail[0]) > 0.12:
		_trail.push_front(elite.position)
		if _trail.size() > 16:
			_trail.pop_back()
	var slot := 1
	for enemy in run._director.get_children():
		if enemy.config_id == Config.CHASER and slot < _trail.size():
			followers[enemy.entity_id] = _trail[slot]
			slot += 3


func advance(run) -> void:
	followers.clear()
	if not pending.is_empty() and run.elapsed_ticks >= next_tick:
		_spawn(run)
	if is_instance_valid(elite) and not elite.is_queued_for_deletion():
		match trait_index():
			1:
				_double_strike(run)
			2:
				# Lock facing briefly so a circling player can actually reach the weak side.
				if run.elapsed_ticks >= _attack_tick:
					elite.shell_front = elite.position.direction_to(run._player.position)
					_attack_tick = run.elapsed_ticks + 2 * Engine.physics_ticks_per_second
					_warning.rotation.y = atan2(elite.shell_front.x, elite.shell_front.z)
					_warning.show()
				_warning.position = elite.position + Vector3.UP * 0.07
			3:
				_guide(run)


func after_combat(run) -> void:
	if not pending.is_empty() or run.enemy_count() != 0:
		return
	cleared = wave
	if mode != ENDLESS and wave == 3:
		run._finish(run.Outcome.WON)
		return
	# Pull in stragglers between waves. Finish every pending upgrade before camp opens.
	run.progression.collect_near(run._player.position, run._arena.half_size.length() * 2.1)
	if run.next_upgrade_round():
		run.upgrade_offered.emit()
		return
	if wave % 3 == 0:
		waiting = true
		checkpoint.emit()
	else:
		_prepare(run)


func camp_recovery(life) -> int:
	return clampi(life.max_health - life.current_health, 0, CAMP_HEAL)


func decide(run, extract: bool) -> void:
	if not waiting or run.outcome != run.Outcome.ACTIVE:
		return
	waiting = false
	if extract:
		run._finish(run.Outcome.WON)
	else:
		run.health.restore_health(camp_recovery(run.health))
		_prepare(run)
