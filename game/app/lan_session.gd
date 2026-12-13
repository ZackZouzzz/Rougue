extends Node

const Run = preload("res://game/run/run.gd")
const Snapshot = preload("res://game/run/coop_snapshot.gd")
const Config = preload("res://game/content/combat_config.gd")
const RunSetup = preload("res://game/run/run_setup.gd")
const PORT := 28721
const DISCOVERY_PORT := 28722
const DISCOVERY_TAG := "ROUGUE-LAN-24"
const Expedition = preload("res://game/app/party_expedition.gd")
var expedition := Expedition.new()
var _start_expedition: Button
var _charm_menu := OptionButton.new()
const LEVELS := [RunSetup.TRIAL, RunSetup.WASTELAND, RunSetup.FERRY, RunSetup.MINE, RunSetup.SALT, RunSetup.CITY, RunSetup.CAVERN, RunSetup.SALT_LAB,
	RunSetup.ECHO_FIELD, RunSetup.ECHO_MINE, RunSetup.ECHO_FIELD_ICE, RunSetup.ECHO_MINE_ICE]
const SERVER_ID := RunSetup.HOST_ID
const SNAPSHOT_INTERVAL := 1.0 / 15.0
# Leave room for RPC and ENet headers. A lost part drops just that simulation frame.
const PART_BYTES := 1100
var _part_frame := -1
var _parts := PackedByteArray()
const CHOICE_SECONDS := 15.0

var app: Node
var in_match := false
var guest := false
var hosting := false
var _epoch := 0
var _network: ENetMultiplayerPeer
var peer_selections: Dictionary[int, Dictionary] = {}
var _retry_picks: Dictionary[int, Dictionary] = {}
var _snapshot := Snapshot.new()
var _snapshot_elapsed := 0.0
var _discovery_elapsed := 0.0
var _choice_elapsed := 0.0
var _submitted_offer := 0
var _frame_number := 0
var _last_frame_received := -1
var _control_sent: Dictionary[int, Array] = {}
var _lobby: Control
var _connection_controls: VBoxContainer
var _address: LineEdit
var _status: Label
var _copy_address: Button
var _difficulty_menu: OptionButton
var _easy_gear: Label
var _start_trial: Button
var _start_tide: Button
var _start_echo: MenuButton
var _start_full: Button
var _start_ferry: Button
var _start_mine: Button
var _start_salt: Button
var _start_city: Button
var _start_cavern: Button
var _discovery: PacketPeerUDP
var _announcer: PacketPeerUDP
var _detected_address := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	(multiplayer as SceneMultiplayer).server_relay = false
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_connection_failed)
	multiplayer.server_disconnected.connect(_server_left)
	multiplayer.peer_connected.connect(_peer_joined)
	multiplayer.peer_disconnected.connect(_peer_left)
	_build_lobby()
	expedition.name = "PartyExpedition"
	add_child(expedition)


func _build_lobby() -> void:
	var menu_actions := app.main_menu.get_node("Center/Actions/Extras") as HBoxContainer
	var entry := _button(menu_actions, "联机合作", _open)
	entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entry.custom_minimum_size.y = 44.0
	var center := CenterContainer.new()
	_lobby = center
	_lobby.theme = app.main_menu.theme
	app.get_node("UI").add_child(_lobby)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	panel.custom_minimum_size = Vector2(390.0, 0.0)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_status)
	_connection_controls = VBoxContainer.new()
	_connection_controls.add_theme_constant_override("separation", 10)
	content.add_child(_connection_controls)
	_address = LineEdit.new()
	_address.placeholder_text = "房主 IP 或域名"
	_connection_controls.add_child(_address)
	_connection_controls.add_child(_charm_menu)
	app.configure_charm_menu(_charm_menu)
	_charm_menu.item_selected.connect(func(index: int) -> void: app._choose_charm(index, app.charm_menu))
	_button(_connection_controls, "创建房间", _host)
	_button(_connection_controls, "加入房间", _join)
	_copy_address = _button(content, "复制房主地址", _copy_local_address)
	_difficulty_menu = OptionButton.new()
	_difficulty_menu.name = "Difficulty"
	_difficulty_menu.custom_minimum_size.y = 44.0
	_difficulty_menu.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_difficulty_menu.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	content.add_child(_difficulty_menu)
	app.configure_difficulty_menu(_difficulty_menu)
	_easy_gear = Label.new()
	_easy_gear.text = "单图使用守灯人 · 小火球"
	_easy_gear.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_easy_gear)
	_difficulty_menu.item_selected.connect(func(_index: int) -> void: _update_easy_gear())
	var trials := HBoxContainer.new()
	content.add_child(trials)
	_start_trial = _button(trials, "三分钟试玩", start_match.bind(RunSetup.TRIAL))
	_start_tide = _button(trials, "听潮试用 · 普通", start_match.bind(RunSetup.SALT_LAB))
	_start_echo = MenuButton.new()
	_start_echo.text = "回声试用"
	_start_echo.flat = false
	trials.add_child(_start_echo)
	app.configure_echo_menu(_start_echo, start_match)
	for trial in [_start_trial, _start_tide, _start_echo]:
		trial.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		trial.custom_minimum_size.y = 44
	_start_full = _button(content, "开始荒原灯站", start_match.bind(RunSetup.WASTELAND))
	var routes := HBoxContainer.new()
	content.add_child(routes)
	_start_ferry = _button(routes, "断桥渡口", start_match.bind(RunSetup.FERRY))
	_start_mine = _button(routes, "熄风矿道", start_match.bind(RunSetup.MINE))
	_start_salt = _button(routes, "潮汐盐场", start_match.bind(RunSetup.SALT))
	_start_city = _button(routes, "长夜灯城", start_match.bind(RunSetup.CITY))
	_start_cavern = _button(routes, "烬火幽窟", start_match.bind(RunSetup.CAVERN))
	for route in [_start_ferry, _start_mine, _start_salt, _start_city, _start_cavern]:
		route.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		route.custom_minimum_size.y = 44.0
	_start_expedition = _button(content, "合作远征", expedition.open)
	_start_expedition.custom_minimum_size.y = 44
	_start_expedition.add_theme_color_override("font_color", Color("#ffda90"))
	_button(content, "返回主菜单", leave)
	_lobby.hide()


func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 37.0
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _open() -> void:
	app.main_menu.hide()
	app._choose_charm(app.charm_menu.selected, _charm_menu)
	_lobby.show()
	_status.text = "联机合作 · 2–4 人"
	_connection_controls.show()
	_start_trial.hide()
	_start_tide.hide()
	_start_echo.hide()
	_start_full.hide()
	_start_ferry.hide()
	_start_mine.hide()
	_start_salt.hide()
	_start_city.hide()
	_start_cavern.hide()
	_start_expedition.hide()
	_copy_address.hide()
	_difficulty_menu.hide()
	_easy_gear.hide()
	_detected_address = ""
	_discovery = PacketPeerUDP.new()
	if _discovery.bind(DISCOVERY_PORT) != OK:
		_discovery = null


func _host(bind_address: String = "*") -> void:
	if _network != null:
		return
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip(bind_address)
	var error := peer.create_server(PORT, 3, 2)
	if error != OK:
		_status.text = "无法创建房间（%s）" % error_string(error)
		return
	_network = peer
	hosting = true
	_discovery = null
	multiplayer.multiplayer_peer = peer
	if bind_address != "127.0.0.1":
		_announcer = PacketPeerUDP.new()
		_announcer.set_broadcast_enabled(true)
		_announcer.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	_room_status()


func _join() -> void:
	if _network != null:
		return
	var address := _address.text.strip_edges()
	if address.is_empty():
		address = _detected_address
	if address.is_empty():
		_status.text = "请填写房主 IP"
		return
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(address, PORT, 2)
	if error != OK:
		_status.text = "无法连接（%s）" % error_string(error)
		return
	_network = peer
	guest = true
	multiplayer.multiplayer_peer = peer
	_status.text = "正在连接 %s…" % address


func _connected() -> void:
	_status.text = "已加入 · 等待房主开始"
	var pick: Dictionary = app.selected_player()
	_charm_menu.disabled = true
	_submit_loadout.rpc_id(SERVER_ID, DISCOVERY_TAG + ":" + Config.fingerprint(), pick.hero_id, pick.secondary_spell, pick.get("charm", &""))


@rpc("any_peer", "call_remote", "reliable")
func _submit_loadout(fingerprint: String, hero_id: StringName, secondary_spell: StringName, charm: StringName) -> void:
	if not hosting or in_match:
		return
	var peer := multiplayer.get_remote_sender_id()
	if fingerprint != DISCOVERY_TAG + ":" + Config.fingerprint():
		_network.disconnect_peer(peer)
		return
	peer_selections[peer] = RunSetup.player_pick(hero_id, secondary_spell, charm)
	_room_status()


func _connection_failed() -> void:
	_close_network()
	_status.text = "连接失败 · 请检查房主地址"


func _server_left() -> void:
	leave.call_deferred()


func _peer_joined(_id: int) -> void:
	if hosting and not in_match:
		_room_status()


func _peer_left(id: int) -> void:
	if not hosting:
		return
	peer_selections.erase(id)
	_retry_picks.erase(id)
	if expedition.phase != Expedition.Phase.OFF:
		expedition.peer_left(id)
		if app.active_run != null:
			app.active_run.party.remove(id)
			if expedition.phase == Expedition.Phase.PLAY:
				_finish_round()
		return
	if in_match and app.active_run != null:
		if app.active_run.party.remove(id):
			_choice_elapsed = 0.0
		if app.active_run.outcome == Run.Outcome.ACTIVE:
			_finish_round()
		else:
			_start_rechallenge_if_ready()
	else:
		_room_status()


func _room_status() -> void:
	if not hosting:
		return
	var addresses := _local_addresses()
	var room_size := multiplayer.get_peers().size() + 1
	_status.text = "房间 %d / 4\n%s" % [room_size, "  ".join(addresses)]
	_connection_controls.hide()
	_copy_address.visible = not addresses.is_empty()
	_copy_address.text = "复制房主地址"
	app.sync_difficulty_menu(_difficulty_menu)
	_difficulty_menu.show()
	_update_easy_gear()
	_start_trial.show()
	_start_tide.show()
	_start_echo.show()
	_start_full.show()
	_start_ferry.show()
	_start_mine.show()
	_start_salt.show()
	_start_city.show()
	_start_cavern.show()
	_start_trial.disabled = room_size < 2 or peer_selections.size() != room_size - 1
	_start_full.disabled = _start_trial.disabled
	_start_tide.disabled = _start_trial.disabled
	_start_echo.disabled = _start_trial.disabled
	_start_ferry.disabled = _start_trial.disabled
	_start_mine.disabled = _start_trial.disabled
	_start_salt.disabled = _start_trial.disabled
	_start_city.disabled = _start_trial.disabled
	_start_cavern.disabled = _start_trial.disabled
	_start_expedition.show()
	_start_expedition.disabled = _start_trial.disabled or not app._profile.expedition_unlocked


func _update_easy_gear() -> void:
	_easy_gear.visible = app.selected_difficulty() == Config.EASY
	var diff: StringName = Config.NORMAL if _easy_gear.visible else app.selected_difficulty()
	_start_expedition.text = "合作远征 · " + Config.DIFFICULTY_NAMES[diff] if app._profile.expedition_unlocked else "合作远征 · 房主需普通通关一次"


func _local_addresses() -> PackedStringArray:
	var addresses := PackedStringArray()
	for address in IP.get_local_addresses():
		if "." in address and not address.begins_with("127.") and not address.begins_with("169.254."):
			addresses.append(address)
	return addresses


func _copy_local_address() -> void:
	var addresses := _local_addresses()
	if not addresses.is_empty():
		DisplayServer.clipboard_set(addresses[0])
		_copy_address.text = "已复制 " + addresses[0]


func start_match(level_id: StringName) -> void:
	if not hosting or level_id not in LEVELS or expedition.phase != Expedition.Phase.OFF:
		return
	if not in_match and (peer_selections.is_empty() or peer_selections.size() != multiplayer.get_peers().size()):
		return
	var players := peer_selections.duplicate()
	var previous_run := app.active_run as Run
	var difficulty: StringName = app.selected_difficulty()
	if previous_run != null:
		difficulty = previous_run.setup.difficulty_id
		players[SERVER_ID] = previous_run.setup.selection_for(SERVER_ID)
	elif difficulty != Config.EASY and level_id != RunSetup.SALT_LAB and level_id not in RunSetup.ECHO_LEVELS:
		players[SERVER_ID] = app.selected_player()
	_launch_match(RunSetup.new(level_id, randi(), players, difficulty))


func confirm_rechallenge(pick: Dictionary) -> void:
	if guest:
		_receive_rechallenge.rpc_id(SERVER_ID, _epoch, pick.hero_id, pick.secondary_spell, pick.get("charm", &""))
	elif hosting and in_match:
		_retry_picks[SERVER_ID] = pick
		_start_rechallenge_if_ready()


@rpc("any_peer", "call_remote", "reliable")
func _receive_rechallenge(epoch: int, hero: StringName, secondary: StringName, charm: StringName) -> void:
	if not hosting or not in_match or epoch != _epoch or expedition.phase != Expedition.Phase.OFF:
		return
	var run := app.active_run as Run
	var id := multiplayer.get_remote_sender_id()
	if run != null and run.outcome != Run.Outcome.ACTIVE and run.party.members.has(id):
		_retry_picks[id] = RunSetup.player_pick(hero, secondary, charm)
		_start_rechallenge_if_ready()


func _start_rechallenge_if_ready() -> void:
	var run := app.active_run as Run
	if run == null or run.outcome == Run.Outcome.ACTIVE:
		return
	for id in run.party.members:
		if not _retry_picks.has(id):
			return
	var setup := RunSetup.new(run.setup.level_id, run.run_seed, _retry_picks, run.setup.difficulty_id)
	setup.is_rechallenge = true
	if setup.difficulty_id != Config.EASY and not setup.fixed_trial:
		for id in multiplayer.get_peers():
			peer_selections[id] = setup.selection_for(id)
	_launch_match(setup)


func _launch_match(setup: RunSetup) -> void:
	app._unload_run()
	in_match = true
	_epoch += 1
	_control_sent.clear()
	_retry_picks.clear()
	_network.refuse_new_connections = true
	_lobby.hide()
	_choice_elapsed = 0.0
	for id in setup.selections:
		if id != SERVER_ID:
			_begin_remote.rpc_id(id, _epoch, setup.level_id, setup.seed, setup.selections, setup.is_rechallenge,
				setup.difficulty_id, setup.team_builds.get(id, {}))
	app._start_run(setup)
	app.active_run.lantern_pulse.connect(_broadcast_lantern_pulse)


func _broadcast_lantern_pulse(event: Array) -> void:
	if not multiplayer.get_peers().is_empty():
		_receive_lantern_pulse.rpc(_epoch, event)


@rpc("authority", "call_remote", "reliable")
func _receive_lantern_pulse(epoch: int, event: Array) -> void:
	if not guest or not in_match or epoch != _epoch or app.active_run == null:
		return
	var run := app.active_run as Run
	run.combat.replay_feedback(event)
	run.lantern_pulse.emit(event)


@rpc("authority", "call_remote", "reliable")
func _begin_remote(epoch: int, level_id: StringName, remote_seed: int, players: Dictionary, is_rechallenge: bool,
		difficulty: StringName, personal: Dictionary) -> void:
	if not guest or level_id not in LEVELS:
		return
	app._unload_run()
	_snapshot = Snapshot.new()
	_submitted_offer = 0
	_last_frame_received = -1
	_part_frame = -1
	_parts.clear()
	_epoch = epoch
	in_match = true
	_lobby.hide()
	var setup := RunSetup.new(level_id, remote_seed, players, difficulty)
	setup.is_rechallenge = is_rechallenge
	setup.expedition = personal
	if setup.journey:
		expedition.phase = Expedition.Phase.PLAY
	app._start_run(setup)


func leave() -> void:
	_close_network()
	_lobby.hide()
	app._unload_run()
	app._set_view(app.View.MENU)


func _close_network() -> void:
	expedition.reset()
	_charm_menu.disabled = false
	in_match = false
	hosting = false
	guest = false
	peer_selections.clear()
	_retry_picks.clear()
	_discovery = null
	_announcer = null
	if _network != null:
		_network.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		_network = null


func _process(delta: float) -> void:
	_discover(delta)
	if expedition.phase in [Expedition.Phase.CAMP, Expedition.Phase.ROUTE]:
		return
	if not in_match or app.active_run == null:
		return
	var run := app.active_run as Run
	if guest:
		_snapshot.interpolate(run, delta)
	if hosting and run.party.waiting_for_choices():
		_choice_elapsed += delta
		if _choice_elapsed >= CHOICE_SECONDS:
			for id in run.party.members:
				var progress := run.party.members[id].progress
				if progress.offer_id != 0:
					run.choose_upgrade(progress.offer_id, progress.offer_options[0], id)
			_finish_round()
	_snapshot_elapsed += delta
	if _snapshot_elapsed < SNAPSHOT_INTERVAL:
		return
	_snapshot_elapsed = 0.0
	if hosting:
		_frame_number += 1
		for id in multiplayer.get_peers():
			var connection := _network.get_peer(id)
			if not run.party.members.has(id) or connection == null \
					or connection.get_state() != ENetPacketPeer.STATE_CONNECTED:
				continue
			var member := run.party.members[id]
			var control := [run.outcome, run.party.waiting_for_choices(), member.progress.offer_id, get_tree().paused]
			var changed: bool = _control_sent.get(id, []) != control
			if not changed and run.outcome != Run.Outcome.ACTIVE:
				continue
			var payload := var_to_bytes(Snapshot.capture(run, id))
			var packet := payload.compress(FileAccess.COMPRESSION_ZSTD)
			if changed:
				_control_sent[id] = control
				_receive_control.rpc_id(id, _epoch, _frame_number, payload.size(), packet)
			elif packet.size() <= PART_BYTES:
				_receive_state.rpc_id(id, _epoch, _frame_number, payload.size(), packet)
			else:
				for offset in range(0, packet.size(), PART_BYTES):
					_receive_part.rpc_id(id, _epoch, _frame_number, payload.size(), offset, packet.size(),
						packet.slice(offset, offset + PART_BYTES))
	elif guest and not get_tree().paused:
		var direction := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
		_receive_move.rpc_id(SERVER_ID, _epoch, (direction + run.touch_movement).limit_length())


func _discover(delta: float) -> void:
	if _lobby.visible and _discovery != null and _network == null:
		while _discovery.get_available_packet_count() > 0:
			if _discovery.get_packet().get_string_from_utf8() == DISCOVERY_TAG:
				_detected_address = _discovery.get_packet_ip()
				_status.text = "找到局域网房间 · %s" % _detected_address
	if hosting and not in_match and _announcer != null:
		_discovery_elapsed += delta
		if _discovery_elapsed >= 1.0:
			_discovery_elapsed = 0.0
			_announcer.put_packet(DISCOVERY_TAG.to_utf8_buffer())


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _receive_move(epoch: int, direction: Vector2) -> void:
	if not hosting or not in_match or epoch != _epoch or app.active_run == null or not direction.is_finite():
		return
	var run := app.active_run as Run
	var member = run.party.members.get(multiplayer.get_remote_sender_id())
	if member != null:
		member.movement = direction.limit_length()
		member.updated_at = run.elapsed_ticks


func request_lamp() -> void:
	_receive_lamp.rpc_id(SERVER_ID, _epoch)


@rpc("any_peer", "call_remote", "reliable")
func _receive_lamp(epoch: int) -> void:
	if hosting and in_match and epoch == _epoch and app.active_run != null:
		app.active_run.party.request_lamp(multiplayer.get_remote_sender_id())


func choose(offer: int, option: StringName) -> void:
	if guest:
		_submitted_offer = offer
		_receive_choice.rpc_id(SERVER_ID, _epoch, offer, option)
		app._show_waiting_for_party()
	elif hosting and app.active_run.choose_upgrade(offer, option):
		_finish_round()


@rpc("any_peer", "call_remote", "reliable")
func _receive_choice(epoch: int, offer: int, option: StringName) -> void:
	if not hosting or not in_match or epoch != _epoch or app.active_run == null:
		return
	var id := multiplayer.get_remote_sender_id()
	var run := app.active_run as Run
	if run.party.members.has(id) and run.choose_upgrade(offer, option, id):
		_finish_round()


func _finish_round() -> void:
	var run := app.active_run as Run
	if run.party.waiting_for_choices():
		if run.progression.offer_id == 0:
			app._show_waiting_for_party()
		elif app._shown_offer != run.progression.offer_id:
			app._show_upgrade()
		return
	_choice_elapsed = 0.0
	if run.next_upgrade_round():
		app._show_upgrade()
	elif app._view == app.View.UPGRADING:
		app._set_view(app.View.PLAYING)


@rpc("authority", "call_remote", "reliable")
func _receive_control(epoch: int, frame: int, size: int, packet: PackedByteArray) -> void:
	_receive_state(epoch, frame, size, packet)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _receive_part(epoch: int, frame: int, size: int, offset: int, total: int, data: PackedByteArray) -> void:
	if not guest or not in_match or epoch != _epoch or frame <= _last_frame_received or frame < _part_frame:
		return
	if total <= PART_BYTES or total > 128 * 1024 or data.size() > PART_BYTES:
		return
	if frame != _part_frame:
		_part_frame = frame
		_parts.clear()
	if offset != _parts.size() or offset + data.size() > total:
		return
	_parts.append_array(data)
	if _parts.size() == total:
		_receive_state(epoch, frame, size, _parts)
		_parts.clear()


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _receive_state(epoch: int, frame: int, size: int, packet: PackedByteArray) -> void:
	if not guest or not in_match or epoch != _epoch or frame <= _last_frame_received or size <= 0 or size > 128 * 1024:
		return
	if expedition.phase in [Expedition.Phase.CAMP, Expedition.Phase.ROUTE] or app.active_run == null:
		return
	var payload := packet.decompress(size, FileAccess.COMPRESSION_ZSTD)
	if payload.is_empty():
		return
	var state: Variant = bytes_to_var(payload)
	if not state is Dictionary:
		return
	_last_frame_received = frame
	var run := app.active_run as Run
	var old_result := run.outcome
	_snapshot.apply(run, multiplayer.get_unique_id(), state)
	app._update_health_display(run.health.current_health, run.health.max_health)
	app._update_experience()
	app._on_enemy_died(0, Vector3.ZERO)
	if run.outcome != Run.Outcome.ACTIVE:
		if old_result == Run.Outcome.ACTIVE:
			app._on_finished(run.outcome)
		return
	if state.waiting:
		if run.progression.offer_id > 0 and run.progression.offer_id != _submitted_offer:
			if app._shown_offer != run.progression.offer_id:
				app._show_upgrade()
		elif app._shown_offer != 0 or app._view != app.View.UPGRADING:
			app._show_waiting_for_party()
	elif state.paused:
		if app._view != app.View.PAUSED:
			app._set_view(app.View.PAUSED)
	elif app._view != app.View.PLAYING:
		app._set_view(app.View.PLAYING)
