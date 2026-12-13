extends Node
## The host owns the route and each member's transient Trip. Clients never submit a build.
const Trip = preload("res://game/progression/expedition.gd")
const Setup = preload("res://game/run/run_setup.gd")
const Heroes = preload("res://game/content/hero_catalog.gd")
const Config = preload("res://game/content/combat_config.gd")
const Picker = preload("res://game/app/expedition_picker.gd")
const HOST := Setup.HOST_ID
enum Phase { OFF, ROUTE, PLAY, CAMP, RESULTS }
var phase := Phase.OFF
var lan: Node
var app: Node
var panel: Picker
var records: Dictionary[int, Trip] = {}
var roster: Array = []
var marks := {}
var picks := {}
var ready_count := 0
var _root_seed := 0
var _difficulty: StringName
var _retry := false


func _ready() -> void:
	lan = get_parent()
	app = lan.app
	panel = app.itinerary
	panel.mark_route.connect(_mark)


func reset() -> void:
	phase = Phase.OFF
	records.clear()
	roster.clear()
	marks.clear()
	picks.clear()
	ready_count = 0


func open(same_seed := false) -> void:
	if not lan.hosting or phase not in [Phase.OFF, Phase.PLAY, Phase.RESULTS]:
		return
	if phase == Phase.OFF:
		if not app._profile.expedition_unlocked or lan._start_trial.disabled or not lan._lobby.visible:
			return
		_difficulty = app.selected_difficulty()
		if _difficulty == Config.EASY:
			_difficulty = Config.NORMAL
		roster = lan.peer_selections.keys()
		roster.sort()
		roster.push_front(HOST)
		if roster.size() < 2:
			return
		lan.in_match = true
		lan._network.refuse_new_connections = true
	lan._epoch += 1
	_retry = same_seed
	if not same_seed:
		_root_seed = randi()
	var route := 0 if records.is_empty() else Trip.ROUTES.find(records[HOST].data.route)
	marks.clear()
	picks.clear()
	for id in roster:
		marks[id] = route if id == HOST else -1
	_show_route.rpc(lan._epoch, roster, _root_seed, _difficulty, route)
	_show_route(lan._epoch, roster, _root_seed, _difficulty, route)
	_publish()


@rpc("authority", "call_remote", "reliable")
func _show_route(epoch: int, ids: Array, seed_id: int, difficulty: StringName, route: int) -> void:
	var pick: Dictionary = app.menu_loadout.selection()
	if app.active_run != null:
		pick = app.active_run.setup.selection_for(multiplayer.get_unique_id())
	lan._epoch = epoch
	lan.in_match = true
	lan._lobby.hide()
	roster = ids.duplicate()
	phase = Phase.ROUTE
	app._unload_run()
	app._set_view(app.View.EXPEDITION)
	panel.routes(app._profile, seed_id, difficulty, pick.hero_id, pick.secondary_spell)
	panel._select(route)
	panel.mode = "party_route"
	panel.title.text = "合作远征  ·  房主决定路线"
	panel.status.text = "%s   ·   种子 %d   ·   全队连续挑战三段，离房不存档" % [
		Config.DIFFICULTY_NAMES[difficulty], seed_id]
	panel.cancel.text = "退出房间"
	panel.hint.text = "点击路线标记偏好，确认后锁定个人装备" if lan.guest else "队友可标记路线，全部就绪后由你选择起点"
	panel.confirm.text = "标记并就绪" if lan.guest else "等待队友"
	panel.confirm.disabled = lan.hosting
	panel.team.show()


func _mark(index: int) -> void:
	if phase != Phase.ROUTE:
		return
	if lan.guest:
		_send_mark.rpc_id(HOST, lan._epoch, index)
	else:
		marks[HOST] = index
		_publish()


@rpc("any_peer", "call_remote", "reliable")
func _send_mark(epoch: int, index: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not lan.hosting or epoch != lan._epoch or phase != Phase.ROUTE or not id in roster or index not in [0, 1]:
		return
	if marks[id] != index:
		marks[id] = index
		_publish()


func depart() -> void:
	if phase == Phase.CAMP:
		if lan.hosting and ready_count == roster.size():
			_launch()
		return
	if phase != Phase.ROUTE:
		return
	var hero := Heroes.initial_heroes()[panel.hero.selected]
	var secondary := StringName(panel.secondary.get_selected_metadata())
	if lan.guest:
		if not panel.confirm.disabled:
			panel.confirm.disabled = true
			panel.hero.disabled = true
			panel.secondary.disabled = true
			_submit_pick.rpc_id(HOST, lan._epoch, panel.selected, hero, secondary)
		return
	if picks.size() != roster.size() - 1:
		return
	picks[HOST] = Setup.player_pick(hero, secondary)
	records.clear()
	for id in roster:
		var trip := Trip.new()
		trip.begin(_root_seed, Trip.ROUTES[panel.selected], picks[id].hero_id, picks[id].secondary_spell, _difficulty)
		if id != HOST:
			for streams in trip.data.seeds:
				for key in ["upgrade", "combat"]:
					streams[key] = hash([streams[key], roster.find(id)])
		records[id] = trip
	_launch()


@rpc("any_peer", "call_remote", "reliable")
func _submit_pick(epoch: int, route: int, hero: StringName, secondary: StringName) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not lan.hosting or phase != Phase.ROUTE or epoch != lan._epoch or id not in roster or picks.has(id):
		return
	if route not in [0, 1] or hero not in Heroes.initial_heroes() or not Heroes.allows_secondary(hero, secondary, true):
		return
	picks[id] = Setup.player_pick(hero, secondary)
	marks[id] = route
	_publish()


func _launch() -> void:
	var trip := records[HOST]
	var setup := Setup.new(trip.level_id(), trip.data.seeds[trip.data.stage].spawn, picks, _difficulty)
	setup.is_rechallenge = _retry
	for id in roster:
		setup.team_builds[id] = records[id].data.duplicate(true)
	setup.expedition = setup.team_builds[HOST]
	phase = Phase.PLAY
	lan._launch_match(setup)


func camp() -> void:
	if not lan.hosting or phase != Phase.PLAY:
		return
	phase = Phase.CAMP
	var run = app.active_run
	for id in roster:
		var member = run.party.members[id]
		if member.health.current_health == 0:
			member.health.revive()
		records[id].finish_leg(run, member)
		_send_camp(id)
	_publish()


func _send_camp(id: int) -> void:
	if id == HOST:
		_show_camp(lan._epoch, records[id].data)
	else:
		_show_camp.rpc_id(id, lan._epoch, records[id].data)


@rpc("authority", "call_remote", "reliable")
func _show_camp(epoch: int, data: Dictionary) -> void:
	if epoch != lan._epoch or phase not in [Phase.PLAY, Phase.CAMP]:
		return
	phase = Phase.CAMP
	var personal := Trip.new()
	personal.data = data
	app._set_view(app.View.EXPEDITION)
	panel.camp(personal)
	panel.reset.hide()
	panel.cancel.text = "退出房间"
	panel.team.show()
	panel.title.text = "个人补给  ·  每人任选一项" if not data.ready else "个人补给已领取"
	if data.ready:
		panel.confirm.disabled = true
		panel.confirm.visible = lan.hosting
		panel.hint.text = "等待全队领取，由房主带队出发。退出房间将离开本次远征。"


func claim(choice: String) -> void:
	if phase != Phase.CAMP or panel.mode != "claim" or panel.confirm.disabled:
		return
	if lan.guest:
		panel.confirm.disabled = true
		_request_supply.rpc_id(HOST, lan._epoch, choice)
	else:
		_accept(HOST, choice)


@rpc("any_peer", "call_remote", "reliable")
func _request_supply(epoch: int, choice: String) -> void:
	if lan.hosting and phase == Phase.CAMP and epoch == lan._epoch:
		_accept(multiplayer.get_remote_sender_id(), choice)


func _accept(id: int, choice: String) -> void:
	if records.has(id) and records[id].claim(choice):
		_send_camp(id)
		_publish()


func peer_left(id: int) -> void:
	records.erase(id)
	marks.erase(id)
	picks.erase(id)
	roster.erase(id)
	if phase in [Phase.ROUTE, Phase.CAMP]:
		_publish()


func _publish() -> void:
	var summary := PackedStringArray()
	var count := 0
	for id in roster:
		var label := "P%d " % (roster.find(id) + 1)
		if phase == Phase.ROUTE:
			label += ["未标记", "矿道", "渡口"][int(marks[id]) + 1]
			if id == HOST:
				label += " (房主)"
			elif picks.has(id):
				label += " ✓"
				count += 1
		else:
			var d := records[id].data
			if d.ready:
				label += Trip.NAMES[d.branch] + "·" + Trip.NAMES[d.charm] + " ✓"
				count += 1
			else:
				label += "选择中"
		summary.append(label)
	var line := "     ".join(summary)
	_sync.rpc(lan._epoch, line, count, roster)
	_sync(lan._epoch, line, count, roster)


@rpc("authority", "call_remote", "reliable")
func _sync(epoch: int, line: String, count: int, ids: Array) -> void:
	if epoch != lan._epoch or phase not in [Phase.CAMP, Phase.ROUTE]:
		return
	roster = ids.duplicate()
	ready_count = count
	var slot := roster.find(multiplayer.get_unique_id()) + 1
	panel.team.text = "你是 P%d   |   " % slot + line
	if phase == Phase.ROUTE:
		if lan.hosting:
			panel.confirm.disabled = count != roster.size() - 1
			panel.confirm.text = "等待队友 %d/%d" % [count, roster.size() - 1] if panel.confirm.disabled else "带队出发 · " + ["矿道", "渡口"][panel.selected]
		elif panel.confirm.disabled:
			panel.confirm.text = "已就绪 · 等待房主"
	elif lan.hosting and panel.mode == "ready":
		panel.confirm.disabled = count != roster.size()
		panel.confirm.text = "等待补给 %d/%d" % [count, roster.size()] if panel.confirm.disabled else "全员出发"
