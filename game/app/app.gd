extends Node

const Lang = preload("res://game/ui/language.gd")

const RUN_SCENE: PackedScene = preload("res://game/run/run.tscn")
const FULL_RUN_SCENE: PackedScene = preload("res://game/run/full_run.tscn")
const FERRY_RUN_SCENE: PackedScene = preload("res://game/run/ferry_run.tscn")
const MINE_RUN_SCENE: PackedScene = preload("res://game/run/mine_run.tscn")
const SALT_RUN_SCENE: PackedScene = preload("res://game/run/salt_run.tscn")
const CITY_RUN_SCENE: PackedScene = preload("res://game/run/city_run.tscn")
const RunSetup = preload("res://game/run/run_setup.gd")
const LEVEL_SCENES := {
	RunSetup.WASTELAND: FULL_RUN_SCENE,
	RunSetup.FERRY: FERRY_RUN_SCENE,
	RunSetup.CITY_LAB: preload("res://game/run/city_lab.tscn"),
	RunSetup.SURF_LAB: preload("res://game/run/surf_lab.tscn"),
	RunSetup.FERRY_LAB: preload("res://game/run/ferry_lab.tscn"),
	RunSetup.MINE: MINE_RUN_SCENE,
	RunSetup.MINE_LAB: preload("res://game/run/mine_lab.tscn"),
	RunSetup.SALT: SALT_RUN_SCENE,
	RunSetup.SALT_LAB: SALT_RUN_SCENE,
	RunSetup.ECHO_FIELD: FULL_RUN_SCENE,
	RunSetup.ECHO_FIELD_ICE: FULL_RUN_SCENE,
	RunSetup.ECHO_MINE: MINE_RUN_SCENE,
	RunSetup.ECHO_MINE_ICE: MINE_RUN_SCENE,
	RunSetup.CITY: CITY_RUN_SCENE,
	RunSetup.CAVERN: preload("res://game/run/cavern_run.tscn"),
}
const Run = preload("res://game/run/run.gd")
const Salt = preload("res://game/world/salt_arena.gd")
const City = preload("res://game/world/city_arena.gd")
const CityBattle = preload("res://game/world/city_battle.gd")
const Progression = preload("res://game/progression/run_progression.gd")
const Config = preload("res://game/content/combat_config.gd")
const Heroes = preload("res://game/content/hero_catalog.gd")
const RARITY_LABELS := {"COMMON": "普通", "RARE": "稀有", "EPIC": "史诗"}
const RARITY_COLORS := {"COMMON": Color("#e0f1ec"), "RARE": Color("#a5dbff"), "EPIC": Color("#e3bdff"), "LEGENDARY": Color("#ffd37e")}
const DIFFICULTY_HINTS := {
	Config.EASY: "小火球自动攻击，怪物更少、移动更慢",
	Config.NORMAL: "适合熟悉移动和阵灯后挑战",
	Config.HARD: "怪物更密集，生命值和攻击力更高",
	Config.NIGHTMARE: "更快、更密集的怪群，适合熟练玩家",
}
const TouchControls = preload("res://game/app/touch_controls.gd")
const PendingPress = preload("res://game/ui/pending_press.gd")
const Preferences = preload("res://game/ui/local_preferences.gd")
var preferences: Preferences
const QualitySettings = preload("res://game/ui/quality_settings.gd")
const PlayerProfile = preload("res://game/progression/player_profile.gd")
# Solo distribution also excludes the lobby scripts and network permissions in export_presets.cfg.
const ENABLE_LAN := false
const LoadoutPicker = preload("res://game/app/loadout_picker.gd")
const PlaytestLog = preload("res://game/run/playtest_log.gd")
const CombatCues = preload("res://game/app/combat_cues.gd")
const LoneLampPicker = preload("res://game/app/lone_lamp_picker.gd")
const Branch = preload("res://game/content/frost_branch.gd")
const Charm = preload("res://game/combat/lamp_charm.gd")

const Trip = preload("res://game/progression/expedition.gd")
const TripPicker = preload("res://game/app/expedition_picker.gd")
enum View { MENU, PLAYING, PAUSED, RESULTS, UPGRADING, RETRY_SETUP, CHALLENGE, EXPEDITION, STAMPS, CHAPTERS, CODEX, EVENT, WATCH, CAMP }

const StampBook = preload("res://game/app/stamp_book.gd")
var book := StampBook.new()
@onready var echo_button: MenuButton = $UI/MainMenu/EchoTrial
var expedition: Trip
var itinerary := TripPicker.new()

@onready var run_container: Node3D = $RunContainer
@onready var main_menu: Control = $UI/MainMenu
const Chapters = Config.Chapters
var event_panel := preload("res://game/app/event_panel.gd").new()
var event_button := Button.new()
var codex_panel := preload("res://game/app/codex_panel.gd").new()
var chapters := preload("res://game/app/chapter_map.gd").new()
@onready var gear_return: Button = $UI/RunOverlay/Center/Panel/Actions/ExitRow/Loadout
@onready var chapter_return: Button = $UI/RunOverlay/Center/Panel/Actions/ExitRow/Continue
@onready var contract_return: Button = $UI/RunOverlay/Center/Panel/Actions/ExitRow/ContractReturn
const Watch = Run.Watch
const Weekly = PlayerProfile.Weekly
var watch_panel := preload("res://game/app/watch_panel.gd").new()
var challenge_picker := LoneLampPicker.new()
@onready var charm_menu: OptionButton = $UI/MainMenu/Charm
@onready var quality_menu: QualitySettings = $UI/MainMenu/Quality
@onready var retry_charm: OptionButton = $UI/RunOverlay/Center/Panel/Actions/RetryCharm
@onready var difficulty_menu: OptionButton = $UI/MainMenu/Difficulty
@onready var menu_loadout: LoadoutPicker = $UI/MainMenu/Loadout
@onready var run_hud: Control = $UI/RunHUD
@onready var arrival_title: Label = $UI/ArrivalTitle
@onready var guide_arrow: Polygon2D = $UI/RunHUD/GuideArrow
@onready var arrow_tip: Polygon2D = $UI/RunHUD/GuideArrow/Tip
@onready var controls_hint: Label = $UI/RunHUD/Margin/Row/ControlsHint
@onready var return_button: Button = $UI/RunHUD/Margin/Row/ReturnToMenu
@onready var health_bar: ProgressBar = $UI/RunHUD/Margin/Row/Health/Bar
@onready var health_label: Label = $UI/RunHUD/Margin/Row/Health/Status
@onready var defeated_label: Label = $UI/RunHUD/Margin/Row/Defeated
@onready var pause_button: Button = $UI/RunHUD/Margin/Row/Pause
@onready var debug_info: Label = $UI/RunHUD/DebugInfo
@onready var overlay: Control = $UI/RunOverlay
@onready var overlay_title: Label = $UI/RunOverlay/Center/Panel/Actions/Title
@onready var overlay_summary: Label = $UI/RunOverlay/Center/Panel/Actions/Summary
@onready var retry_details: Label = $UI/RunOverlay/Center/Panel/Actions/RetryDetails
@onready var _actions: VBoxContainer = $UI/RunOverlay/Center/Panel/Actions
@onready var _action_gap := _actions.get_theme_constant("separation")
@onready var retry_loadout: LoadoutPicker = $UI/RunOverlay/Center/Panel/Actions/RetryLoadout
@onready var confirm_retry_button: Button = $UI/RunOverlay/Center/Panel/Actions/ConfirmRetry
@onready var cancel_retry_button: Button = $UI/RunOverlay/Center/Panel/Actions/CancelRetry
@onready var retry_button: Button = $UI/RunOverlay/Center/Panel/Actions/Retry
@onready var resume_button: Button = $UI/RunOverlay/Center/Panel/Actions/Resume
@onready var restart_button: Button = $UI/RunOverlay/Center/Panel/Actions/Restart
@onready var overlay_return: Button = $UI/RunOverlay/Center/Panel/Actions/ExitRow/ReturnToMenu
@onready var watch_save: Button = $UI/RunOverlay/Center/Panel/Actions/ExitRow/RetryWatchSave
@onready var xp_label: Label = $UI/RunHUD/Margin/Row/Experience/Status
@onready var xp_bar: ProgressBar = $UI/RunHUD/Margin/Row/Experience/Bar
var fire_panel := preload("res://game/ui/fire_tree_panel.gd").new()
@onready var upgrade_overlay: Control = $UI/UpgradeOverlay
@onready var upgrade_title: Label = $UI/UpgradeOverlay/Center/Panel/Cards/Title
@onready var spells_label: Label = $UI/RunHUD/Spells
@onready var objective_label: Label = $UI/RunHUD/Objective/Status
@onready var objective_bar: ProgressBar = $UI/RunHUD/Objective/Charge
@onready var objective_hint: Label = $UI/RunHUD/Objective/Hint
@onready var station_report: Label = $UI/RunHUD/Objective/Stations
@onready var ability_hint: Label = $UI/RunHUD/Objective/Ability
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
var _arrivals_seen := {}
var _view := View.MENU
var _picker_from_stamps := false
var _shown_offer := 0
var _result_title := ""
var _use_touch := OS.has_feature("mobile")
var profile_path := PlayerProfile.DEFAULT_PATH
var _profile: PlayerProfile
var _retry_waiting := false
const Mastery = PlayerProfile.Mastery
var _previous_mastery := ""
var _previous_ember := ""
var _playtest_saved := false
var _easy_start_position: Vector3
var _easy_has_moved := false
var lan: Node
var in_match: bool:
	get:
		return lan != null and lan.in_match
var is_guest: bool:
	get:
		return lan != null and lan.guest
@onready var language_button: Button = $UI/MainMenu/Language
var entrance := preload("res://game/app/entrance.gd").new()
var cues := CombatCues.new()


func _switch_language() -> void:
	if _view != View.MENU or active_run != null:
		return
	if Lang.switch_language(profile_path) != OK:
		language_button.text = "Save failed" if Lang.english else "保存失败"
		return
	# Rebuild menus, popups and accessibility labels together, before any run exists.
	get_tree().reload_current_scene()


func _ready() -> void:
	# Android Back is routed through the same stack as the visible back buttons.
	if OS.has_feature("android"):
		get_tree().quit_on_go_back = false
	Lang.configure(profile_path)
	Lang.translate_scene($UI)
	language_button.text = "简体中文" if Lang.english else "English"
	language_button.pressed.connect(_switch_language)
	if Lang.english:
		get_window().title = "Lamplighter"
	else:
		get_window().title = "守灯人"
	preferences = Preferences.new(profile_path)
	add_child(cues)
	_profile = PlayerProfile.new(profile_path)
	expedition = Trip.new(profile_path)
	$UI.add_child(watch_panel)
	watch_panel.theme = main_menu.theme
	watch_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	watch_panel.depart.connect(_start_watch)
	watch_panel.weekly_depart.connect(_start_weekly)
	watch_panel.back.connect(_set_view.bind(View.MENU))
	watch_panel.decision.connect(_decide_watch)
	watch_panel.retry_save.pressed.connect(_retry_result_save)
	watch_save.text = Lang.t("重试保存")
	watch_save.pressed.connect(_retry_result_save)
	$UI.add_child(event_panel)
	event_panel.theme = main_menu.theme
	event_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	event_panel.resolve.connect(_resolve_event)
	event_panel.later.connect(_leave_event)
	run_hud.add_child(event_button)
	event_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	event_button.offset_left = -265
	event_button.offset_right = -18
	event_button.offset_top = 80
	event_button.offset_bottom = 128
	event_button.focus_mode = Control.FOCUS_NONE
	event_button.add_theme_font_size_override("font_size", 16)
	event_button.add_theme_color_override("font_color", Color("#ffda90"))
	event_button.add_theme_color_override("font_disabled_color", Color("#a1ecdc"))
	var notice_style := StyleBoxFlat.new()
	notice_style.bg_color = Color("#0d2025ef")
	notice_style.border_color = Color("#639693")
	notice_style.set_border_width_all(1)
	notice_style.set_corner_radius_all(7)
	event_button.add_theme_stylebox_override("disabled", notice_style)
	event_button.pressed.connect(_open_event)
	$UI.add_child(codex_panel)
	codex_panel.theme = main_menu.theme
	codex_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	codex_panel.back.connect(_set_view.bind(View.MENU))
	$UI.add_child(chapters)
	chapters.theme = main_menu.theme
	chapters.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	chapters.back.connect(_set_view.bind(View.MENU))
	chapters.depart.connect(_depart_chapter)
	chapter_return.pressed.connect(_open_chapters)
	contract_return.pressed.connect(_review_contract)
	gear_return.pressed.connect(func():
		_return_to_menu()
		entrance.open("gear"))
	$UI.add_child(book)
	book.theme = main_menu.theme
	book.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	book.back.connect(_set_view.bind(View.MENU))
	book.visit.connect(_visit_stamp)
	$UI.add_child(itinerary)
	itinerary.theme = main_menu.theme
	itinerary.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	itinerary.depart.connect(_depart)
	itinerary.claim.connect(_claim_supply)
	itinerary.back.connect(_close_itinerary)
	itinerary.abandon.connect(_abandon_trip)
	configure_difficulty_menu(difficulty_menu)
	quality_menu.configure(profile_path, _use_touch)
	configure_charm_menu(charm_menu)
	configure_charm_menu(retry_charm)
	menu_loadout.show_choices(_profile, _profile.selected_hero, _profile.secondary_spell)
	_update_menu_difficulty()
	menu_loadout.selection_changed.connect(_save_loadout)
	configure_echo_menu(echo_button, _start_local)
	challenge_picker.theme = main_menu.theme
	$UI.add_child(challenge_picker)
	challenge_picker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	challenge_picker.confirmed.connect(_start_challenge)
	challenge_picker.cancelled.connect(_close_challenge)
	return_button.pressed.connect(func() -> void:
		if active_run != null and active_run.setup.journey and not is_guest:
			_set_view(View.PAUSED)
		else:
			_return_to_menu())
	pause_button.pressed.connect(_set_view.bind(View.PAUSED))
	resume_button.pressed.connect(_resume)
	restart_button.pressed.connect(_restart_run)
	retry_button.pressed.connect(_open_retry)
	confirm_retry_button.pressed.connect(_confirm_retry)
	cancel_retry_button.pressed.connect(_cancel_retry)
	overlay_return.pressed.connect(_return_to_menu)
	touch_controls.movement_changed.connect(_set_touch_movement)
	touch_controls.lamp_pressed.connect(_toggle_lamp)
	if _use_touch:
		controls_hint.hide()
		pause_button.text = Lang.t("暂停")
		spells_label.anchor_left = 0.5
		spells_label.anchor_right = 0.5
		spells_label.offset_left = -176.0
		spells_label.offset_right = 176.0
		spells_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	upgrade_overlay.add_child(fire_panel)
	fire_panel.refresh.pressed.connect(_reroll)
	fire_panel.track_requested.connect(_track_fusion)
	for index in upgrade_cards.size():
		upgrade_cards[index].pressed.connect(_choose_upgrade.bind(index))
	entrance.setup(self)
	_set_view(View.MENU)
	if ENABLE_LAN:
		lan = load("res://game/app/lan_session.gd").new()
		lan.name = "LanSession"
		lan.app = self
		add_child(lan)


func configure_echo_menu(button: MenuButton, launch: Callable) -> void:
	var popup := button.get_popup()
	popup.add_theme_constant_override("v_separation", 24)
	popup.add_separator(Lang.t("回声术士 · 普通 · 不计入档案"))
	for level in RunSetup.ECHO_LEVELS:
		var effect := Lang.t("留薪") if level in [RunSetup.ECHO_FIELD, RunSetup.ECHO_MINE] else Lang.t("蒸汽")
		popup.add_item("  %s   ·   %s  " % [Lang.t(RunSetup.LEVEL_NAMES[level]), effect])
		popup.set_item_metadata(popup.item_count - 1, level)
	popup.id_pressed.connect(func(id: int) -> void: launch.call(popup.get_item_metadata(popup.get_item_index(id))))


func configure_charm_menu(menu: OptionButton) -> void:
	menu.fit_to_longest_item = false
	menu.custom_minimum_size.y = 44.0
	menu.alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	menu.add_theme_color_override("font_color", Color("#f6d69b"))
	var options := [Lang.t("不佩戴 · 保持原有玩法"), Lang.t("铜漏 · 守圈 2 秒，下次减伤 8，离阵清空，冷却 8 秒"),
		Lang.t("归途结 · 离阵 1 秒后返回，吸取 3 米内经验，冷却 6 秒")]
	for item in options:
		menu.add_item(item)
	_add_censer(menu)
	menu.get_popup().add_theme_constant_override("v_separation", 20)
	menu.item_selected.connect(_choose_charm.bind(menu))
	var index := Charm.IDS.find(preferences.charm()) if menu == charm_menu else 0
	_choose_charm(index if index >= 0 and index < menu.item_count else 0, menu, false)


func _add_censer(menu: OptionButton) -> void:
	if _profile.codex.fire_charm and menu.item_count == Charm.IDS.find(Charm.CENSER):
		menu.add_item(Lang.t("余烬盏 · 守圈 3 秒在灯下留下火圈，冷却 6 秒"))


func _choose_charm(index: int, menu: OptionButton, remember := true) -> void:
	if remember and menu == charm_menu:
		preferences.set_charm(Charm.IDS[index])
	menu.select(index)
	menu.text = Lang.t("荒原灯饰 · ") + Lang.t(Charm.NAMES[index])
	menu.tooltip_text = menu.get_item_text(index)


func _save_loadout(pick: Dictionary) -> void:
	_profile.select_loadout(pick.hero_id, pick.secondary_spell)


func configure_difficulty_menu(menu: OptionButton) -> void:
	for id: StringName in Config.DIFFICULTY_NAMES:
		menu.add_item(Lang.t("难度 · %s") % Lang.t(Config.DIFFICULTY_NAMES[id]))
		var index := menu.item_count - 1
		menu.set_item_metadata(index, id)
		menu.set_item_tooltip(index, Lang.t(DIFFICULTY_HINTS[id]))
	sync_difficulty_menu(menu)
	menu.item_selected.connect(func(index: int) -> void:
		select_difficulty(menu.get_item_metadata(index))
		sync_difficulty_menu(menu))


func sync_difficulty_menu(menu: OptionButton) -> void:
	for index in menu.item_count:
		if menu.get_item_metadata(index) == selected_difficulty():
			menu.select(index)
			menu.tooltip_text = menu.get_item_tooltip(index)
			return


func select_difficulty(id: StringName) -> void:
	_profile.select_difficulty(id)
	_update_menu_difficulty()


func selected_difficulty() -> StringName:
	return _profile.selected_difficulty


func select_scene_quality(index: int) -> void:
	quality_menu.set_quality(index)


func scene_quality() -> int:
	return quality_menu.selected


func _update_menu_difficulty() -> void:
	sync_difficulty_menu(difficulty_menu)
	var easy := selected_difficulty() == Config.EASY
	menu_loadout.visible = not easy
	charm_menu.visible = not easy
	if entrance.is_inside_tree():
		entrance.refresh_difficulty()


func selected_player() -> Dictionary:
	var pick := menu_loadout.selection()
	_save_loadout(pick)
	return RunSetup.player_pick(pick.hero_id, pick.secondary_spell, Charm.IDS[charm_menu.selected])


func _process(_delta: float) -> void:
	if active_run != null and run_hud.visible:
		var opening := active_run.arrival
		if opening != null and _view == View.PLAYING:
			run_hud.modulate.a = smoothstep(.84, 1.18, opening.elapsed)
			arrival_title.modulate.a = 1.0 - smoothstep(.61, .96, opening.elapsed)
			arrival_title.show()
		elif arrival_title.visible:
			arrival_title.hide()
			run_hud.modulate.a = 1.0
		cues.update_events(active_run.elapsed_ticks, active_run.stats.pickups, active_run.health.hits_taken,
			active_run.stats.refractions, active_run.objective.lit_count)
		_update_objective()
		if _view == View.PLAYING:
			_update_event()
		var pace := active_run._director.wave_hint
		if not pace.is_empty() and not active_run.boss_spawned and not active_run.elite_wave_started:
			objective_label.text += "  ·  " + pace
	if debug_info.is_visible_in_tree() and active_run != null:
		var enemies := active_run.enemy_count()
		var bolts := active_run.combat.bolts.get_child_count() + active_run.combat.hostile_bolts.get_child_count()
		debug_info.text = Lang.t("种子 %d  ·  存活敌人 %d  ·  战斗实体 %d") % [
			active_run.run_seed, enemies, 1 + enemies + bolts]


func _update_event() -> void:
	var ev := active_run.events
	var tick := active_run.elapsed_ticks
	var hz := float(Engine.physics_ticks_per_second)
	var message := ""
	if not ev.kind.is_empty():
		var action := Lang.t("查看") if _use_touch else "E"
		message = "%s  ·  %s  %ds" % [action, Lang.t(ev.TITLES[ev.kind]), ceili((ev.expires - tick) / hz)]
	elif not ev.task.is_empty():
		var state := Lang.t("无伤") if ev.task == "dodge" else Lang.t("击败 %d/%d") % [active_run.defeated_count - ev.start_kills, ev.hunt_target()]
		message = "%s  ·  %ds" % [state, ceili((ev.deadline - tick) / hz)]
	elif tick < ev.notice_end:
		message = ev.notice
	elif active_run.patrol != null:
		message = active_run.patrol.banner()
		var hunted := active_run.patrol.target
		if is_instance_valid(hunted) and message.contains("\n"):
			var direction := _station_arrow(hunted.host.global_position)
			if not direction.is_empty():
				message = direction + " " + message
	event_button.visible = not message.is_empty()
	event_button.disabled = ev.kind.is_empty()
	if event_button.text != message:
		event_button.text = message


func _open_event() -> void:
	if _view != View.PLAYING or active_run == null or active_run.events.kind.is_empty():
		return
	_set_view(View.EVENT)
	event_panel.display(active_run)


func _leave_event() -> void:
	if _view == View.EVENT:
		_set_view(View.PLAYING)
		_update_event()


func _resolve_event(ticket: int, choice: String) -> void:
	if _view == View.EVENT and active_run.events.choose(active_run, ticket, choice):
		_leave_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and active_run != null:
		_save_playtest()
	if not is_node_ready() or not is_inside_tree():
		return
	if _use_touch and what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		if _view == View.PLAYING and not in_match:
			_set_view(View.PAUSED)
		else:
			PendingPress.cancel_in($UI)
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and _use_touch:
		_mobile_back()


func _mobile_back() -> void:
	# A native back gesture dismisses only the topmost popup or page.
	# OptionButton and MenuButton own internal windows which aren't normal
	# scene children. Use their API to avoid jumping back two screens.
	for button in $UI.find_children("*", "BaseButton", true, false):
		if button is OptionButton or button is MenuButton:
			var popup: PopupMenu = button.get_popup()
			if popup.visible:
				popup.hide()
				return
	if _view == View.MENU:
		if entrance.page != "home":
			entrance.go_back()
		elif OS.has_feature("android"):
			get_tree().quit()
		return
	if _view == View.RESULTS:
		if watch_save.visible:
			watch_save.grab_focus()
			return
		_return_to_menu()
		return
	var back := InputEventAction.new()
	back.action = &"pause"
	back.pressed = true
	_unhandled_input(back)


func _input(event: InputEvent) -> void:
	if (_view in [View.UPGRADING, View.EVENT] and event is InputEventMouseButton
			and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.double_click):
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _view == View.EVENT and event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		_leave_event()
		return
	if _view == View.PLAYING and event is InputEventKey and event.physical_keycode == KEY_E and event.pressed and not event.echo:
		_open_event()
		return
	if _view == View.CODEX and event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		codex_panel.close()
		return
	if _view in [View.STAMPS, View.CHAPTERS, View.WATCH] and event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		_set_view(View.MENU)
		return
	if _view == View.EXPEDITION and event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		_close_itinerary()
		return
	if _view == View.CHALLENGE and event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		_close_challenge()
		return
	if active_run == null:
		return
	if _view == View.RETRY_SETUP and event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		_cancel_retry()
	elif not is_guest and event.is_action_pressed(&"pause") and _view in [View.PLAYING, View.PAUSED, View.UPGRADING]:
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
		if is_guest:
			lan.request_lamp()
		else:
			active_run.request_lamp_toggle()


func _open_watch() -> void:
	_set_view(View.WATCH)
	watch_panel.open(_profile)


func _open_codex() -> void:
	_set_view(View.CODEX)
	codex_panel.open(_profile)


func _open_stamps() -> void:
	_set_view(View.STAMPS)
	book.open(_profile, selected_difficulty())


func _result_contract() -> String:
	if not active_run.setup.contract.is_empty():
		return active_run.setup.contract
	if chapter_return.visible and not active_run.simple_mode:
		for key: String in RunSetup.CONTRACTS:
			if RunSetup.CONTRACTS[key] == active_run.level_id and _profile.can_contract(key):
				return key
	return ""


func _review_contract() -> void:
	if _view != View.RESULTS or not contract_return.visible:
		return
	var key := _result_contract()
	var difficulty := active_run.setup.difficulty_id
	_unload_run()
	_set_view(View.STAMPS)
	book.open(_profile, selected_difficulty(), key, difficulty)


func _open_chapters() -> void:
	if _view not in [View.MENU, View.RESULTS] or in_match:
		return
	_unload_run()
	_set_view(View.CHAPTERS)
	var difficulty := selected_difficulty()
	chapters.open(_profile, Config.NORMAL if difficulty == Config.EASY else difficulty)


func _depart_chapter(key: String) -> void:
	if _view != View.CHAPTERS or not Chapters.available(key, _profile.stamps):
		return
	_visit_stamp(key)


func _visit_stamp(key: String) -> void:
	if key in RunSetup.CONTRACTS:
		if _view != View.STAMPS or in_match or not _profile.can_contract(key):
			return
		var level: StringName = RunSetup.CONTRACTS[key]
		_start_run(RunSetup.new(level, -1, {RunSetup.HOST_ID: selected_player()}, book.contract_difficulty, &"", key))
	elif key == "lone_lamp":
		_open_challenge()
	elif key.begins_with("trip_"):
		_open_expedition()
		if itinerary.mode == "route":
			itinerary._select(Trip.ROUTES.find(key.trim_prefix("trip_")))
	else:
		var diff := selected_difficulty()
		if diff == Config.EASY:
			diff = Config.NORMAL
		_start_run(RunSetup.new(StringName(key), -1, {RunSetup.HOST_ID: selected_player()}, diff))


func _open_expedition() -> void:
	_set_view(View.EXPEDITION)
	if expedition.restore():
		itinerary.camp(expedition)
	elif not expedition.error.is_empty():
		itinerary.message(Lang.t("无法继续远征"), expedition.error)
	elif not _profile.expedition_unlocked:
		itinerary.message(Lang.t("三段远征  ·  尚未解锁"), Lang.t("普通或更高难度通关任一正式关卡后开放\n推荐从熄风矿道或断桥渡口开始"))
	else:
		var pick := menu_loadout.selection()
		var diff := selected_difficulty()
		itinerary.routes(_profile, randi(), Config.NORMAL if diff == Config.EASY else diff, pick.hero_id, pick.secondary_spell)
	if _picker_from_stamps and itinerary.mode in ["route", "message"]:
		itinerary.cancel.text = Lang.t("返回印章")


func _trip_retry(same_seed: bool) -> void:
	if in_match:
		lan.expedition.open(same_seed)
		return
	var d := active_run.setup.expedition
	_set_view(View.EXPEDITION)
	itinerary.routes(_profile, int(d.seed) if same_seed else randi(), d.difficulty, d.hero, d.secondary)
	itinerary.cancel.text = Lang.t("返回结算") if active_run.outcome != Run.Outcome.ACTIVE else Lang.t("返回暂停")
	itinerary._select(Trip.ROUTES.find(d.route))


func _depart() -> void:
	if in_match:
		lan.expedition.depart()
		return
	if _view != View.EXPEDITION:
		return
	if itinerary.mode == "route":
		expedition.clear()
		expedition.begin(itinerary.seed_value, Trip.ROUTES[itinerary.selected], Heroes.initial_heroes()[itinerary.hero.selected],
			itinerary.secondary.get_selected_metadata(), itinerary.difficulty)
	elif itinerary.mode != "ready" or not expedition.data.ready:
		return
	var next := expedition.setup()
	next.is_rechallenge = active_run != null and active_run.setup.journey and itinerary.mode == "route" and active_run.setup.expedition.seed == itinerary.seed_value
	_unload_run()
	_start_run(next)


func _claim_supply(choice: String) -> void:
	if in_match:
		lan.expedition.claim(choice)
		return
	if _view == View.EXPEDITION and itinerary.mode == "claim":
		var claimed := expedition.claim(choice)
		itinerary.camp(expedition, 0 if claimed else itinerary.selected)


func _close_itinerary() -> void:
	if in_match:
		lan.leave()
		return
	if itinerary.mode == "abandon":
		itinerary.camp(expedition, itinerary.selected)
	elif itinerary.mode == "route" and active_run != null:
		_set_view(View.PAUSED if active_run.outcome == Run.Outcome.ACTIVE else View.RESULTS)
	elif itinerary.mode in ["claim", "ready"] and not expedition.save():
		itinerary.hint.text = expedition.error
	elif _picker_from_stamps:
		_resume_stamp_book()
	else:
		_return_to_menu()


func _abandon_trip() -> void:
	if _view == View.EXPEDITION and itinerary.mode == "abandon":
		expedition.clear()
		_return_to_menu()


func _open_challenge() -> void:
	_set_view(View.CHALLENGE)
	if active_run == null:
		challenge_picker.open(Branch.STOCK, -1)
		if _picker_from_stamps:
			challenge_picker.cancel.text = Lang.t("返回印章")
	else:
		challenge_picker.open(active_run.setup.frost_branch, active_run.run_seed)


func _close_challenge() -> void:
	if _picker_from_stamps:
		_resume_stamp_book()
		return
	_set_view(View.MENU if active_run == null else View.RESULTS)


func _resume_stamp_book() -> void:
	_set_view(View.STAMPS)
	book.cards[book.selected].grab_focus()


func _start_challenge(branch: StringName) -> void:
	if _view != View.CHALLENGE or branch not in Branch.IDS:
		return
	var replay := active_run != null
	var seed_value := active_run.run_seed if replay else -1
	var setup := RunSetup.new(RunSetup.MINE, seed_value, {}, Config.NORMAL, branch)
	setup.is_rechallenge = replay
	_unload_run()
	_start_run(setup)


func _start_weekly(index: int) -> void:
	if _view != View.WATCH or watch_panel.mode != Weekly.MODE or not _profile.can_watch(Watch.ELITE):
		return
	if index != watch_panel.week or index < 0 or index > Weekly.today() or _profile.weekly.read_score(index).has("error"):
		watch_panel._show_week(index)
		return
	_start_run(Weekly.make_setup(index))


func _weekly_archive() -> void:
	var index := active_run.setup.weekly_index
	_unload_run()
	_set_view(View.WATCH)
	watch_panel.open(_profile, index)


func _retry_weekly() -> void:
	var index := active_run.setup.weekly_index
	if index > Weekly.today() or _profile.weekly.read_score(index).has("error"):
		_weekly_archive()
		return
	var setup := Weekly.make_setup(index)
	setup.is_rechallenge = true
	_unload_run()
	_start_run(setup)


func _finish_weekly(result: Run.Outcome) -> void:
	var index := active_run.setup.weekly_index
	var won := result == Run.Outcome.WON
	var score := _profile.weekly.record(index, active_run.elapsed_ticks, won)
	_result_title = Lang.t("挑战成功" if won else ("时间耗尽" if result == Run.Outcome.TIMED_OUT else "战败"))
	if score.get("improved", false):
		_result_title = Lang.t("周挑战新纪录")
	overlay_summary.text = Lang.t("每周挑战") + "   ·   " + Weekly.monday(index)
	overlay_summary.text += "\n" + Lang.t("用时 %.2f 秒  ·  击败 %d") % [active_run.elapsed_ticks / 60.0, active_run.defeated_count]
	var retryable: bool = score.get("retryable", false)
	overlay_summary.text += "\n" + (Lang.t("成绩未保存，重开或离开将丢失本次成绩") if retryable else Weekly.summary(score))
	_set_view(View.RESULTS)
	if retryable:
		watch_save.show()
		watch_save.grab_focus()
	elif score.has("error"):
		# A changed or unreadable record is protected just like in the archive.
		retry_button.hide()
		restart_button.grab_focus()


func _start_watch(mode: String, hero: StringName, secondary: StringName) -> void:
	if _view != View.WATCH or not _profile.can_watch(mode) or hero not in _profile.unlocked_heroes:
		return
	if mode == Watch.MASTERY:
		secondary = &""
	if not Heroes.allows_secondary(hero, secondary, _profile.frost_unlocked):
		return
	var setup := RunSetup.new(RunSetup.WASTELAND, -1, {RunSetup.HOST_ID: RunSetup.player_pick(hero, secondary)}, Watch.DIFFICULTY[mode])
	setup.watch_mode = mode
	_start_run(setup)


func _record_watch(won: bool) -> bool:
	var w := active_run.watch
	return _profile.record_watch(w.mode, active_run._player.hero_id, w.cleared, active_run.elapsed_ticks, won)


func _camp_watch() -> void:
	_set_view(View.CAMP)
	watch_panel.camp(active_run, _profile, _record_watch(false))


func _retry_result_save() -> void:
	if active_run == null:
		return
	# Reuse the frozen result. No combat restart or second playtest entry.
	if _view == View.CAMP and active_run.watch and watch_panel.retry_save.visible:
		PendingPress.cancel_in(watch_panel)
		_camp_watch()
	elif _view == View.RESULTS and watch_save.visible:
		PendingPress.cancel_in(overlay)
		if active_run.setup.weekly:
			_finish_weekly(active_run.outcome)
		elif active_run.watch:
			_finish_watch(active_run.outcome == Run.Outcome.WON)
		elif active_run.setup.journey and active_run.map_save_failed and not in_match:
			_end_expedition(active_run.outcome)
		elif active_run.map_save_failed:
			_finish_map(active_run.outcome)


func _decide_watch(extract: bool) -> void:
	if _view != View.CAMP:
		return
	active_run.watch.decide(active_run, extract)
	if not extract:
		_set_view(View.PLAYING)


func _restart_watch(same: bool) -> void:
	var setup := active_run.setup
	var pool := active_run.progression.chapter_pool
	_unload_run()
	setup.is_rechallenge = same
	if not same:
		setup.seed = -1
	_start_run(setup, pool)


func _finish_watch(won: bool) -> void:
	var w := active_run.watch
	var hero := active_run._player.hero_id
	var saved := _record_watch(won)
	_result_title = Lang.t("挑战成功" if won else "战败")
	if won and w.mode == Watch.ENDLESS:
		_result_title = Lang.t("安全撤离")
	overlay_summary.text = Lang.t("清场 %d 波    ·    击败 %d    ·    %s") % [w.cleared, active_run.defeated_count,
		_format_time(floori(float(active_run.elapsed_ticks) / Engine.physics_ticks_per_second))]
	if not saved:
		overlay_summary.text += "\n" + Lang.t("成绩未保存，重开或离开将丢失本次成绩")
	elif w.mode == Watch.ENDLESS:
		overlay_summary.text += "\n" + Lang.t("最远清场  %d 波     ·     最佳撤离  %d 波") % [_profile.watch.best, _profile.watch.extracted]
	elif won and w.mode == Watch.MASTERY:
		overlay_summary.text += "\n" + Lang.t("专精 · ") + Lang.t(Heroes.definition(hero).name) + "    " + Watch.starter_name(hero)
		overlay_summary.text += "\n" + Lang.t("在正式地图的副法术栏选择专精")
		menu_loadout.show_choices(_profile, _profile.selected_hero, _profile.secondary_spell)
	elif won:
		overlay_summary.text += "\n" + Lang.t("最快清场  %.2f 秒") % (_profile.watch.elite_ms / 1000.0)
	_set_view(View.RESULTS)
	if not saved:
		watch_save.show()
		watch_save.grab_focus()


func _start_local(level_id: StringName) -> void:
	var difficulty := selected_difficulty()
	var picks := {}
	if level_id in RunSetup.ECHO_LEVELS:
		# Reopen either pairing on the same map seed for a direct comparison.
		_start_run(RunSetup.new(level_id, 10204))
		return
	if level_id not in [RunSetup.PRACTICE, RunSetup.SALT_LAB, RunSetup.MINE_LAB, RunSetup.FERRY_LAB, RunSetup.SURF_LAB, RunSetup.CITY_LAB] and difficulty != Config.EASY:
		picks[RunSetup.HOST_ID] = selected_player()
	_start_run(RunSetup.new(level_id, -1, picks, difficulty))


func _start_run(setup: RunSetup, retry_pool: Array[StringName] = []) -> void:
	if active_run != null:
		return

	# Run._ready() captures the camera pose for the opening shot. Restore
	# gameplay framing before the map enters the tree, even on a direct start.
	if _use_touch:
		get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	var scene: PackedScene = LEVEL_SCENES.get(setup.level_id, RUN_SCENE)
	active_run = scene.instantiate() as Run
	if not in_match and not setup.weekly and not setup.journey and not setup.lone_lamp and String(setup.level_id) in Chapters.ORDER and setup.difficulty_id != Config.EASY:
		var pick := setup.selection_for(RunSetup.HOST_ID)
		setup.specialized = pick.secondary_spell == &"" and (setup.watch_mode == Watch.MASTERY or String(pick.hero_id) in _profile.watch.mastered)
	active_run.setup = setup
	active_run.reduced_camera_motion = preferences.reduced_motion()
	# Rendering stays local even when the host chooses the level and seed.
	active_run.set_meta(&"scene_quality", scene_quality())
	if in_match:
		active_run.local_peer_id = multiplayer.get_unique_id()
		active_run.is_replica = is_guest
		active_run.is_hosted = lan.hosting
	# Set the bus before autoplay so muted tracks never play a first buffer.
	for player in active_run.get_children():
		if player is AudioStreamPlayer and player.name in [&"MapMusic", &"CityMusic"]:
			player.bus = Preferences.MUSIC
	run_container.add_child(active_run)
	if active_run.watch:
		active_run.watch.checkpoint.connect(_camp_watch)
	if not in_match and not setup.weekly and active_run.progression.trees_enabled and not setup.journey and String(setup.level_id) in Chapters.ORDER:
		active_run.progression.chapter_pool = retry_pool.duplicate() if setup.is_rechallenge else Chapters.pool(_profile.stamps)
		if not setup.is_rechallenge and not _profile.codex.equipped.is_empty():
			active_run.progression.chapter_pool.push_front(StringName(_profile.codex.equipped))
		if _profile.codex.gold:
			active_run._player.rig.gild_cloak()
	# Only once per map in this session. Replicas and hosts start on the same tick.
	if (not active_run.reduced_camera_motion and not in_match and not active_run.watch
			and not setup.weekly and setup.level_id in Run.Arrival.SHOTS
			and not _arrivals_seen.has(setup.level_id) and DisplayServer.get_name() != "headless"):
		active_run.arrival = Run.Arrival.new(active_run._camera, setup.level_id)
		_arrivals_seen[setup.level_id] = true
		run_hud.modulate.a = 0.0
		arrival_title.text = " ·  " + Lang.t(RunSetup.LEVEL_NAMES[setup.level_id]) + "  · "
		arrival_title.modulate.a = 1.0
		arrival_title.show()
	objective_label.get_parent().position = Vector2(18, 80)
	# Keep the guardian's eyes visible above the altar during the final fight.
	var cavern_stage := active_run.cavern != null
	boss_hud.anchor_top = 1.0 if cavern_stage else 0.0
	boss_hud.anchor_bottom = boss_hud.anchor_top
	boss_hud.offset_top = -70.0 if cavern_stage else 80.0
	boss_hud.offset_bottom = boss_hud.offset_top + boss_hud.get_combined_minimum_size().y
	_easy_start_position = active_run._player.position
	_easy_has_moved = false
	active_run.health.health_changed.connect(_update_health_display)
	active_run.enemy_defeated.connect(_on_enemy_died)
	active_run.combat.reaction_triggered.connect(func(_id: StringName) -> void: _update_spells())
	active_run.finished.connect(_on_finished)
	active_run.progression.experience_changed.connect(_update_experience)
	active_run.upgrade_offered.connect(_show_upgrade)
	defeated_label.text = Lang.t("击败  0")
	_update_health_display(active_run.health.current_health, active_run.health.max_health)
	_update_experience()
	_set_view(View.PLAYING)
	_update_objective()


func _resume() -> void:
	if active_run.progression.offer_id != 0:
		_show_upgrade()
	elif active_run.party != null and active_run.party.waiting_for_choices():
		_show_waiting_for_party()
	else:
		_set_view(View.PLAYING)


func _track_fusion(key: StringName) -> void:
	if _view == View.UPGRADING and _shown_offer > 0 and active_run.progression.track(_shown_offer, key):
		_show_upgrade()
		fire_panel.show_recipes()


func _reroll() -> void:
	if _view == View.UPGRADING and _shown_offer != 0 and active_run.progression.reroll(_shown_offer):
		_show_upgrade()


func _show_upgrade() -> void:
	if upgrade_overlay.visible:
		PendingPress.cancel_in(upgrade_overlay)
	var progress := active_run.progression
	fire_panel.display(progress)
	if Config.Skills.Fusion.base(progress.offer_options[1]) != &"":
		fire_panel.show_recipes()
	$UI/UpgradeOverlay/Center.offset_right = -420 if progress.trees_enabled else 0
	_shown_offer = progress.offer_id
	upgrade_title.text = (Lang.t("遗物升级 · %d 级") if progress.free_offer else Lang.t("升至 %d 级")) % (progress.level + 1)
	if _guided_trial():
		upgrade_title.text += Lang.t(" · 选一张升级卡")
	for index in upgrade_cards.size():
		var option := progress.offer_options[index]
		var card := upgrade_cards[index]
		var rarity: String = Config.upgrade(option).get("rarity", "COMMON")
		card.add_theme_color_override("font_color", RARITY_COLORS[rarity])
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if progress.trees_enabled else TextServer.AUTOWRAP_OFF
		card.custom_minimum_size.y = 108 if progress.trees_enabled else 60
		card.text = _describe_upgrade(option)
		card.show()
	_set_view(View.UPGRADING)
	upgrade_cards[0].grab_focus()


func _show_waiting_for_party() -> void:
	_shown_offer = 0
	upgrade_title.text = Lang.t("等待队友选卡")
	for card in upgrade_cards:
		card.hide()
	_set_view(View.UPGRADING)


func _choose_upgrade(index: int) -> void:
	if _view != View.UPGRADING or _shown_offer == 0:
		return
	var option := active_run.progression.offer_options[index]
	if in_match:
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
	var rule := Config.upgrade(option)
	if Chapters.Codex.CARDS.has(option):
		return "%s · %s\n%s" % [Lang.t("图鉴技"), Lang.t(rule.name), Lang.t(rule.description)]
	if Chapters.CARDS.has(option):
		return "%s · %s\n%s" % [Lang.t("章节技"), Lang.t(rule.name), Lang.t(rule.description)]
	if Config.Skills.Fusion.base(option) != &"":
		var tier := Lang.t("传说进化") if rule.rarity == "LEGENDARY" else Lang.t("融合技")
		return "%s · %s\n%s" % [tier, Lang.t(rule.name), Lang.t(rule.description)]
	var key := Config.Skills.spell(option)
	if key != &"":
		var label := Lang.t("终极进化") if option == Config.Skills.TREES[key].back() else Lang.t(Config.Skills.LABELS[key])
		return "%s · %s\n%s" % [label, Lang.t(rule.name), Lang.t(rule.description)]
	if not rule.is_empty():
		var stacks := int(active_run.progression.upgrade_stacks.get(option, 0))
		var recall := Lang.t("点按「收灯」") if _use_touch else Lang.t("按空格收灯")
		var description := Lang.t(rule.description).replace("{recall}", recall)
		var title: String = Lang.t(rule.name)
		if active_run.setup.echo_trial and option in [&"upg_multicast", &"upg_split", &"upg_boomerang", &"upg_refract"]:
			title += Lang.t("（副法术）")
		var rarity := Lang.t(RARITY_LABELS[rule.rarity])
		if Lang.english and rule.rarity == "COMMON":
			rarity = "Common"
		return "%s · %s　%d/%d\n%s" % [rarity, title,
			stacks + 1, int(rule.maxStacks), description]
	match option:
		Progression.VITALITY:
			return Lang.t("活力\n最大生命 +10，回复 10")
		Progression.HASTE:
			return Lang.t("迅捷\n移动速度 +5%")
		Progression.REACH:
			return Lang.t("拾荒\n拾取半径 +0.12")
	return ""


func _refresh_upgrade(run: Run) -> void:
	if run == active_run and _view == View.UPGRADING:
		_show_upgrade()


func _return_to_menu() -> void:
	if in_match:
		lan.leave()
		return
	_unload_run()
	_set_view(View.MENU)


func _restart_run() -> void:
	if active_run.setup.weekly:
		if _view == View.RESULTS:
			_weekly_archive()
		elif _view == View.PAUSED:
			_retry_weekly()
		return
	if active_run.watch:
		_restart_watch(false)
		return
	var setup := active_run.setup
	if setup.journey:
		_trip_retry(false)
		return
	if in_match and lan.hosting:
		lan.start_match(setup.level_id)
		return
	_unload_run()
	if setup.lone_lamp:
		_start_run(RunSetup.new(RunSetup.MINE, -1, {}, Config.NORMAL, setup.frost_branch))
	else:
		_start_run(RunSetup.new(setup.level_id, -1, setup.selections, setup.difficulty_id, &"", setup.contract))


func _open_retry() -> void:
	if _view != View.RESULTS or active_run.practice:
		return
	if active_run.setup.weekly:
		if retry_button.visible:
			_retry_weekly()
		return
	if active_run.watch:
		_restart_watch(true)
		return
	if active_run.setup.journey:
		_trip_retry(true)
		return
	if active_run.setup.lone_lamp:
		_open_challenge()
		return
	if active_run.setup.difficulty_id != Config.EASY and not active_run.setup.fixed_trial:
		var pick := active_run.setup.selection_for(active_run.local_peer_id)
		retry_loadout.show_choices(_profile, pick.hero_id, pick.secondary_spell)
		_choose_charm(Charm.IDS.find(pick.get("charm", &"")), retry_charm)
	_retry_waiting = false
	_set_view(View.RETRY_SETUP)


func _cancel_retry() -> void:
	if _view == View.RETRY_SETUP and not _retry_waiting:
		_set_view(View.RESULTS)


func _confirm_retry() -> void:
	if _view != View.RETRY_SETUP or _retry_waiting:
		return
	var difficulty := active_run.setup.difficulty_id
	var pick := active_run.setup.selection_for(active_run.local_peer_id)
	if difficulty != Config.EASY and not active_run.setup.fixed_trial:
		pick = retry_loadout.selection()
		if active_run.level_id == RunSetup.WASTELAND:
			_choose_charm(retry_charm.selected, charm_menu)
			pick = RunSetup.player_pick(pick.hero_id, pick.secondary_spell, Charm.IDS[retry_charm.selected])
		_save_loadout(pick)
		menu_loadout.show_choices(_profile, pick.hero_id, pick.secondary_spell)
	if in_match:
		_retry_waiting = true
		_set_view(View.RETRY_SETUP)
		lan.confirm_rechallenge(pick)
		return
	var setup := RunSetup.new(active_run.setup.level_id, active_run.run_seed, {RunSetup.HOST_ID: pick}, difficulty,
		&"", active_run.setup.contract)
	setup.is_rechallenge = true
	var retry_pool := active_run.progression.chapter_pool
	var last_mastery := Mastery.count_text(active_run.level_id, active_run.stats) if not active_run.encounter_rules.is_empty() else ""
	var last_ember := active_run.beacon_ember.summary() if active_run.beacon_ember != null else ""
	_unload_run()
	_start_run(setup, retry_pool)
	_previous_ember = last_ember
	_previous_mastery = last_mastery


func _unload_run() -> void:
	_previous_mastery = ""
	_previous_ember = ""
	if active_run == null:
		return
	if active_run.watch and active_run.watch.mode == Watch.ENDLESS and active_run.outcome == Run.Outcome.ACTIVE:
		_record_watch(false)
	_save_playtest()
	cues.reset()
	touch_controls.clear_touches()
	run_container.remove_child(active_run)
	arrival_title.hide()
	run_hud.modulate.a = 1.0
	active_run.queue_free()
	active_run = null
	_shown_offer = 0
	_retry_waiting = false
	_playtest_saved = false


func _save_playtest() -> void:
	if _playtest_saved or active_run.is_replica:
		return
	if active_run.elapsed_ticks == 0 and active_run.outcome == Run.Outcome.ACTIVE:
		return
	_playtest_saved = PlaytestLog.write(active_run, profile_path)
	if not _playtest_saved:
		push_warning("Could not save the local playtest record.")


func _set_view(view: View) -> void:
	var previous := _view
	_picker_from_stamps = previous == View.STAMPS and view in [View.EXPEDITION, View.CHALLENGE]
	_view = view
	var editing_retry := view == View.RETRY_SETUP
	var easy := active_run != null and active_run.setup.difficulty_id == Config.EASY
	var show_overlay := view in [View.PAUSED, View.RESULTS, View.RETRY_SETUP]
	get_tree().paused = show_overlay or view in [View.WATCH, View.CAMP, View.EVENT, View.UPGRADING, View.CHALLENGE, View.EXPEDITION, View.STAMPS, View.CHAPTERS, View.CODEX]
	watch_panel.visible = view in [View.WATCH, View.CAMP]
	main_menu.visible = view in [View.WATCH, View.MENU, View.CHALLENGE, View.EXPEDITION, View.STAMPS, View.CHAPTERS, View.CODEX]
	event_panel.visible = view == View.EVENT
	event_button.hide()
	codex_panel.visible = view == View.CODEX
	chapters.visible = view == View.CHAPTERS
	var pending_map := view == View.RESULTS and active_run.map_save_failed
	chapter_return.visible = (view == View.RESULTS and not pending_map and not active_run.setup.weekly and not active_run.watch and not in_match and not active_run.setup.journey
		and active_run.setup.contract.is_empty() and not active_run.setup.lone_lamp and not active_run.setup.fixed_trial and not active_run.practice
		and active_run.outcome == Run.Outcome.WON)
	gear_return.visible = chapter_return.visible and easy and _profile.frost_unlocked
	var contract := _result_contract() if view == View.RESULTS and not pending_map else ""
	contract_return.visible = not contract.is_empty()
	if contract_return.visible:
		contract_return.text = (Lang.t("契约 · %s") % Lang.t(PlayerProfile.STAMPS[contract])
			if active_run.setup.contract.is_empty() else Lang.t("返回契约"))
	if chapter_return.visible:
		chapter_return.text = Lang.t("灯火之旅 · 普通") if easy else Lang.t("灯火之旅")
	book.visible = view == View.STAMPS
	itinerary.visible = view == View.EXPEDITION
	entrance.visible = view == View.MENU
	if _use_touch and (previous == View.MENU or view == View.MENU):
		# Expand the menu artwork on phones. Never change the battle camera's aspect.
		get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP_HEIGHT if entrance.visible else Window.CONTENT_SCALE_ASPECT_KEEP
	challenge_picker.visible = view == View.CHALLENGE
	run_hud.visible = not main_menu.visible and not (view == View.UPGRADING and fire_panel.visible)
	if view != View.PLAYING and arrival_title.visible:
		arrival_title.hide()
		run_hud.modulate.a = 1.0
	var guest := is_guest
	pause_button.visible = view == View.PLAYING and not guest
	return_button.visible = view == View.PLAYING
	touch_controls.set_playing(_use_touch and view == View.PLAYING, _use_touch and view in [View.UPGRADING, View.EVENT])
	overlay.visible = show_overlay
	watch_save.visible = pending_map
	upgrade_overlay.visible = view == View.UPGRADING
	resume_button.visible = view == View.PAUSED and not guest
	restart_button.visible = not guest and view in [View.PAUSED, View.RESULTS]
	restart_button.text = Lang.t("重新开始 · 新种子") if view == View.RESULTS and not active_run.practice else Lang.t("重新开始")
	overlay_summary.visible = view == View.RESULTS or (view == View.PAUSED and active_run.setup.journey)
	retry_button.visible = view == View.RESULTS and not active_run.practice
	retry_button.text = Lang.t("同种子换分支") if active_run != null and active_run.setup.lone_lamp else Lang.t("同种子再挑战")
	retry_details.visible = retry_button.visible or editing_retry
	retry_loadout.visible = editing_retry and not easy and not active_run.setup.fixed_trial
	retry_charm.visible = editing_retry and not easy and not active_run.setup.fixed_trial and active_run.level_id == RunSetup.WASTELAND
	retry_charm.disabled = _retry_waiting
	retry_loadout.set_editable(not _retry_waiting)
	confirm_retry_button.visible = editing_retry
	confirm_retry_button.disabled = _retry_waiting
	confirm_retry_button.text = Lang.t("开始再挑战")
	if _retry_waiting:
		confirm_retry_button.text = Lang.t("已确认 · 等待队友")
	elif editing_retry and in_match:
		confirm_retry_button.text = Lang.t("确认再挑战") if easy else Lang.t("确认装备")
	cancel_retry_button.visible = editing_retry and not _retry_waiting
	overlay_return.visible = not editing_retry or _retry_waiting
	overlay_return.text = Lang.t("退出房间") if in_match else Lang.t("返回菜单")
	if active_run != null and active_run.setup.journey:
		restart_button.text = Lang.t("重开远征 · 新种子")
		return_button.text = Lang.t("退出房间") if guest else Lang.t("远征菜单")
		if in_match:
			retry_button.visible = view == View.RESULTS and not guest
			if view == View.PAUSED:
				overlay_summary.text = Lang.t("合作远征没有段间存档") + (Lang.t("，房主离开将解散队伍") if not guest else "")
		elif view == View.PAUSED:
			overlay_summary.text = Lang.t("中途退出只保留上一个补给站") if active_run.setup.expedition.stage > 0 else Lang.t("第一段尚未到达补给站")
			overlay_return.text = Lang.t("退出至段间存档") if active_run.setup.expedition.stage > 0 else Lang.t("退出 · 不保存首段")
	else:
		return_button.text = Lang.t("返回菜单")
	if active_run != null and active_run.setup.weekly:
		restart_button.text = Lang.t("周挑战列表" if view == View.RESULTS else "重试本期")
		retry_button.text = Lang.t("重试本期")
		retry_details.visible = show_overlay
	if active_run != null and active_run.setup.contract != "":
		retry_details.visible = show_overlay
	var ember_summary := ""
	if view == View.RESULTS and active_run.beacon_ember != null:
		ember_summary = active_run.beacon_ember.summary()
	_actions.add_theme_constant_override("separation", _action_gap if ember_summary.is_empty() else 4)
	if retry_details.visible:
		var level_name: String = Lang.t(RunSetup.LEVEL_NAMES[active_run.setup.level_id])
		if active_run.setup.contract != "":
			level_name = Lang.t(PlayerProfile.STAMPS[active_run.setup.contract])
		if active_run.watch:
			level_name = Lang.t(Watch.TITLES[active_run.watch.mode])
		var difficulty_name: String = Lang.t(Config.DIFFICULTY_NAMES[active_run.setup.difficulty_id])
		retry_details.text = Lang.t("%s  ·  %s  ·  种子 %d") % [level_name, difficulty_name, active_run.run_seed]
		if not ember_summary.is_empty():
			retry_details.text += "\n" + Lang.t("本局  %s") % ember_summary
			if not _previous_ember.is_empty():
				retry_details.text += "\n" + Lang.t("上局  %s") % _previous_ember
		if active_run.setup.journey:
			var d := active_run.setup.expedition
			retry_details.text = Lang.t("第 %d 段  ·  %s  ·  种子 %d") % [d.stage + 1, level_name, d.seed]
		if view != View.PAUSED and not editing_retry and not active_run.events.summary().is_empty():
			retry_details.text += "\n" + active_run.events.summary()
		retry_details.add_theme_constant_override("line_spacing", 1)
		if retry_details.text.contains("\n"):
			retry_details.add_theme_font_size_override("font_size", 16)
		else:
			retry_details.remove_theme_font_size_override("font_size")
		if active_run.tide_trial:
			retry_details.text += Lang.t(" · 固定双冰")
		if editing_retry and easy:
			retry_details.text += Lang.t("\n守灯人 · 小火球")
	match view:
		View.MENU:
			var return_to_page := (previous in [View.WATCH, View.STAMPS, View.CHALLENGE]
				or (previous == View.EXPEDITION and itinerary.mode in ["message", "route"])) and entrance.page == "trials"
			entrance.open("trials" if return_to_page else "home")
		View.PAUSED:
			if not active_run.setup.journey:
				var summary := active_run.events.summary()
				if not active_run.encounter_rules.is_empty():
					overlay_summary.add_theme_font_size_override("font_size", 17)
					var key := String(active_run.level_id)
					var target := Lang.t("灯台精通 · %s  %s · 击败首领") % [Mastery.goal(key), Mastery.count_text(key, active_run.stats)]
					summary = target + "\n" + Mastery.tip(key) + ("" if summary.is_empty() else "\n" + summary)
				if active_run.patrol != null:
					summary += active_run.patrol.pause_text()
				overlay_summary.visible = not summary.is_empty()
				if overlay_summary.visible:
					overlay_summary.text = summary
			overlay_title.text = Lang.t("房主已暂停") if guest else Lang.t("已暂停")
			if guest:
				overlay_return.grab_focus()
			else:
				resume_button.grab_focus()
		View.RESULTS:
			var lines := overlay_summary.text.count("\n")
			var dense := lines >= 6 or not active_run.events.summary().is_empty() or not ember_summary.is_empty()
			var compact := lines + retry_details.text.count("\n") >= 8
			if compact:
				_actions.add_theme_constant_override("separation", 4)
			overlay_summary.add_theme_font_size_override("font_size", 14 if compact else (16 if dense else 18))
			overlay_summary.add_theme_constant_override("line_spacing", 1 if dense else 3)
			overlay_title.text = _result_title
			if pending_map:
				watch_save.grab_focus()
			elif retry_button.visible:
				retry_button.grab_focus()
			elif restart_button.visible:
				restart_button.grab_focus()
			else:
				overlay_return.grab_focus()
		View.RETRY_SETUP:
			overlay_title.text = Lang.t("同种子再挑战")
			if _retry_waiting:
				overlay_return.grab_focus()
			elif easy or active_run.setup.fixed_trial:
				confirm_retry_button.grab_focus()
			else:
				retry_loadout.hero_menu.grab_focus()


func _settle_map(result: Run.Outcome) -> Dictionary:
	var run := active_run
	if run.map_settled or run.practice:
		return {}
	var stats := {}
	if not in_match and run.progression.trees_enabled and run.setup.contract.is_empty() and String(run.level_id) in Chapters.ORDER:
		var fx := run.combat.elemental.skills
		stats = {"event_materials": run.events.materials, "ignite": fx.ignited, "freeze": fx.frozen, "chain": fx.longest_chain,
			"coals": run.fire_trail.ember_kills, "fire_build": run.progression.upgrade_stacks.has(Config.FireTree.ROOT)}
		if not run.encounter_rules.is_empty():
			stats.mastered = Mastery.complete(run.level_id, run.stats)
	var receipt := _profile.settle_map(run.setup, result == Run.Outcome.WON, run.elapsed_ticks,
		run.objective.lit_count > 0, stats)
	run.map_save_failed = receipt.is_empty()
	run.map_settled = not run.map_save_failed
	if run.map_save_failed:
		overlay_summary.text += "\n" + Lang.t("成绩未保存，重开或离开将丢失本次成绩")
	if not receipt.has("gain"):
		return receipt
	var key := String(run.level_id)
	var line := Lang.t(Chapters.Codex.ESSENCE[key]) + " +%d" % receipt.gain
	if receipt.new > 0:
		line += Lang.t(" · 图鉴新收录 %d") % receipt.new
	_add_censer(charm_menu)
	_add_censer(retry_charm)
	var parts := overlay_summary.text.split("\n")
	parts[1] += "    " + line
	overlay_summary.text = "\n".join(parts)
	return receipt


func _on_finished(result: Run.Outcome) -> void:
	_save_playtest()
	if active_run.setup.weekly:
		_finish_weekly(result)
		return
	if active_run.watch:
		_finish_watch(result == Run.Outcome.WON)
		return
	if active_run.setup.journey:
		if active_run.short_leg and result == Run.Outcome.WON:
			if in_match:
				lan.expedition.camp()
				return
			expedition.finish_leg(active_run)
			_set_view(View.EXPEDITION)
			itinerary.camp(expedition)
			return
		_end_expedition(result)
		return
	_finish_map(result)


func _mastery_review(result: Run.Outcome, receipt: Dictionary) -> String:
	var key := String(active_run.level_id)
	var count := Mastery.count_text(key, active_run.stats)
	if not _previous_mastery.is_empty():
		count = _previous_mastery + " → " + count
	if not Mastery.complete(key, active_run.stats):
		return Lang.t("精通 %s · %s") % [count, Mastery.tip(key)]
	count = Mastery.goal(key) + " " + count
	if result != Run.Outcome.WON:
		return Lang.t("精通 %s · 动作完成，还需通关") % count
	if active_run.map_save_failed:
		return Lang.t("精通 %s · 等待保存") % count
	var rank := int(_profile.mastery.get(key, 0))
	return Lang.t("精通 %s · 新纪录 %d/3" if receipt.has("mastery") else "精通 %s · 最佳 %d/3") % [count, rank]


func _finish_map(result: Run.Outcome) -> void:
	var seconds := floori(float(active_run.elapsed_ticks) / Engine.physics_ticks_per_second)
	var elapsed := _format_time(seconds)
	var boss_name := Lang.t("长夜司灯官") if active_run.city != null else Lang.t("守门兽")
	match result:
		Run.Outcome.WON:
			_result_title = boss_name + Lang.t("已击败") if active_run.full_level or active_run.city_lab != null else Lang.t("灯台已点亮")
			overlay_summary.text = Lang.t("胜利  %s\n击败  %d") % [elapsed, active_run.defeated_count]
		Run.Outcome.TIMED_OUT:
			_result_title = Lang.t("时间耗尽")
			var reason := boss_name + Lang.t("尚未击败") if active_run.boss_spawned else Lang.t("灯台尚未全部点亮")
			if active_run.city != null and not active_run.boss_spawned:
				reason = Lang.t("尚未点亮两区")
			if active_run.ferry != null and not active_run.boss_spawned:
				reason = Lang.t("渡口末台尚未点亮")
			overlay_summary.text = Lang.t("%s\n击败  %d") % [reason, active_run.defeated_count]
		Run.Outcome.DEFEATED:
			_result_title = Lang.t("战败")
			overlay_summary.text = Lang.t("生存  %s\n击败  %d") % [elapsed, active_run.defeated_count]
	if active_run.full_level:
		if active_run.city != null:
			var city := active_run.city
			var route := Lang.t("点亮 %d / 2") % active_run.objective.lit_count
			if city.locked_in():
				route = Lang.t("支援 ") + city.pair_text(city.remaining)
			overlay_summary.text += Lang.t("\n长夜灯城 · ") + route
		elif active_run.ferry != null:
			overlay_summary.text += Lang.t("\n断桥渡口 · %s") % _ferry_route_status()
			if active_run.ferry.beam.shots > 0:
				overlay_summary.text += Lang.t("\n塔楼射线 %d 次 · 打断冲锋 %d 次") % [
					active_run.ferry.beam.shots, active_run.ferry.beam.interrupts]
		else:
			overlay_summary.text += Lang.t("\n点亮灯台  %d / %d") % [
				active_run.objective.lit_count, active_run.objective.stations.size()]
		if not active_run.encounter_rules.is_empty():
			var rewards: Dictionary = active_run.stats.beacon_rewards
			overlay_summary.text += Lang.t("   ·   点灯 +%d 经验 / +%d 生命") % [rewards.xp, rewards.healing]
		if active_run.patrol != null and active_run.patrol.record.started > 0:
			var logbook := active_run.patrol.record
			overlay_summary.text += Lang.t("   ·   巡猎 %d/%d") % [logbook.won, logbook.started]
		var charm := active_run.health.charm
		var show_ember := active_run.beacon_ember != null and active_run.beacon_ember.carrier_id > 0
		var charm_line := ""
		if charm.id == Charm.CENSER:
			charm_line = Lang.t("\n余烬盏 · 触发 %d 次") % charm.uses
		elif charm.id != &"":
			charm_line = (Lang.t("\n铜漏 %d 次 · 抵挡 %d 伤害") if charm.id == Charm.COPPER
				else Lang.t("\n归途结 %d 次 · 吸取 %d 经验")) % [charm.uses, charm.total]
		overlay_summary.text += charm_line.replace("\n", "   ·   ") if show_ember else charm_line
		overlay_summary.text += "\n" + _spell_summary()
		if active_run.setup.lone_lamp:
			var boss_time := Lang.t("%.1f 秒") % active_run.boss_seconds() if active_run.boss_spawned else Lang.t("未进入")
			overlay_summary.text += Lang.t("\n命中 %d 次 · 首领战 %s · 生命 %d") % [
				active_run.combat.elemental.frost_hits, boss_time, active_run.health.current_health]
		elif active_run.setup.echo_trial:
			var fuse := active_run.combat.elemental.fuse
			var pair := Lang.t("留薪 %d") % fuse.pairs if active_run.progression.spell_level(Config.FIRE) > 0 else Lang.t("反应 %d") % active_run.combat.reaction_count
			overlay_summary.text += Lang.t("\n火线命中 %d · 回响 %d 次命中 %d · %s") % [fuse.hits, fuse.echoes, fuse.echo_hits, pair]
		elif not active_run.simple_mode:
			var compact := not active_run.encounter_rules.is_empty() or show_ember or charm.id != &"" or (active_run.ferry != null and active_run.ferry.beam.shots > 0)
			overlay_summary.text += (Lang.t(" · 反应 %d") if compact else Lang.t("\n元素反应  %d")) % active_run.combat.reaction_count
		if result == Run.Outcome.DEFEATED:
			var sources := {&"tower_beam": Lang.t("塔楼射线"), &"city": Lang.t("长夜司灯官与城区机关"), &"chaser": Lang.t("噬暗魔"), &"charger": Lang.t("影袭者"), &"gatekeeper": Lang.t("守门兽"),
				&"ranged_projectile": Lang.t("暗影射手弹体"), &"bomber": Lang.t("自爆灯蛾"), &"elite": Lang.t("精英·暗影重甲"), &"tide_shell": Lang.t("潮壳兵"), &"tide": Lang.t("盐场涨潮"),
				&"crab": Lang.t("抱灯蟹"), &"mirror": Lang.t("镜面侍从"), &"smith": Lang.t("拾骨匠")}
			overlay_summary.text += Lang.t("\n致命伤害  %s") % sources.get(active_run.defeat_source, Lang.t("怪物攻击"))
	var lesson: Node = active_run.city_lab if active_run.city_lab != null else active_run.surf_lab
	if lesson == null:
		lesson = active_run.ferry_lab if active_run.ferry_lab != null else active_run.mine_lab
	if lesson != null and active_run.setup.fixed_trial:
		overlay_summary.text += "\n" + lesson.summary()
		_set_view(View.RESULTS)
		return
	if active_run.setup.echo_trial:
		_set_view(View.RESULTS)
		return
	if active_run.tide_trial:
		var trail := active_run.combat.elemental.wake
		overlay_summary.text += Lang.t("\n冰痕命中 %d · 凝霜 %d · 返阵护盾 %d") % [
			trail.hits, trail.freezes + trail.boss_slows, active_run.health.shields_earned]
		_set_view(View.RESULTS)
		return
	var settlement := _settle_map(result)
	if not active_run.encounter_rules.is_empty():
		overlay_summary.text += "\n" + _mastery_review(result, settlement)
	var stamp: String = settlement.get("stamp", "")
	if not active_run.setup.contract.is_empty():
		var id := active_run.setup.contract
		if not stamp.is_empty():
			overlay_summary.text += "\n" + stamp
		if _profile.stamps.has(id):
			overlay_summary.text += "\n" + Lang.t("契约最佳 %.2f 秒") % (StampBook.centiseconds(_profile.stamps[id]) / 100.0)
		_set_view(View.RESULTS)
		return
	if result == Run.Outcome.WON and active_run.full_level and not active_run.simple_mode:
		var key := "lone_lamp" if active_run.setup.lone_lamp else String(active_run.level_id)
		var first := bool(settlement.get("first", false))
		if first and _profile.stamps.has(key) and key in Chapters.ORDER:
			var reward: Array = Chapters.CARDS[Chapters.card_for(key)]
			overlay_summary.text += "\n" + Lang.t("首通入池 · %s") % Lang.t(reward[1])
		if not stamp.is_empty():
			overlay_summary.text = overlay_summary.text.replace(Lang.t("胜利  ") + elapsed, Lang.t("胜利  ") + elapsed + "    ◆ " + stamp)
	var frost_unlocked: bool = settlement.get("frost", false)
	var hero_unlocked: bool = settlement.get("hero", false)
	if frost_unlocked:
		overlay_summary.text += Lang.t("\n已解锁副法术 · 霜针")
	if active_run.simple_mode and result == Run.Outcome.WON and _profile.frost_unlocked:
		overlay_summary.text += Lang.t("\n出战配置 → 普通难度可装备霜针")
	if hero_unlocked:
		var unlock := Lang.t("\n已解锁英雄 · 引雷师")
		overlay_summary.text += unlock.replace("\n", "   ·   ") if frost_unlocked else unlock
	if frost_unlocked or hero_unlocked:
		menu_loadout.show_choices(_profile, _profile.selected_hero, _profile.secondary_spell)
	_set_view(View.RESULTS)


func _end_expedition(result: Run.Outcome) -> void:
	if not in_match and active_run.map_settled:
		return
	var d := active_run.setup.expedition
	var ticks := active_run.elapsed_ticks
	var kills := active_run.defeated_count
	for record in d.history:
		ticks += int(record.ticks)
		kills += int(record.kills)
	_result_title = Lang.t("远征胜利") if result == Run.Outcome.WON else (Lang.t("远征超时") if result == Run.Outcome.TIMED_OUT else Lang.t("远征战败"))
	overlay_summary.text = Lang.t("%s → 潮汐盐场 → 长夜灯城\n总用时 %s   击败 %d   等级 %d\n%s") % [
		Lang.t(RunSetup.LEVEL_NAMES[StringName(d.route)]), _format_time(ticks / Engine.physics_ticks_per_second),
		kills, active_run.progression.level, _spell_summary()]
	if in_match:
		if result == Run.Outcome.WON:
			_profile.unlock_expedition()
			var stamp := _profile.award("trip_" + d.route, ticks)
			if not stamp.is_empty():
				overlay_summary.text += "\n" + stamp
		lan.expedition.phase = lan.expedition.Phase.RESULTS
	else:
		if result == Run.Outcome.WON:
			var receipt := _profile.settle_expedition(d.route, ticks)
			active_run.map_save_failed = receipt.is_empty()
			if active_run.map_save_failed:
				overlay_summary.text += "\n" + Lang.t("印章未保存。回菜单可从补给站重打末段，开始新远征会清除进度。")
			elif not receipt.stamp.is_empty():
				overlay_summary.text += "\n" + receipt.stamp
		# Keep both copies of the last camp until the stamp has been committed.
		if not active_run.map_save_failed:
			active_run.map_settled = true
			expedition.clear()
	_set_view(View.RESULTS)


func _update_objective() -> void:
	_update_level_hud()
	if active_run.setup.echo_trial or (active_run.elapsed_ticks % 10 == 0 and (
			active_run.progression.upgrade_stacks.has(&"volt_avatar") or active_run.progression.upgrade_stacks.has(&"wind_shield"))):
		_update_spells()
	if not active_run.setup.journey:
		return
	var d := active_run.setup.expedition
	var obj := active_run.objective
	var label: String = Lang.t(RunSetup.LEVEL_NAMES[active_run.level_id])
	objective_label.text = Lang.t("远征 %d/3  ·  %s  %s") % [d.stage + 1, label, _format_time(active_run.remaining_seconds())]
	if active_run.health.charm.id != &"":
		station_report.visible = true
		station_report.text = ("" if active_run.boss_spawned or active_run.salt != null else station_report.text + "\n") + active_run.health.charm.hint()
	if active_run.city != null and not active_run.boss_spawned:
		objective_label.get_parent().position.y = 138
	if not active_run.short_leg:
		return
	if active_run.elite_wave_started:
		objective_bar.hide()
		guide_arrow.hide()
		objective_hint.text = Lang.t("击败守关精英  ·  剩余 %d") % active_run.expedition_elites.size()
		if active_run.salt == null:
			ability_hint.text = Lang.t("清除两名精英后前往补给站")
			station_report.hide()
		elif active_run.salt.threatens(active_run._player.position):
			objective_hint.text = Lang.t("先上中央盐堤 · 再击败精英")
			_point_at(Vector3(active_run._player.position.x, 0, 0), true, true)
		if not active_run.expedition_elites.is_empty():
			var target := active_run._director.enemy_at(active_run.expedition_elites[0])
			if is_instance_valid(target) and (active_run.salt == null or not active_run.salt.threatens(active_run._player.position)):
				_point_at(target.position, false)
	elif active_run.mine != null:
		station_report.text = Lang.t("长廊灯 → 岔路灯 → 守关精英")
		if obj.station.locked:
			objective_hint.text = Lang.t("先点亮长廊灯") if obj.lit_count == 0 else Lang.t("前往中央岔路灯")
		if obj.lit_count > 0:
			ability_hint.text = Lang.t("在岔路灯阵外让弹体穿过灯芯")
	elif active_run.ferry != null:
		ability_hint.text = Lang.t("点亮末台后，击败东岸两名精英")
	elif active_run.salt != null:
		station_report.text = Lang.t("西灯 → 南北任选一灯 → 精英\n") + active_run.health.charm.hint()
		if obj.station.locked:
			objective_hint.text = Lang.t("先点亮西灯")


func _update_level_hud() -> void:
	if active_run.watch:
		var w := active_run.watch
		var left := w.pending.size() + active_run.enemy_count()
		var number := str(w.wave) if w.mode == Watch.ENDLESS else "%d/3" % w.wave
		objective_label.text = Lang.t(Watch.TITLES[w.mode]) + "   ·   " + Lang.t(Watch.PACKS[Watch.pack(w.wave)])
		objective_hint.text = Lang.t("第 %s 波  ·  剩余 %d") % [number, left]
		objective_bar.max_value = w.total
		objective_bar.value = w.total - left
		ability_hint.text = Lang.t(Watch.TIPS[w.trait_index()])
		objective_label.show()
		objective_hint.show()
		objective_bar.show()
		ability_hint.show()
		controls_hint.visible = not _use_touch
		station_report.hide()
		guide_arrow.hide()
		boss_hud.hide()
		return
	var objective := active_run.objective
	var guided := _guided_trial()
	var required := objective.required_ticks()
	var percent := floori(100.0 * objective.charged_ticks / required)
	var time_left := _format_time(active_run.remaining_seconds())
	var boss_stage := active_run.boss_spawned
	station_report.visible = active_run.full_level and not boss_stage
	if boss_stage:
		objective_label.text = Lang.t("决战   ·   %s") % time_left
	elif active_run.city != null:
		objective_label.text = Lang.t("长夜灯城  %d / 2   ·   %s") % [objective.lit_count, time_left]
	elif active_run.surf_lab != null:
		objective_label.text = "%s  %d / 2   ·   %s" % [Lang.t("盐场返阵"), objective.lit_count, time_left]
	elif active_run.salt != null:
		objective_label.text = Lang.t("潮汐盐场  %d / 3   ·   %s") % [objective.lit_count, time_left]
		var salt_parts := PackedStringArray()
		for altar in objective.stations:
			var mark := _station_arrow(altar.global_position) if not altar.lit else ""
			salt_parts.append("%s%s %d%%" % [mark, altar.display_name, floori(100.0 * altar.charged_ticks / required)])
		station_report.text = "  ·  ".join(salt_parts)
	elif active_run.ferry != null:
		objective_label.text = Lang.t("断桥渡口   ·   %s") % time_left
		station_report.text = _ferry_route_status()
	elif active_run.cavern != null:
		objective_label.text = Lang.t("烬火幽窟  %d / 3   ·   %s") % [objective.lit_count, time_left]
		var target := objective.stations[mini(objective.lit_count, 2)]
		var arrow := _station_arrow(target.global_position)
		station_report.text = "%s%s   %d%%" % [arrow, target.display_name, floori(100.0 * target.charged_ticks / required)]
	elif active_run.full_level:
		var label := Lang.t("熄风矿道") if active_run.mine != null else Lang.t("灯台")
		objective_label.text = "%s %d / %d   ·   %s" % [label, objective.lit_count, objective.stations.size(), time_left]
		var parts := PackedStringArray()
		for index in objective.stations.size():
			var charged := floori(100.0 * objective.stations[index].charged_ticks / required)
			var altar := objective.stations[index]
			var arrow := _station_arrow(altar.global_position) if not altar.lit else ""
			var station_name := altar.display_name if active_run.mine != null else Lang.t("%d号") % (index + 1)
			parts.append("%s%s %d%%" % [arrow, station_name, charged])
		station_report.text = "  ·  ".join(parts)
	elif not guided:
		objective_label.text = Lang.t("灯台 %d%%   ·   %s") % [percent, time_left]
	if active_run.health.charm.id != &"" and not active_run.setup.journey:
		station_report.visible = true
		station_report.text = ("" if boss_stage else station_report.text + "\n") + active_run.health.charm.hint()
	if not boss_stage and active_run.setup.contract != "":
		objective_label.text = Lang.t(PlayerProfile.STAMPS[active_run.setup.contract]) + "   ·   " + time_left
	objective_bar.max_value = required
	objective_bar.value = objective.charged_ticks
	var boss := active_run.boss
	boss_hud.visible = is_instance_valid(boss) and boss.health > 0
	if boss_hud.visible:
		var boss_name := Lang.t("守门兽 · 狂暴") if bool(boss.get("enraged")) else Lang.t("守门兽")
		if active_run.city != null:
			boss_name = Lang.t("长夜司灯官") + (Lang.t(" · 护甲") if boss.get("armored") else "")
		boss_label.text = "%s  %d / %d" % [boss_name, boss.health, boss.max_health]
		boss_bar.max_value = boss.max_health
		boss_bar.value = boss.health
	controls_hint.visible = not _use_touch and not guided
	objective_label.visible = not guided or _view == View.PLAYING
	objective_hint.visible = not guided
	if guided:
		_update_trial_guide(time_left, percent)
		return
	objective_bar.visible = not boss_stage
	guide_arrow.hide()
	if not active_run.full_level and (active_run.ferry_lab != null or active_run.surf_lab != null):
		var drill: Node = active_run.ferry_lab if active_run.ferry_lab != null else active_run.surf_lab
		var pos := active_run._player.position
		objective_hint.text = drill.progress_text()
		ability_hint.text = drill.hint(pos, _use_touch)
		touch_controls.set_carrying(objective.carrying)
		var waypoint: Vector3 = drill.guide_target(pos)
		if waypoint.is_finite() and waypoint.distance_to(pos) > 0.48:
			_point_at(waypoint, false, true)
		return
	if active_run.setup.level_id == RunSetup.MINE_LAB:
		var lab := active_run.mine_lab
		var player := active_run._player.position
		objective_hint.text = lab.progress_text()
		ability_hint.text = lab.hint(player, _use_touch)
		touch_controls.set_carrying(objective.carrying)
		var point := lab.guide_target()
		if point.is_finite():
			_point_at(point, false, true)
		return
	if active_run.city != null:
		_update_city_hud(percent)
		return
	if active_run.salt != null:
		_update_salt_hud(percent, required)
		var rally := active_run.surf_lab
		if rally != null and not boss_stage and rally.rally_active():
			var pos := active_run._player.position
			ability_hint.text = rally.hint(pos, _use_touch)
			guide_arrow.hide()
			var goal := rally.guide_target(pos)
			if goal.is_finite() and pos.distance_to(goal) > 0.48 and (active_run.salt.phase != Salt.Phase.WARNING or active_run.salt.threatens(pos)):
				_point_at(goal, true, true)
		if active_run.tide_trial:
			var life := active_run.health
			var tick := active_run.elapsed_ticks
			var trail := active_run.combat.elemental.wake
			spells_label.text = Lang.t("听潮人 · 霜径 + 霜针   凝霜 %d") % (trail.freezes + trail.boss_slows)
			station_report.visible = true
			station_report.text = ("" if boss_stage else station_report.text + "\n") + life.tide_hint(tick)
			if active_run.salt.phase == Salt.Phase.IDLE:
				ability_hint.text = Lang.t("沿路铺冰 · 同一目标再中霜针可冻结")
			elif active_run.salt.demonstration:
				ability_hint.text = Lang.t("无伤演示 · 引潮壳兵上中央盐堤开壳")
		return
	if boss_stage:
		objective_hint.text = Lang.t("击败守门兽") if boss_hud.visible else Lang.t("守门兽已击败")
		ability_hint.visible = boss_hud.visible
		ability_hint.text = Lang.t("侧移躲红线 · 远离落圈")
		if active_run.ferry != null and not active_run.simple_mode:
			var beam := active_run.ferry.beam
			if active_run.ferry.tower_cleared:
				objective_hint.text = Lang.t("塔楼已撤防 · 击败守门兽")
			elif beam.remaining > 0:
				objective_hint.text = Lang.t("橙线锁定 · %.1f 秒后发射") % (ceilf(10.0 * beam.remaining / Engine.physics_ticks_per_second) / 10.0)
				ability_hint.text = Lang.t("侧移出橙线 · 引冲锋进线")
			elif beam.shots == 0:
				ability_hint.text = Lang.t("首发在 2.5 秒 · 引冲锋进橙线")
			else:
				ability_hint.text = Lang.t("塔楼每 8 秒射击 · 可打断冲锋")
		if _use_touch:
			touch_controls.set_carrying(objective.carrying)
		# The standalone VBox retains the width of the previous three-station list.
		if objective_label.get_parent().size.x > 300.0:
			objective_label.get_parent().reset_size()
		return
	elif objective.lit:
		objective_hint.text = Lang.t("击败守门兽") if boss_hud.visible else Lang.t("灯台全部点亮")
	elif objective.carrying and in_match and _teammate_carries_lamp():
		objective_hint.text = Lang.t("队友持灯 · 一起前往灯台")
	elif objective.station.locked and (objective.near_station or objective.aligned):
		objective_hint.text = Lang.t("末台锁定 · 先点亮任一支线灯")
		if active_run.setup.contract == RunSetup.BANKS:
			objective_hint.text = Lang.t("末台锁定 · 先点亮两盏支线灯")
		if active_run.cavern != null:
			objective_hint.text = Lang.t("先点亮%s") % objective.stations[objective.lit_count].display_name
	elif active_run.ferry != null and objective.carrying and not objective.near_station:
		if active_run.ferry.both_banks and objective.lit_count < 2:
			objective_hint.text = _banks_hint()
		elif active_run.ferry.bridge_open or active_run.ferry.tower_cleared:
			var lane := Lang.t("吊桥") if active_run.ferry.bridge_open else Lang.t("浅滩")
			objective_hint.text = (Lang.t("前往渡口末台 · 空格放灯") if active_run._player.position.x > active_run.ferry.RIVER_HALF_WIDTH
				else Lang.t("沿%s过河 · 点亮渡口末台") % lane)
		else:
			objective_hint.text = Lang.t("桥头灯放下吊桥 · 塔下灯撤掉河滩射手")
	elif active_run.ferry != null and objective.carrying:
		objective_hint.text = Lang.t("空格 放灯 · %s") % objective.station.display_name
	elif objective.carrying:
		_update_station_hint(objective.station, objective.near_station)
	elif objective.charging:
		if active_run.ferry != null:
			objective_hint.text = Lang.t("%s %d%% · 空格收灯") % [objective.station.display_name, percent]
		else:
			objective_hint.text = Lang.t("留在金圈内充能 · 空格收灯")
	elif objective.aligned and objective.station.lit:
		objective_hint.text = Lang.t("此灯台已点亮 · 空格收灯")
	elif objective.aligned:
		objective_hint.text = Lang.t("回到金圈续充 · 空格收灯")
	else:
		objective_hint.text = Lang.t("灯台太远 · 空格收灯")
	if _use_touch:
		if not Lang.english:
			objective_hint.text = objective_hint.text.replace("空格 ", "空格")
		objective_hint.text = objective_hint.text.replace(Lang.t("空格收灯"), Lang.t("点按「收灯」")).replace(Lang.t("空格放灯"), Lang.t("点按「放灯」"))
		touch_controls.set_carrying(objective.carrying)
	_update_ability_hint(required)
	if active_run.full_level and active_run.ferry_lab != null and active_run.ferry.bridge_open:
		var drill := active_run.ferry_lab
		if drill._warning():
			ability_hint.text = Lang.t("冲锋锁定 · 侧移躲红线")
		elif drill._pad.visible:
			ability_hint.text = Lang.t("青圈引冲锋撞挡板 · 末台 +%d%%") % drill.break_percent


func _update_city_hud(percent: int) -> void:
	var city := active_run.city
	var obj := active_run.objective
	var battle := city.battle
	var panel := objective_label.get_parent() as Control
	var right_side := active_run._player.position.x < -5.8
	panel.position.x = run_hud.size.x - panel.size.x - 18 if right_side else 18.0
	panel.position.y = 80 if city.locked_in() else 172
	var action_hint := ""
	var beat := 0
	match battle.action:
		CityBattle.BELL:
			action_hint = Lang.t("波纹推开追兵 · 走缺口")
			if battle.elapsed < battle.warning:
				beat = 3 - floori(battle.progress() * 3)
				action_hint = Lang.t("钟声 %d · 走青色缺口") % beat
		CityBattle.BEAM: action_hint = Lang.t("侧移 · 引射线打断首领") if city.locked_in() else Lang.t("离开红线或躲到青墙后")
		CityBattle.ARMOR: action_hint = Lang.t("护甲减伤 30% · 随后拾火星")
		CityBattle.RECRUITS: action_hint = Lang.t("驿站援军 · 注意右下方")
		CityBattle.SWEEP: action_hint = Lang.t("横扫 · 绕到背后")
		CityBattle.MARK: action_hint = Lang.t("落印 · 离开红圈")
		CityBattle.REST:
			if battle.smith_position.is_finite():
				action_hint = Lang.t("击败护甲工 · 解除重甲减伤")
	cues.update_bell(beat)
	touch_controls.set_carrying(obj.carrying)
	ability_hint.visible = _view == View.PLAYING
	objective_hint.visible = ability_hint.visible
	if not ability_hint.visible:
		return
	if active_run.city_lab != null and not active_run.full_level:
		var drill := active_run.city_lab
		var pos := active_run._player.position
		objective_hint.text = drill.progress_text(pos)
		ability_hint.text = drill.hint(pos, _use_touch, action_hint)
		station_report.visible = true
		station_report.text = drill.details()
		if not obj.carrying and obj.aligned and not obj.charging and not obj.station.lit and not city.locked_in():
			_point_at(obj.lamp.global_position, false)
		return
	if city.locked_in():
		objective_hint.text = Lang.t("支援 · ") + city.pair_text(city.remaining)
		ability_hint.text = action_hint if not action_hint.is_empty() else Lang.t("击败中央的长夜司灯官")
		if active_run.city_lab != null:
			var lab := active_run.city_lab
			ability_hint.text = lab.hint(active_run._player.position, _use_touch, action_hint)
			if action_hint.is_empty():
				objective_hint.text = Lang.t("我方 %s") % lab.ally_pair()
		if battle.interrupted:
			ability_hint.text = Lang.t("射线命中 · 司灯官被打断")
		if panel.size.x > 300:
			panel.reset_size()
		return
	var place := Lang.t("点按「放灯」") if _use_touch else Lang.t("空格放灯")
	var recall := Lang.t("点按「收灯」") if _use_touch else Lang.t("空格收灯")
	var near := -1
	var distance := INF
	var marks := PackedStringArray()
	for i in City.DISTRICTS.size():
		var station := obj.stations[i]
		var gap := active_run._player.position.distance_to(station.position)
		if not station.lit and gap < distance:
			near = i
			distance = gap
		var status: String = Lang.t("已断") if station.lit else Lang.t(City.SUPPORT[i])
		marks.append(City.DIRECTIONS[i] + Lang.t(City.DISTRICTS[i]) + " " + status)
	station_report.text = "%s   %s\n%s   %s" % [marks[0], marks[1], marks[2], marks[3]]
	var preview := city.preview()
	var name_text := obj.station.display_name
	if obj.carrying:
		objective_hint.text = Lang.t("任选两区 · 点亮切断支援") if obj.lit_count == 0 else Lang.t("再选一区 · 放灯预览决战")
		if in_match and _teammate_carries_lamp():
			ability_hint.text = Lang.t("队友持灯 · 一起入阵")
		else:
			ability_hint.text = "%s · %s" % [Lang.t(City.DISTRICTS[near]), place] if obj.near_station else Lang.t("走到灯台旁 · ") + place
		objective_bar.value = obj.stations[near].charged_ticks
	elif not obj.aligned:
		objective_hint.text = Lang.t("未对准灯台 · ") + recall
		ability_hint.text = Lang.t("靠近城区灯台后再放灯")
	elif obj.station.lit:
		objective_hint.text = name_text + Lang.t("支援已切断")
		ability_hint.text = recall + Lang.t(" · 再选一区")
	elif not preview.is_empty():
		objective_hint.text = Lang.t("决战预览 · ") + city.pair_text(preview)
		var charge := "%s %d%%" % [name_text, percent] if obj.charging else Lang.t("回阵续充")
		ability_hint.text = charge + " · " + recall + Lang.t("可改选")
	else:
		objective_hint.text = "%s %d%% · %s" % [name_text, percent, Lang.t("充能中") if obj.charging else Lang.t("回阵续充")]
		ability_hint.text = Lang.t("点亮后切断") + Lang.t(City.SUPPORT[obj.stations.find(obj.station)])
	if active_run.city_lab != null:
		if obj.carrying and not obj.near_station:
			ability_hint.text = active_run.city_lab.hint(active_run._player.position, _use_touch, "")
		elif not obj.carrying and obj.charging and preview.is_empty():
			ability_hint.text = active_run.city_lab.hint(active_run._player.position, _use_touch, "")
	if not action_hint.is_empty():
		if obj.charging and preview.is_empty():
			ability_hint.text = action_hint
		else:
			station_report.text = action_hint
	if not obj.carrying and obj.aligned and not obj.charging and not obj.station.lit:
		_point_at(obj.lamp.global_position, false)


func _update_salt_hud(percent: int, required: int) -> void:
	var salt := active_run.salt
	var actor := active_run._player
	var objective := active_run.objective
	var altar := objective.station
	var boss := active_run.boss_spawned
	var hz := Engine.physics_ticks_per_second
	var seconds := ceili(float(salt.ticks_left) / hz)
	var region := Lang.t("北") if salt.side == Salt.NORTH else Lang.t("南")
	var retreat := Lang.t("↓ 向下") if salt.side == Salt.NORTH else Lang.t("↑ 向上")
	var place := Lang.t("点按「放灯」") if _use_touch else Lang.t("按空格放灯")
	var recall := Lang.t("点按「收灯」") if _use_touch else Lang.t("按空格收灯")
	var danger := salt.threatens(actor.position)
	var light := altar.display_name
	var left := ceili(float(required - altar.charged_ticks) / hz)
	touch_controls.set_carrying(objective.carrying)
	ability_hint.visible = _view == View.PLAYING
	objective_hint.visible = ability_hint.visible
	if not ability_hint.visible:
		return
	if salt.phase == Salt.Phase.IDLE:
		ability_hint.text = Lang.t("先点西灯看演示 · 中央盐堤可避潮") if altar == objective.stations[Salt.WEST] else Lang.t("低地交替涨潮 · 中央盐堤可避潮")
		if salt.reverse_tide:
			ability_hint.text = Lang.t("逆流 · 首潮方向对调，中央盐堤避潮")
	elif boss and actor.position.x >= Salt.EAST:
		ability_hint.text = Lang.t("东台避潮 · 侧移躲红线和落圈")
	elif salt.demonstration:
		ability_hint.text = Lang.t("无伤演示 · 白色箭头指向高地")
	elif salt.phase == Salt.Phase.CALM:
		ability_hint.text = Lang.t("平潮 · %d 秒后%s区预警") % [seconds, region]
	elif salt.phase == Salt.Phase.WARNING:
		ability_hint.text = Lang.t("%s区 %d 秒后涨潮 · %s") % [region, seconds, Lang.t("即将淹没") if danger else Lang.t("当前安全")]
	else:
		ability_hint.text = Lang.t("%s区淹没 · %d 秒后退潮") % [region, seconds]
	if danger:
		var escape_ticks := ceili((absf(actor.position.z) - Salt.BANK + 0.35) * hz / actor.move_speed)
		var safe_time := (salt.phase == Salt.Phase.WARNING and objective.charging
			and required - altar.charged_ticks + escape_ticks < salt.ticks_left)
		if safe_time:
			objective_hint.text = Lang.t("还差 %d 秒 · 可先点亮再撤") % left
		else:
			objective_hint.text = Lang.t("%s上高地 · %s") % [retreat, Lang.t("每秒受伤 6 点") if salt.phase == Salt.Phase.FLOOD else Lang.t("进度保留")]
		var refuge := Vector3(actor.position.x, 0, signf(actor.position.z) * (Salt.BANK - 0.35))
		_point_at(refuge, true, true)
	elif boss:
		objective_hint.text = Lang.t("击败守门兽") if boss_hud.visible else Lang.t("守门兽已击败")
	elif not altar.lit and salt.threatens(altar.position) and (objective.carrying or objective.aligned):
		if objective.carrying:
			objective_hint.text = Lang.t("%s有潮 · 退潮后再放灯") % light
		elif altar.submerged:
			objective_hint.text = Lang.t("%s暂停在 %d%% · 留在高地") % [light, percent]
		else:
			objective_hint.text = Lang.t("%s即将淹没 · 在高地等退潮") % light
	elif objective.carrying:
		if in_match and _teammate_carries_lamp():
			objective_hint.text = Lang.t("队友持灯 · 一起前往%s") % light
		elif objective.near_station:
			objective_hint.text = "%s · %s" % [light, place]
		else:
			objective_hint.text = Lang.t("前往%s · %s") % [light, place]
			_point_at(altar.global_position, false)
	elif not objective.aligned:
		objective_hint.text = Lang.t("未对准灯台 · %s") % recall
	elif altar.lit:
		objective_hint.text = Lang.t("%s已亮 · %s") % [light, recall]
	elif objective.charging:
		objective_hint.text = Lang.t("%s充能中 · 还差 %d 秒") % [light, left]
	else:
		objective_hint.text = Lang.t("返回%s · 从 %d%% 续充") % [light, percent]
		_point_at(objective.lamp.global_position, false)
	if boss and objective_label.get_parent().size.x > 300:
		objective_label.get_parent().reset_size()


func _guided_trial() -> bool:
	return active_run.simple_mode and active_run.setup.level_id == RunSetup.TRIAL and not in_match


func _update_trial_guide(time_left: String, percent: int) -> void:
	var objective := active_run.objective
	var progress := active_run.progression
	var player := active_run._player.position
	_easy_has_moved = _easy_has_moved or player.distance_squared_to(_easy_start_position) >= 1.0
	touch_controls.set_carrying(objective.carrying)
	ability_hint.visible = _view == View.PLAYING and not objective.lit
	if not ability_hint.visible:
		objective_bar.hide()
		guide_arrow.hide()
		return

	# A direct approach or a partially charged lamp takes priority over the suggested route.
	var lamp_stage := (objective.near_station or objective.charged_ticks > 0
		or not objective.carrying or progress.level > 1)
	objective_bar.visible = lamp_stage
	objective_label.text = (Lang.t("灯台 %d%%   ·   %s") % [percent, time_left] if lamp_stage
		else Lang.t("三分钟试玩   ·   %s") % time_left)
	var target: Node3D
	if objective.charging:
		ability_hint.text = Lang.t("在金圈内绕行充能 · 躲开守卫")
	elif objective.aligned:
		ability_hint.text = Lang.t("回到金圈续充 · 离阵保留充能进度")
		target = objective.lamp
	elif not objective.carrying:
		ability_hint.text = Lang.t("灯没放在灯台上 · ") + (Lang.t("点按「收灯」") if _use_touch else Lang.t("按空格收灯"))
	elif objective.near_station:
		ability_hint.text = (Lang.t("点按「放灯」") if _use_touch else Lang.t("按空格放灯")) + Lang.t(" · 在这里充能")
	elif lamp_stage:
		ability_hint.text = Lang.t("跟着金色箭头走到灯台")
		target = objective.station
	elif progress.get_child_count() > 0:
		target = progress.get_child(0) as Node3D
		for index in range(1, progress.get_child_count()):
			var drop := progress.get_child(index) as Node3D
			if player.distance_squared_to(drop.position) < player.distance_squared_to(target.position):
				target = drop
		ability_hint.text = Lang.t("靠近绿色经验晶体 · 还差 %d 点升级") % (progress.experience_needed() - progress.experience)
	elif not _easy_has_moved:
		ability_hint.text = (Lang.t("拖动左侧摇杆") if _use_touch else Lang.t("WASD 移动")) + Lang.t(" · 小火球自动攻击")
	elif progress.experience > 0:
		ability_hint.text = Lang.t("绕圈捡绿色晶体 · 已得 %d 点经验，还差 %d 点升级") % [
			progress.experience, progress.experience_needed() - progress.experience]
	else:
		ability_hint.text = Lang.t("绕圈移动 · 和追兵拉开距离")
	guide_arrow.visible = target != null
	if target != null:
		_point_at(target.global_position, not lamp_stage)


func _point_at(point: Vector3, crystal: bool, directional: bool = false) -> void:
	var camera := get_viewport().get_camera_3d()
	var target := camera.unproject_position(point)
	var origin := camera.unproject_position(active_run._player.global_position)
	var arrow := target + Vector2.UP * (40.0 if crystal else 64.0)
	var size := run_hud.size
	var safe := Rect2(24, 90, size.x - 48, size.y - 174)
	guide_arrow.show()
	guide_arrow.rotation = 0.0
	if directional or not safe.has_point(arrow) or (arrow.x < 360 and arrow.y < 190) or (_use_touch and arrow.y > size.y - 200):
		var direction := origin.direction_to(target)
		arrow = origin + direction * 64.0
		guide_arrow.rotation = Vector2.DOWN.angle_to(direction)
	guide_arrow.position = arrow
	arrow_tip.color = Color("#75ffbb") if crystal else Color("#ffcf65")


func _banks_hint() -> String:
	if active_run.ferry.bridge_open:
		return Lang.t("还需点亮塔下灯")
	if active_run.ferry.tower_cleared:
		return Lang.t("还需点亮桥头灯")
	return Lang.t("先点亮桥头灯和塔下灯")


func _ferry_route_status() -> String:
	var ferry := active_run.ferry
	var bridge := Lang.t("吊桥已放下") if ferry.bridge_open else Lang.t("吊桥收起")
	var tower := Lang.t("塔楼已撤防") if ferry.tower_cleared else Lang.t("塔楼火线")
	return "%s · %s" % [bridge, tower]


func _update_ability_hint(required: int) -> void:
	ability_hint.visible = not active_run.practice
	if not ability_hint.visible:
		return
	if active_run.setup.difficulty_id == Config.EASY:
		_update_easy_hint(required)
		return
	var actor := active_run._player
	var crossing := active_run.fireflies
	if crossing != null and crossing.visible:
		ability_hint.text = crossing.hint()
		if crossing.guiding(actor.position):
			if crossing.step < 2:
				objective_hint.text = Lang.t("引萤过桥 · 持灯前进")
			guide_arrow.hide()
			if actor.position.distance_to(crossing.target()) > 0.6:
				_point_at(crossing.target(), false, true)
		return
	if active_run.beacon_ember != null:
		var encounter_hint := active_run.beacon_ember.hint(actor.position)
		if active_run.beacon_ember.return_to_lamp():
			_point_at(active_run.objective.lamp.global_position, false, true)
		if not encounter_hint.is_empty():
			ability_hint.text = encounter_hint
			return
	if active_run.mine != null and not active_run.boss_spawned:
		var objective := active_run.objective
		var gallery_lit := objective.stations[active_run.MineArena.GALLERY].lit
		if not active_run.progression.has_projectile():
			ability_hint.text = (Lang.t("把灯放在两群敌人之间 · 闪电链可借灯芯中继") if active_run.objective.carrying
				else Lang.t("灯芯中继 · 闪电链断开时可跳到灯的另一侧"))
		elif not gallery_lit and active_run.setup.frost_branch == Branch.SHUTTLE:
			ability_hint.text = Lang.t("冰梭 · 沿矿轨把追兵排成一线")
		elif not gallery_lit and active_run.setup.frost_branch == Branch.HAIL:
			ability_hint.text = Lang.t("霰雨 · 拉开距离让扇面覆盖两翼")
		elif not gallery_lit:
			ability_hint.text = (Lang.t("沿矿轨把追兵排成一线 · 霜针可穿透") if active_run.progression.spell_level(Config.ICE) > 0
				else Lang.t("点亮长廊灯 · 解锁本局圣光折射"))
		elif not objective.carrying and active_run.mine.is_junction_socket(objective.lamp.position):
			_update_junction_hint(required)
		elif not objective.stations[active_run.MineArena.JUNCTION].lit and actor.position.x < 5.4:
			ability_hint.text = Lang.t("中央灯位可充能 · 两侧蓝绿圆环可试折射") if objective.carrying else Lang.t("收灯后前往岔路中央")
		else:
			ability_hint.text = Lang.t("点亮矿穴末灯 · 三台点亮后迎战守门兽")
		return
	var ferry := active_run.ferry
	if (ferry != null and ferry.bridge_open and ferry.bridge_shield.active and not active_run.boss_spawned
			and actor.position.distance_squared_to(ferry.bridge_shield.position) < 18.0):
		ability_hint.text = Lang.t("绕到挡板侧后方，或引冲锋沿红线撞碎挡板")
		return
	if active_run.setup.contract == RunSetup.BANKS and active_run.objective.lit_count < 2:
		ability_hint.text = _banks_hint() if objective_hint.text != _banks_hint() else Lang.t("支线双灯解锁末台")
		return
	if active_run.setup.contract == RunSetup.VIGIL and not active_run.boss_spawned:
		ability_hint.text = Lang.t("裂壳精英 · 每 2 秒转向，绕到青色背面")
		return
	if ferry != null:
		ability_hint.text = Lang.t("塔下灯已亮 · 决战无射线") if ferry.tower_cleared else Lang.t("留塔可借射线断冲锋 · 点塔下灯可撤防")
		return
	var relief := active_run.station_relief
	if not relief.is_empty() and active_run.objective.charging and active_run.objective.charged_ticks * 4 >= required * 3:
		var final_station := active_run.objective.lit_count + 1 == active_run.objective.stations.size()
		if active_run.health.current_health * 2 <= active_run.health.max_health:
			var bonus := Lang.t("并护身") if final_station else ""
			ability_hint.text = Lang.t("半血及以下 · 圈内点亮回血 %d%s") % [int(relief.heal), bonus]
			return
		if final_station:
			ability_hint.text = Lang.t("末灯点亮时留在圈内 · 获得短暂护身")
			return
	var tick := active_run.elapsed_ticks
	var trail := active_run.fire_trail
	if (trail and trail.first_field_tick >= 0 and tick - trail.first_field_tick < 3 * Engine.physics_ticks_per_second
			and active_run.objective.carrying and not active_run.boss_spawned and not trail.fields.is_empty()):
		ability_hint.text = (Lang.t("绕回火圈 · 引怪踩余烬") if active_run.progression.fire_growth
			and not active_run.progression.upgrade_stacks.has(Config.FireTree.SPREAD) else Lang.t("引怪踩余焰 · 燃烧怪倒下可传火"))
		return
	var pulse_start := active_run.combat.elemental.first_pulse_tick
	if (pulse_start >= 0 and tick - pulse_start < 3 * Engine.physics_ticks_per_second
			and active_run.objective.carrying and not active_run.boss_spawned):
		ability_hint.text = Lang.t("持续电击 · 绕圈让追兵靠近电圈边缘")
		return
	if actor.hero_id == Heroes.LAMPLIGHTER:
		ability_hint.text = Lang.t("阵灯推波 · 在圈内等充能过半") if active_run.objective.charged_ticks * 2 < required else Lang.t("阵灯推波 · 本台已过半")
	elif actor.hero_id == Heroes.THUNDERCALLER:
		ability_hint.text = (Lang.t("灯芯中继 · 放灯后可用") if active_run.objective.carrying
			else Lang.t("灯芯中继 · 闪电链断开时借灯续接"))
	elif tick < actor.boost_until_tick:
		ability_hint.text = Lang.t("跨圈加速 · 生效中")
	elif tick < actor.boost_ready_tick:
		var seconds := ceili(float(actor.boost_ready_tick - tick) / Engine.physics_ticks_per_second)
		ability_hint.text = Lang.t("跨圈加速 · %d 秒后就绪") % seconds
	else:
		ability_hint.text = Lang.t("跨圈加速 · 放下阵灯后穿越金圈")


func _update_junction_hint(required: int) -> void:
	var objective := active_run.objective
	var station := objective.stations[active_run.MineArena.JUNCTION]
	var percent := floori(100.0 * station.charged_ticks / required)
	var inside := objective.contains(active_run._player.position)
	var recall := Lang.t("点按「收灯」") if _use_touch else Lang.t("按空格收灯")
	var refracted := objective.placement_refracted
	if not objective.aligned or station.lit:
		objective_hint.text = Lang.t("岔路灯已点亮") if station.lit else Lang.t("支路灯位仅折射 · 中央灯台可充能")
		if refracted:
			ability_hint.text = Lang.t("已折射 · %s换灯位") % recall
		else:
			ability_hint.text = Lang.t("可退到圈外试折射 · %s换位") % recall if inside else Lang.t("让弹体穿过灯芯 · %s换位") % recall
	elif inside:
		objective_hint.text = Lang.t("留在金圈充能 · 岔路灯 %d%%") % percent
		ability_hint.text = Lang.t("已折射 · 正在续充") if refracted else Lang.t("也可沿矿轨退圈试折射 · 进度保留")
	elif objective.charging:
		objective_hint.text = Lang.t("队友正在守阵 · 岔路灯 %d%%") % percent
		ability_hint.text = Lang.t("已折射 · 可回阵支援") if refracted else Lang.t("圈外施法穿过灯芯可折射")
	else:
		objective_hint.text = Lang.t("已折射 · 回到金圈从 %d%% 续充") % percent if refracted else Lang.t("回到金圈可从 %d%% 续充") % percent
		ability_hint.visible = not refracted
		if not refracted:
			ability_hint.text = Lang.t("也可在圈外等弹体穿过灯芯")

	if active_run.mine_lab != null and not station.lit and inside and not refracted:
		ability_hint.text = Lang.t("也可出圈折射 · 进度保留 · 每晶 +%d%%") % active_run.mine_lab.bonus_percent


func _update_easy_hint(required: int) -> void:
	var objective := active_run.objective
	_easy_has_moved = _easy_has_moved or active_run._player.position.distance_squared_to(_easy_start_position) >= 1.0
	if active_run.boss_spawned:
		ability_hint.text = Lang.t("绕着守门兽移动 · 红线出现时向两侧躲开")
	elif objective.lit:
		ability_hint.visible = false
	elif objective.charging:
		ability_hint.text = (Lang.t("在金圈内绕开守卫") if objective.charged_ticks * 2 >= required
			else Lang.t("可以在金圈内绕行充能"))
	elif objective.aligned and not objective.station.lit:
		ability_hint.text = Lang.t("离开金圈会保留充能进度")
	elif objective.carrying and objective.near_station and not objective.station.locked:
		ability_hint.text = Lang.t("放灯后留在金圈内充能")
	elif not _easy_has_moved or active_run.elapsed_ticks < 3 * Engine.physics_ticks_per_second:
		var movement := Lang.t("左侧摇杆移动") if _use_touch else Lang.t("WASD 移动")
		ability_hint.text = Lang.t("%s · 小火球自动攻击附近敌人") % movement
	elif active_run.defeated_count == 0:
		ability_hint.text = Lang.t("绕圈移动 · 与怪物保持距离")
	elif active_run.progression.level == 1:
		ability_hint.text = Lang.t("靠近绿色经验晶体即可拾取")
	else:
		ability_hint.text = Lang.t("绕开怪群 · 接近灯台再放灯")


func _teammate_carries_lamp() -> bool:
	var carrier := active_run.replica_lamp_carrier if is_guest else active_run.party.carrier
	return carrier != multiplayer.get_unique_id()


func _update_station_hint(station: Node3D, near: bool) -> void:
	objective_hint.text = Lang.t("空格 放灯充能") if near else Lang.t("前往灯台 · 空格放灯")
	var arrow := _station_arrow(station.global_position)
	if not arrow.is_empty():
		objective_hint.text = Lang.t("%s %s · 空格放灯") % [arrow, station.display_name]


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
	var title := Lang.t("残灯") if active_run.health.last_light_ready else Lang.t("生命")
	health_label.text = Lang.t("生命耗尽") if current == 0 else "%s  %d / %d" % [title, current, maximum]
	health_label.modulate = Color("#ffdb8d") if active_run.health.last_light_ready else Color.WHITE
	if current == 0 and in_match and active_run.outcome == Run.Outcome.ACTIVE:
		health_label.text = Lang.t("倒地 · 等待救援")


func _on_enemy_died(_entity_id: int, _ground_position: Vector3) -> void:
	defeated_label.text = Lang.t("击败  %d") % active_run.defeated_count


func _update_experience() -> void:
	var progress := active_run.progression
	var needed := progress.experience_needed()
	xp_label.text = Lang.t("%d 级   %d / %d") % [progress.level, progress.experience, needed]
	xp_bar.max_value = needed
	xp_bar.value = progress.experience
	_update_spells()


func _update_spells() -> void:
	if active_run.setup.echo_trial:
		var secondary := Lang.t("火矢") if active_run.progression.spell_level(Config.FIRE) > 0 else Lang.t("霜针")
		active_run.combat.elemental.fuse.update_preview()
		spells_label.text = Lang.t("引火索＋%s · %s") % [secondary, active_run.combat.elemental.fuse.hint()]
		return
	var skills := active_run.combat.elemental.skills
	var indicators := PackedStringArray()
	if skills.owned.has(&"volt_avatar"):
		indicators.append(Lang.t("电能 %d%%") % floori(skills.charge * 100.0 / 12.0))
	if skills.owned.has(&"wind_shield"):
		indicators.append(Lang.t("风盾就绪") if skills.shield else Lang.t("风盾 %ds") % ceili(float(skills._shield_wait) / skills.hz))
	if not indicators.is_empty():
		spells_label.text = "   ·   ".join(indicators)
		return
	spells_label.text = _spell_summary()
	if active_run.combat.reaction_count > 0:
		spells_label.text += Lang.t("   反应 %d") % active_run.combat.reaction_count


func _spell_summary() -> String:
	if active_run.setup.journey:
		var d := active_run.setup.expedition
		var main: String = Lang.t(Config.spell(Heroes.definition(active_run._player.hero_id).primary_spell).name)
		var secondary := "" if d.secondary == "" else " + " + String(Lang.t(Config.spell(d.secondary).name))
		return main + (" · " + Lang.t(Trip.NAMES[d.branch]) if d.branch != "stock" else "") + secondary + ("  /  " + Lang.t(Trip.NAMES[d.charm]) if d.charm != "" else "")
	if active_run.setup.lone_lamp:
		return Lang.t("孤灯  ·  巡夜人  ·  霜针 / ") + Lang.t(Branch.NAMES[active_run.setup.frost_branch])
	if active_run.setup.difficulty_id == Config.EASY:
		return Lang.t("守灯人  ·  小火球")
	var progress := active_run.progression
	var equipped := PackedStringArray()
	for spell in progress.equipped_spells():
		equipped.append(Lang.t(Config.spell(spell).name))
	var hero_name: String = Lang.t(Heroes.definition(active_run._player.hero_id).name)
	return hero_name + "  ·  " + " + ".join(equipped)
