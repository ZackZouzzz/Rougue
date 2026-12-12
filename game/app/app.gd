extends Node

const RUN_SCENE: PackedScene = preload("res://game/run/run.tscn")
const FULL_RUN_SCENE: PackedScene = preload("res://game/run/full_run.tscn")
const Run = preload("res://game/run/run.gd")
const Progression = preload("res://game/progression/run_progression.gd")
const FIRE_DEFINITION = preload("res://game/content/fire_bolt.tres")
const FROST_DEFINITION = preload("res://game/content/frost_nova.tres")
const NEEDLE_DEFINITION = preload("res://game/content/frost_needle.tres")
const TouchControls = preload("res://game/app/touch_controls.gd")
const PlayerProfile = preload("res://game/progression/player_profile.gd")
const LanSession = preload("res://game/app/lan_session.gd")

enum View { MENU, PLAYING, PAUSED, RESULTS, UPGRADING }

@onready var run_container: Node3D = $RunContainer
@onready var main_menu: Control = $UI/MainMenu
@onready var start_button: Button = $UI/MainMenu/Center/Actions/Start
@onready var practice_button: Button = $UI/MainMenu/Center/Actions/Practice
@onready var full_button: Button = $UI/MainMenu/Center/Actions/FullLevel
@onready var starting_spell_menu: OptionButton = $UI/MainMenu/Center/Actions/StartingSpell
@onready var run_hud: Control = $UI/RunHUD
@onready var return_button: Button = $UI/RunHUD/Margin/Row/ReturnToMenu
@onready var health_bar: ProgressBar = $UI/RunHUD/Margin/Row/Health/Bar
@onready var health_label: Label = $UI/RunHUD/Margin/Row/Health/Status
@onready var defeated_label: Label = $UI/RunHUD/Margin/Row/Defeated
@onready var pause_button: Button = $UI/RunHUD/Margin/Row/Pause
@onready var debug_info: Label = $UI/RunHUD/DebugInfo
@onready var overlay: Control = $UI/RunOverlay
@onready var overlay_title: Label = $UI/RunOverlay/Center/Panel/Actions/Title
@onready var overlay_summary: Label = $UI/RunOverlay/Center/Panel/Actions/Summary
@onready var resume_button: Button = $UI/RunOverlay/Center/Panel/Actions/Resume
@onready var restart_button: Button = $UI/RunOverlay/Center/Panel/Actions/Restart
@onready var overlay_return: Button = $UI/RunOverlay/Center/Panel/Actions/ReturnToMenu
@onready var xp_label: Label = $UI/RunHUD/Margin/Row/Experience/Status
@onready var xp_bar: ProgressBar = $UI/RunHUD/Margin/Row/Experience/Bar
@onready var upgrade_overlay: Control = $UI/UpgradeOverlay
@onready var upgrade_title: Label = $UI/UpgradeOverlay/Center/Panel/Cards/Title
@onready var spells_label: Label = $UI/RunHUD/Spells
@onready var objective_label: Label = $UI/RunHUD/Objective/Status
@onready var objective_bar: ProgressBar = $UI/RunHUD/Objective/Charge
@onready var objective_hint: Label = $UI/RunHUD/Objective/Hint
@onready var station_report: Label = $UI/RunHUD/Objective/Stations
@onready var boss_hud: Control = $UI/RunHUD/Boss
@onready var boss_label: Label = $UI/RunHUD/Boss/Status
@onready var boss_bar: ProgressBar = $UI/RunHUD/Boss/Bar
@onready var touch_controls: TouchControls = $UI/RunHUD/TouchControls
@onready var upgrade_cards: Array[Button] = [
	$UI/UpgradeOverlay/Center/Panel/Cards/Option1,
	$UI/UpgradeOverlay/Center/Panel/Cards/Option2,
	$UI/UpgradeOverlay/Center/Panel/Cards/Option3,
]

var active_run: Run
var _view := View.MENU
var _shown_offer := 0
var _use_touch := OS.has_feature("android")
var profile_path := PlayerProfile.DEFAULT_PATH
var _profile: PlayerProfile
var lan: LanSession


func _ready() -> void:
	_profile = PlayerProfile.new(profile_path)
	starting_spell_menu.add_item("初始法术 · 火矢", 0)
	starting_spell_menu.add_item("初始法术 · 寒环", 1)
	starting_spell_menu.visible = _profile.frost_unlocked
	start_button.pressed.connect(_start_run)
	practice_button.pressed.connect(_start_run.bind(true))
	full_button.pressed.connect(_start_run.bind(false, true))
	return_button.pressed.connect(_return_to_menu)
	pause_button.pressed.connect(_set_view.bind(View.PAUSED))
	resume_button.pressed.connect(_resume)
	restart_button.pressed.connect(_restart_run)
	overlay_return.pressed.connect(_return_to_menu)
	touch_controls.movement_changed.connect(_set_touch_movement)
	touch_controls.lamp_pressed.connect(_toggle_lamp)
	if _use_touch:
		$UI/RunHUD/Margin/Row/ControlsHint.hide()
		pause_button.text = "暂停"
		spells_label.anchor_left = 0.5
		spells_label.anchor_right = 0.5
		spells_label.offset_left = -176.0
		spells_label.offset_right = 176.0
		spells_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for index in upgrade_cards.size():
		upgrade_cards[index].pressed.connect(_choose_upgrade.bind(index))
	_set_view(View.MENU)
	lan = LanSession.new()
	lan.name = "LanSession"
	lan.app = self
	add_child(lan)


func _process(_delta: float) -> void:
	if active_run != null and run_hud.visible:
		_update_objective()
	if debug_info.is_visible_in_tree() and active_run != null:
		var enemies := active_run.enemy_count()
		var bolts := active_run.combat.bolts.get_child_count() + active_run.combat.hostile_bolts.get_child_count()
		debug_info.text = "种子 %d  ·  存活敌人 %d  ·  战斗实体 %d" % [
			active_run.run_seed, enemies, 1 + enemies + bolts]


func _input(event: InputEvent) -> void:
	if (_view == View.UPGRADING and event is InputEventMouseButton
			and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.double_click):
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if active_run == null:
		return
	if not lan.guest and event.is_action_pressed(&"pause") and _view in [View.PLAYING, View.PAUSED, View.UPGRADING]:
		get_viewport().set_input_as_handled()
		if _view == View.PAUSED:
			_resume()
		else:
			_set_view(View.PAUSED)
	elif event is InputEventKey and event.physical_keycode == KEY_F3 and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		debug_info.visible = not debug_info.visible
	elif _view == View.PLAYING and event.is_action_pressed(&"interact"):
		get_viewport().set_input_as_handled()
		_toggle_lamp()


func _set_touch_movement(direction: Vector2) -> void:
	if active_run != null:
		active_run.touch_movement = direction


func _toggle_lamp() -> void:
	if _view == View.PLAYING and active_run != null:
		if lan.guest:
			lan.request_lamp()
		else:
			active_run.request_lamp_toggle()


func _start_run(practice: bool = false, full_level: bool = false, restart_spell: StringName = &"") -> void:
	if active_run != null:
		return

	var scene := FULL_RUN_SCENE if full_level else RUN_SCENE
	active_run = scene.instantiate() as Run
	active_run.practice = practice
	if lan.in_match:
		active_run.run_seed = lan.seed_value
		active_run.is_replica = lan.guest
		if lan.hosting:
			active_run.peer_ids = multiplayer.get_peers()
			active_run.peer_ids.append(1)
	if restart_spell != &"":
		active_run.starting_spell = restart_spell
	elif not practice and _profile.frost_unlocked and starting_spell_menu.get_selected_id() == 1:
		active_run.starting_spell = Progression.FROST
	run_container.add_child(active_run)
	active_run.health.health_changed.connect(_update_health_display)
	active_run.combat.enemy_died.connect(_on_enemy_died)
	active_run.combat.steam_burst_triggered.connect(_update_spells)
	active_run.finished.connect(_on_finished)
	active_run.progression.experience_changed.connect(_update_experience)
	active_run.upgrade_offered.connect(_show_upgrade)
	defeated_label.text = "击败  0"
	_update_health_display(active_run.health.current_health, active_run.health.max_health)
	_update_experience()
	_set_view(View.PLAYING)


func _resume() -> void:
	if active_run.progression.offer_id != 0:
		_show_upgrade()
	elif active_run.party != null and active_run.party.waiting_for_choices():
		_show_waiting_for_party()
	else:
		_set_view(View.PLAYING)


func _show_upgrade() -> void:
	var progress := active_run.progression
	_shown_offer = progress.offer_id
	upgrade_title.text = "升至 %d 级" % (progress.level + 1)
	for index in upgrade_cards.size():
		upgrade_cards[index].text = _describe_upgrade(progress.offer_options[index])
		upgrade_cards[index].show()
	_set_view(View.UPGRADING)
	upgrade_cards[0].grab_focus()


func _show_waiting_for_party() -> void:
	_shown_offer = 0
	upgrade_title.text = "等待队友选卡"
	for card in upgrade_cards:
		card.hide()
	_set_view(View.UPGRADING)


func _choose_upgrade(index: int) -> void:
	if _view != View.UPGRADING or _shown_offer == 0:
		return
	var option := active_run.progression.offer_options[index]
	if lan.in_match:
		lan.choose(_shown_offer, option)
		return
	if not active_run.choose_upgrade(_shown_offer, option):
		return

	_shown_offer = 0
	if active_run.progression.open_next_offer():
		_refresh_upgrade.call_deferred(active_run)
	else:
		_set_view(View.PLAYING)


func _describe_upgrade(option: StringName) -> String:
	var progress := active_run.progression
	match option:
		Progression.FIRE:
			var level := progress.spell_level(option)
			var fire := FIRE_DEFINITION
			if level == 0:
				return "习得火矢\n远程燃烧，伤害 %d" % fire.damage_by_level[0]
			if fire.damage_by_level[level] != fire.damage_by_level[level - 1]:
				return "火矢 %d 级\n伤害 %d → %d" % [
					level + 1, fire.damage_by_level[level - 1], fire.damage_by_level[level]]
			return "火矢 %d 级\n额外穿透 %d 个敌人" % [level + 1, fire.pierce_by_level[level]]
		Progression.FROST:
			var level := progress.spell_level(option)
			var frost := FROST_DEFINITION
			if level == 0:
				return "习得寒环\n半径 %.2f，范围伤害 %d" % [frost.radius_by_level[0], frost.damage]
			if frost.radius_by_level[level] != frost.radius_by_level[level - 1]:
				return "寒环 %d 级\n半径 %.2f → %.2f" % [
					level + 1, frost.radius_by_level[level - 1], frost.radius_by_level[level]]
			return "寒环 %d 级\n冷却 %.1f → %.1f 秒" % [
				level + 1, frost.cooldown_by_level[level - 1], frost.cooldown_by_level[level]]
		Progression.NEEDLE:
			var level := progress.spell_level(option)
			if level == 0:
				return "习得霜针\n远程冰缓，伤害 %d" % NEEDLE_DEFINITION.damage_by_level[0]
			if level == 1:
				return "霜针 2 级\n伤害 %d → %d" % [
					NEEDLE_DEFINITION.damage_by_level[0], NEEDLE_DEFINITION.damage_by_level[1]]
			return "霜针 3 级\n额外穿透 %d 个敌人" % NEEDLE_DEFINITION.pierce_by_level[2]
		Progression.VITALITY:
			return "活力\n最大生命 +10，回复 10"
		Progression.HASTE:
			return "迅捷\n移动速度 +5%"
		Progression.REACH:
			return "拾荒\n拾取半径 +0.12"
	return ""


func _refresh_upgrade(run: Run) -> void:
	if run == active_run and _view == View.UPGRADING:
		_show_upgrade()


func _return_to_menu() -> void:
	if lan.in_match:
		lan.leave()
		return
	_unload_run()
	_set_view(View.MENU)


func _restart_run() -> void:
	if lan.hosting and lan.in_match:
		lan.start_match(active_run.full_level)
		return
	var practice := active_run.practice
	var full_level := active_run.full_level
	var starting_spell := active_run.starting_spell
	_unload_run()
	_start_run(practice, full_level, starting_spell)


func _unload_run() -> void:
	if active_run == null:
		return
	touch_controls.clear_touches()
	run_container.remove_child(active_run)
	active_run.queue_free()
	active_run = null
	_shown_offer = 0


func _set_view(view: View) -> void:
	_view = view
	var show_overlay := view in [View.PAUSED, View.RESULTS]
	get_tree().paused = show_overlay or view == View.UPGRADING
	main_menu.visible = view == View.MENU
	run_hud.visible = view != View.MENU
	var guest := lan != null and lan.guest
	pause_button.visible = view == View.PLAYING and not guest
	return_button.visible = view == View.PLAYING
	touch_controls.set_playing(_use_touch and view == View.PLAYING, _use_touch and view == View.UPGRADING)
	overlay.visible = show_overlay
	upgrade_overlay.visible = view == View.UPGRADING
	resume_button.visible = view == View.PAUSED and not guest
	restart_button.visible = not guest
	overlay_summary.visible = view == View.RESULTS
	match view:
		View.MENU:
			start_button.grab_focus()
		View.PAUSED:
			overlay_title.text = "房主已暂停" if guest else "已暂停"
			if guest:
				overlay_return.grab_focus()
			else:
				resume_button.grab_focus()
		View.RESULTS:
			if guest:
				overlay_return.grab_focus()
			else:
				restart_button.grab_focus()


func _on_finished(result: Run.Outcome) -> void:
	var seconds := floori(float(active_run.elapsed_ticks) / Engine.physics_ticks_per_second)
	var elapsed := _format_time(seconds)
	match result:
		Run.Outcome.WON:
			overlay_title.text = "守门兽已击败" if active_run.full_level else "灯台已点亮"
			overlay_summary.text = "胜利  %s\n击败  %d" % [elapsed, active_run.defeated_count]
		Run.Outcome.TIMED_OUT:
			overlay_title.text = "时间耗尽"
			var reason := "守门兽尚未击败" if active_run.boss_spawned else "灯台尚未全部点亮"
			overlay_summary.text = "%s\n击败  %d" % [reason, active_run.defeated_count]
		Run.Outcome.DEFEATED:
			overlay_title.text = "战败"
			overlay_summary.text = "生存  %s\n击败  %d" % [elapsed, active_run.defeated_count]
	if active_run.full_level:
		overlay_summary.text += "\n点亮灯台  %d / %d\n%s\n蒸汽爆发  %d" % [
			active_run.objective.lit_count, active_run.objective.stations.size(),
			_spell_summary(), active_run.combat.steam_burst_count]
		if result == Run.Outcome.DEFEATED:
			var sources := {&"chaser": "追逐怪", &"charger": "冲锋怪", &"gatekeeper": "守门兽",
				&"ranged_projectile": "投射怪弹体"}
			overlay_summary.text += "\n致命伤害  %s" % sources.get(active_run.defeat_source, "怪物攻击")
	if not active_run.practice and active_run.objective.lit_count > 0 and _profile.unlock_frost():
		starting_spell_menu.show()
		overlay_summary.text += "\n已解锁初始法术 · 寒环"
	_set_view(View.RESULTS)


func _update_objective() -> void:
	var objective := active_run.objective
	var required := objective.required_ticks()
	var percent := floori(100.0 * objective.charged_ticks / required)
	var time_left := _format_time(active_run.remaining_seconds())
	station_report.visible = active_run.full_level
	if active_run.full_level:
		objective_label.text = "灯台 %d / %d   ·   %s" % [objective.lit_count, objective.stations.size(), time_left]
		var parts := PackedStringArray()
		for index in objective.stations.size():
			var charged := floori(100.0 * objective.stations[index].charged_ticks / required)
			var altar := objective.stations[index]
			var arrow := _station_arrow(altar.global_position) if not altar.lit else ""
			parts.append("%s%d号 %d%%" % [arrow, index + 1, charged])
		station_report.text = "  ·  ".join(parts)
	else:
		objective_label.text = "灯台 %d%%   ·   %s" % [percent, time_left]
	objective_bar.max_value = required
	objective_bar.value = objective.charged_ticks
	var boss := active_run.boss
	boss_hud.visible = is_instance_valid(boss) and boss.health > 0
	if boss_hud.visible:
		boss_label.text = "守门兽  %d / %d" % [boss.health, boss.max_health]
		boss_bar.max_value = boss.max_health
		boss_bar.value = boss.health
	if objective.lit:
		objective_hint.text = "击败守门兽" if boss_hud.visible else "灯台全部点亮"
	elif objective.carrying and lan.in_match and _teammate_carries_lamp():
		objective_hint.text = "队友持灯 · 一起前往灯台"
	elif objective.carrying:
		_update_station_hint(objective.station, objective.near_station)
	elif objective.charging:
		objective_hint.text = "留在金圈内充能 · 空格收灯"
	elif objective.aligned and objective.station.lit:
		objective_hint.text = "此灯台已点亮 · 空格收灯"
	elif objective.aligned:
		objective_hint.text = "回到金圈续充 · 空格收灯"
	else:
		objective_hint.text = "灯台太远 · 空格收灯"
	if _use_touch:
		objective_hint.text = objective_hint.text.replace("空格", "点灯键")
		touch_controls.set_carrying(objective.carrying)


func _teammate_carries_lamp() -> bool:
	var carrier := active_run.replica_lamp_carrier if lan.guest else active_run.party.carrier
	return carrier != multiplayer.get_unique_id()


func _update_station_hint(station: Node3D, near: bool) -> void:
	objective_hint.text = "空格 放灯充能" if near else "前往灯台 · 空格放灯"
	var arrow := _station_arrow(station.global_position)
	if not arrow.is_empty():
		objective_hint.text = "%s %s · 空格放灯" % [arrow, station.display_name]


func _station_arrow(point: Vector3) -> String:
	var camera := get_viewport().get_camera_3d()
	var screen_point := camera.unproject_position(point)
	var bounds := get_viewport().get_visible_rect()
	if bounds.grow(-20.0).has_point(screen_point):
		return ""
	var direction := screen_point - bounds.get_center()
	if absf(direction.x / bounds.size.x) > absf(direction.y / bounds.size.y):
		return "→" if direction.x > 0.0 else "←"
	return "↓" if direction.y > 0.0 else "↑"


func _format_time(seconds: int) -> String:
	return "%02d:%02d" % [floori(seconds / 60.0), seconds % 60]


func _update_health_display(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	health_label.text = "生命耗尽" if current == 0 else "生命  %d / %d" % [current, maximum]
	if current == 0 and lan.in_match and active_run.outcome == Run.Outcome.ACTIVE:
		health_label.text = "倒地 · 等待救援"


func _on_enemy_died(_entity_id: int, _ground_position: Vector3) -> void:
	defeated_label.text = "击败  %d" % active_run.defeated_count


func _update_experience() -> void:
	var progress := active_run.progression
	var needed := progress.experience_needed()
	xp_label.text = "%d 级   %d / %d" % [progress.level, progress.experience, needed]
	xp_bar.max_value = needed
	xp_bar.value = progress.experience
	_update_spells()


func _update_spells() -> void:
	spells_label.text = _spell_summary()
	if active_run.combat.steam_burst_count > 0:
		spells_label.text += "   蒸汽 %d" % active_run.combat.steam_burst_count


func _spell_summary() -> String:
	var progress := active_run.progression
	var equipped := PackedStringArray()
	var titles := {Progression.FIRE: "火矢", Progression.FROST: "寒环", Progression.NEEDLE: "霜针"}
	for spell: StringName in titles:
		var level := progress.spell_level(spell)
		if level > 0:
			equipped.append("%s %d 级" % [titles[spell], level])
	return "   ".join(equipped)
