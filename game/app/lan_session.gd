extends Node

const Run = preload("res://game/run/run.gd")
const Snapshot = preload("res://game/run/coop_snapshot.gd")
const PORT := 28721
const DISCOVERY_PORT := 28722
const DISCOVERY_TAG := "ROUGUE-LAN-1"
const SERVER_ID := 1
const SNAPSHOT_INTERVAL := 1.0 / 15.0
const CHOICE_SECONDS := 15.0

var app: Node
var in_match := false
var guest := false
var hosting := false
var seed_value := 0
var _epoch := 0
var _network: ENetMultiplayerPeer
var _snapshot := Snapshot.new()
var _snapshot_elapsed := 0.0
var _discovery_elapsed := 0.0
var _choice_elapsed := 0.0
var _submitted_offer := 0
var _frame_number := 0
var _last_frame_received := -1
var _control_sent: Dictionary[int, Array] = {}
var _lobby: Control
var _address: LineEdit
var _status: Label
var _copy_address: Button
var _start_trial: Button
var _start_full: Button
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


func _build_lobby() -> void:
	var menu_actions := app.main_menu.get_node("Center/Actions") as VBoxContainer
	menu_actions.add_theme_constant_override("separation", 12)
	var entry := _button(menu_actions, "联机合作", _open)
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
	_address = LineEdit.new()
	_address.placeholder_text = "房主 IP 或域名"
	content.add_child(_address)
	_button(content, "创建房间", _host)
	_button(content, "加入房间", _join)
	_copy_address = _button(content, "复制房主地址", _copy_local_address)
	_start_trial = _button(content, "开始三分钟试玩", start_match.bind(false))
	_start_full = _button(content, "开始完整关卡", start_match.bind(true))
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
	_lobby.show()
	_status.text = "联机合作 · 2–4 人"
	_start_trial.hide()
	_start_full.hide()
	_copy_address.hide()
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
	if in_match and app.active_run != null:
		app.active_run.party.remove(id)
		_finish_round()
	else:
		_room_status()


func _room_status() -> void:
	if not hosting:
		return
	var addresses := _local_addresses()
	var room_size := multiplayer.get_peers().size() + 1
	_status.text = "房间 %d / 4\n%s" % [room_size, "  ".join(addresses)]
	_copy_address.visible = not addresses.is_empty()
	_copy_address.text = "复制房主地址"
	_start_trial.show()
	_start_full.show()
	_start_trial.disabled = room_size < 2
	_start_full.disabled = room_size < 2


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


func start_match(full: bool) -> void:
	if not hosting:
		return
	if app.active_run != null:
		app._unload_run()
	in_match = true
	_epoch += 1
	_control_sent.clear()
	seed_value = randi()
	_network.refuse_new_connections = true
	_lobby.hide()
	_choice_elapsed = 0.0
	_begin_remote.rpc(_epoch, seed_value, full)
	app._start_run(false, full)


@rpc("authority", "call_remote", "reliable")
func _begin_remote(epoch: int, remote_seed: int, full: bool) -> void:
	if not guest:
		return
	app._unload_run()
	_snapshot = Snapshot.new()
	_submitted_offer = 0
	_last_frame_received = -1
	_epoch = epoch
	seed_value = remote_seed
	in_match = true
	_lobby.hide()
	app._start_run(false, full)


func leave() -> void:
	_close_network()
	_lobby.hide()
	app._unload_run()
	app._set_view(app.View.MENU)


func _close_network() -> void:
	in_match = false
	hosting = false
	guest = false
	_discovery = null
	_announcer = null
	if _network != null:
		_network.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		_network = null


func _process(delta: float) -> void:
	_discover(delta)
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
			else:
				_receive_state.rpc_id(id, _epoch, _frame_number, payload.size(), packet)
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
	if not hosting or not in_match or epoch != _epoch or not direction.is_finite():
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
	if hosting and in_match and epoch == _epoch:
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
	if not hosting or not in_match or epoch != _epoch:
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
func _receive_state(epoch: int, frame: int, size: int, packet: PackedByteArray) -> void:
	if not guest or not in_match or epoch != _epoch or frame <= _last_frame_received or size <= 0 or size > 128 * 1024:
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
