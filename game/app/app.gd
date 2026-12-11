extends Node

const RUN_SCENE: PackedScene = preload("res://game/run/run.tscn")
const Run = preload("res://game/run/run.gd")
const Progression = preload("res://game/progression/run_progression.gd")
const FIRE_DEFINITION = preload("res://game/content/fire_bolt.tres")
const FROST_DEFINITION = preload("res://game/content/frost_nova.tres")

enum View { MENU, PLAYING, PAUSED, RESULTS, UPGRADING }

@onready var run_container: Node3D = $RunContainer
@onready var main_menu: Control = $UI/MainMenu
@onready var start_button: Button = $UI/MainMenu/Center/Actions/Start
@onready var practice_button: Button = $UI/MainMenu/Center/Actions/Practice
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
@onready var upgrade_cards: Array[Button] = [
	$UI/UpgradeOverlay/Center/Panel/Cards/Option1,
	$UI/UpgradeOverlay/Center/Panel/Cards/Option2,
	$UI/UpgradeOverlay/Center/Panel/Cards/Option3,
]

var active_run: Run
var _view := View.MENU
var _shown_offer := 0


func _ready() -> void:
	start_button.pressed.connect(_start_run)
	practice_button.pressed.connect(_start_run.bind(true))
	return_button.pressed.connect(_return_to_menu)
	pause_button.pressed.connect(_set_view.bind(View.PAUSED))
	resume_button.pressed.connect(_resume)
	restart_button.pressed.connect(_restart_run)
	overlay_return.pressed.connect(_return_to_menu)
	for index in upgrade_cards.size():
		upgrade_cards[index].pressed.connect(_choose_upgrade.bind(index))
	_set_view(View.MENU)


func _process(_delta: float) -> void:
	if active_run != null and run_hud.visible:
		_update_objective()
	if debug_info.is_visible_in_tree() and active_run != null:
		var enemies := active_run.enemy_count()
		var bolts := active_run.combat.bolts.get_child_count()
		debug_info.text = "种子 %d  ·  存活敌人 %d  ·  战斗实体 %d" % [
			active_run.run_seed, enemies, 1 + enemies + bolts]


func _input(event: InputEvent) -> void:
	if (_view == View.UPGRADING and event is InputEventMouseButton
			and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.double_click):
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if active_run == null:
		return
	if event.is_action_pressed(&"pause") and _view in [View.PLAYING, View.PAUSED, View.UPGRADING]:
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
		active_run.request_lamp_toggle()


func _start_run(practice: bool = false) -> void:
	if active_run != null:
		return

	active_run = RUN_SCENE.instantiate() as Run
	active_run.practice = practice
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
	else:
		_set_view(View.PLAYING)


func _show_upgrade() -> void:
	var progress := active_run.progression
	_shown_offer = progress.offer_id
	upgrade_title.text = "升至 %d 级" % (progress.level + 1)
	for index in upgrade_cards.size():
		upgrade_cards[index].text = _describe_upgrade(progress.offer_options[index])
	_set_view(View.UPGRADING)
	upgrade_cards[0].grab_focus()


func _choose_upgrade(index: int) -> void:
	if _view != View.UPGRADING or _shown_offer == 0:
		return
	var option := active_run.progression.offer_options[index]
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
	_unload_run()
	_set_view(View.MENU)


func _restart_run() -> void:
	var practice := active_run.practice
	_unload_run()
	_start_run(practice)


func _unload_run() -> void:
	if active_run == null:
		return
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
	pause_button.visible = view == View.PLAYING
	return_button.visible = view == View.PLAYING
	overlay.visible = show_overlay
	upgrade_overlay.visible = view == View.UPGRADING
	resume_button.visible = view == View.PAUSED
	overlay_summary.visible = view == View.RESULTS
	match view:
		View.MENU:
			start_button.grab_focus()
		View.PAUSED:
			overlay_title.text = "已暂停"
			resume_button.grab_focus()
		View.RESULTS:
			restart_button.grab_focus()


func _on_finished(result: Run.Outcome) -> void:
	var seconds := floori(float(active_run.elapsed_ticks) / Engine.physics_ticks_per_second)
	var elapsed := _format_time(seconds)
	match result:
		Run.Outcome.WON:
			overlay_title.text = "灯台已点亮"
			overlay_summary.text = "胜利  %s\n击败  %d" % [elapsed, active_run.defeated_count]
		Run.Outcome.TIMED_OUT:
			overlay_title.text = "时间耗尽"
			overlay_summary.text = "灯台未点亮\n击败  %d" % active_run.defeated_count
		Run.Outcome.DEFEATED:
			overlay_title.text = "战败"
			overlay_summary.text = "生存  %s\n击败  %d" % [elapsed, active_run.defeated_count]
	_set_view(View.RESULTS)


func _update_objective() -> void:
	var objective := active_run.objective
	var required := objective.required_ticks()
	var percent := floori(100.0 * objective.charged_ticks / required)
	objective_label.text = "灯台 %d%%   ·   %s" % [percent, _format_time(active_run.remaining_seconds())]
	objective_bar.max_value = required
	objective_bar.value = objective.charged_ticks
	if objective.lit:
		objective_hint.text = "点亮 1 / 1"
	elif objective.carrying:
		objective_hint.text = "空格 放灯充能" if objective.near_station else "前往灯台 · 空格放灯"
		var camera := get_viewport().get_camera_3d()
		var target := camera.unproject_position(objective.station.global_position)
		var view := get_viewport().get_visible_rect().size
		if target.x > view.x - 20.0:
			objective_hint.text = "灯台在右 →   空格放灯"
		elif target.x < 20.0:
			objective_hint.text = "← 灯台在左   空格放灯"
	elif objective.charging:
		objective_hint.text = "留在金圈内充能 · 空格收灯"
	elif objective.aligned:
		objective_hint.text = "回到金圈续充 · 空格收灯"
	else:
		objective_hint.text = "灯台太远 · 空格收灯"


func _format_time(seconds: int) -> String:
	return "%02d:%02d" % [floori(seconds / 60.0), seconds % 60]


func _update_health_display(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	health_label.text = "生命耗尽" if current == 0 else "生命  %d / %d" % [current, maximum]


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
	var progress := active_run.progression
	spells_label.text = "火矢 %d 级" % progress.spell_level(Progression.FIRE)
	var frost_level := progress.spell_level(Progression.FROST)
	if frost_level > 0:
		spells_label.text += "   寒环 %d 级" % frost_level
	if active_run.combat.steam_burst_count > 0:
		spells_label.text += "   蒸汽 %d" % active_run.combat.steam_burst_count
