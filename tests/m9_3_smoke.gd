extends "res://tests/m9_1_smoke.gd"

const Trip = preload("res://game/progression/expedition.gd")
const Profile = preload("res://game/progression/player_profile.gd")
var step := OS.get_environment("ROUGUE_CAMP_STEP")


func _isolate_profile(node: Node) -> void:
	super._isolate_profile(node)
	if not step.is_empty() and node.name == &"App" and "profile_path" in node:
		node.profile_path = "user://test-camp-%d.json" % int(OS.get_environment("ROUGUE_CAMP_ID"))


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	var trip := app.expedition as Trip
	var menu = app.itinerary
	if step in ["", "first"]:
		_click_button(app.entrance.actions.trip)
		await process_frame
		_check(menu.mode == "message" and paused, "Locked until a Normal or higher full clear")
		_click_button(menu.cancel)
		await process_frame
		app.select_difficulty(Config.EASY)
		_click_button(app.entrance.actions.wasteland)
		await process_frame
		app.active_run._finish(Run.Outcome.WON)
		_check(not app._profile.expedition_unlocked, "Easy victory leaves the unlock gate intact")
		app._return_to_menu()
		await process_frame
		app.select_difficulty(Config.NORMAL)
		_click_button(app.entrance.actions.mine)
		await process_frame
		app.active_run._finish(Run.Outcome.WON)
		app._return_to_menu()
		await process_frame
		_check(Profile.new(app.profile_path).expedition_unlocked, "Expedition unlocked and persisted")
		_click_button(app.entrance.actions.trip)
		await process_frame
		_check(menu.mode == "route" and menu.cards.size() == 2 and root.get_visible_rect().encloses(menu.confirm.get_global_rect()), "Choose one of two starting maps")
		menu.seed_value = 96127
		_click_button(menu.cards[0])
		_click_button(menu.confirm)
		await process_frame
		var run := app.active_run as Run
		if not _check(run != null and run.short_leg and run.mine != null, "First leg is a short mine"):
			quit(1)
			return
		_check(run.objective.stations[1].locked and run.objective.stations[2].locked, "Only gallery starts open")
		run._director.enabled = false
		run.objective.guards_requested.disconnect(run._director.add_station_guards)
		run.combat.auto_cast = false
		await _clear(run)
		for index in [0, 1]:
			run._player.position = run.objective.stations[index].position
			run.objective.stations[index].charged_ticks = run.objective.required_ticks() - 1
			run.request_lamp_toggle()
			await _wait_ticks(2)
			if index == 0:
				run.request_lamp_toggle()
				await _wait_ticks(2)
		_check(run.expedition_elites.size() == 2 and not run.boss_spawned, "Elite pair replaces boss")
		run.health.protection_ticks = 0
		run.health.take_damage(1000)
		_check(run.health.last_light_spent and run.health.current_health == 1, "Spend the expedition last light")
		run.health.max_health = 110
		run.health.current_health = 61
		run.progression.grant_upgrade(&"volt_shock")
		run.progression.grant_upgrade(Config.FireTree.ROOT)
		run.progression.grant_upgrade(Config.FireTree.EMBERS)
		run.progression.grant_upgrade(&"fusion_overload")
		run.progression.tracked_recipe = &"fusion_overload"
		run.progression.rerolls = 1
		run.progression.level = 5
		run.progression.experience = 7
		run.progression.pickup_radius = 0.72
		run._player.move_speed = 2.3
		run.progression.grant_upgrade(&"upg_multicast")
		run.progression.grant_upgrade(&"upg_multicast")
		for id in run.expedition_elites.duplicate():
			run.combat._resolve_hit(run._director.enemy_at(id), 99999)
		await _wait_ticks(3)
		_check(menu.mode == "claim" and trip.data.candidates == ["core", "ember", "stock"] and paused, "Camp offers fire forks and stock")
		_check(FileAccess.file_exists(trip.path + ".bak"), "Camp was backed up before claiming")
		_click_button(menu.cancel)
		await process_frame
		if step == "first":
			_done()
			return
		var backup := FileAccess.get_file_as_string(trip.path + ".bak")
		_write(trip.path, "truncated")
		_check(trip.restore() and trip.recovered and trip.data.seed == 96127, "Read the backup after a truncated write")
		var envelope: Dictionary = JSON.parse_string(backup)
		var other: Dictionary = JSON.parse_string(envelope.payload)
		other.content = trip.CONTENT_1200
		envelope.payload = JSON.stringify(other)
		envelope.digest = envelope.payload.sha256_text()
		_write(trip.path, JSON.stringify(envelope))
		_check(trip.restore() and trip.data.content == Config.fingerprint()
			and trip.data.seed == 96127, "1.20.0 camp retains the seed across the survival balance update")
		other.content = trip.CONTENT_1201
		other.build.erase("last_light_spent")
		envelope.payload = JSON.stringify(other)
		envelope.digest = envelope.payload.sha256_text()
		_write(trip.path, JSON.stringify(envelope))
		_check(trip.restore() and trip.data.content == Config.fingerprint(), "1.20.1 camp accepts the new balance")
		other.content = trip.CONTENT_1202
		envelope.payload = JSON.stringify(other)
		envelope.digest = envelope.payload.sha256_text()
		_write(trip.path, JSON.stringify(envelope))
		_check(trip.restore() and trip.data.content == Config.fingerprint()
			and trip.data.seed == 96127, "1.20.2 and 1.20.3 camps keep their seed after pack changes")
		other.content = trip.CONTENT_1204
		envelope.payload = JSON.stringify(other)
		envelope.digest = envelope.payload.sha256_text()
		_write(trip.path, JSON.stringify(envelope))
		_check(trip.restore() and trip.data.content == Config.fingerprint()
			and trip.data.seed == 96127, "1.20.4 and 1.20.5 camps upgrade to sustained fire")
		other.content = trip.CONTENT_1210
		envelope.payload = JSON.stringify(other)
		envelope.digest = envelope.payload.sha256_text()
		_write(trip.path, JSON.stringify(envelope))
		_check(trip.restore() and trip.data.content == Config.fingerprint()
			and trip.data.seed == 96127, "1.21.0 camps keep their seed with lightning pulses")
		other.content = trip.CONTENT_1220
		envelope.payload = JSON.stringify(other)
		envelope.digest = envelope.payload.sha256_text()
		_write(trip.path, JSON.stringify(envelope))
		_check(trip.restore() and trip.data.content == Config.fingerprint()
			and trip.data.seed == 96127, "1.22.0 and music edition keep the original expedition")
		other.content = "other-version"
		envelope.payload = JSON.stringify(other)
		envelope.digest = envelope.payload.sha256_text()
		_write(trip.path, JSON.stringify(envelope))
		_check(not trip.restore() and not trip.error.is_empty() and FileAccess.get_file_as_string(trip.path + ".bak") == backup, "Incompatible primary preserved, no silent reroll")
		_write(trip.path, backup)
	if step in ["", "claim"]:
		_click_button(app.entrance.actions.trip)
		await process_frame
		if not _check(menu.mode == "claim" and trip.data.seed == 96127 and menu.cards.size() == 3, "Reopen unclaimed camp"):
			quit(1)
			return
		_click_button(menu.cards[1])
		_click_button(menu.confirm)
		await process_frame
		_check(menu.mode == "ready" and not trip.claim("stock") and trip.data.build.hp == 61, "Reward claimed once")
		_click_button(menu.cancel)
		await process_frame
		if step == "claim":
			_done()
			return
	_click_button(app.entrance.actions.trip)
	await process_frame
	if not _check(menu.mode == "ready" and trip.data.branch == "ember", "Restore claimed fire branch"):
		quit(1)
		return
	_click_button(menu.confirm)
	await process_frame
	var salt := app.active_run as Run
	_check(salt.salt != null and salt.health.current_health == 61 and salt.health.max_health == 110
		and salt.health.protection_ticks in [59, 60] and salt.health.charm.id == &"return_knot", "HP, one-second protection and personal charm")
	_check(salt.health.last_light_spent and not salt.health.last_light_ready, "Camp reload does not renew a spent light")
	_check(salt.progression.upgrade_stacks.has(Config.FireTree.ROOT) and salt.progression.upgrade_stacks.has(Config.FireTree.EMBERS)
		and salt.progression.upgrade_stacks.has(&"volt_shock") and salt.progression.skill_focus == Config.FireTree.EMBERS and salt.progression.rerolls == 1, "Fire prerequisites, focus and reroll budget survive camp")
	_check(salt.progression.tracked_recipe == &"fusion_overload" and salt.progression.upgrade_stacks.has(&"fusion_overload"), "Fusion and tracking restored after camp")
	_check(salt.progression.level == 5 and salt.progression.experience == 7 and is_equal_approx(salt._player.move_speed, 2.3)
		and is_equal_approx(salt.progression.pickup_radius, 0.72) and salt.progression.modifiers.bonusProjectileCount == 2
		and salt.progression.modifiers.enableLanternRefract and salt.progression.equipped_spells() == [Config.FIRE, Config.VOLT],
		"Carry growth, spells and gallery reward")
	_check(salt.objective.carrying and salt.objective.lit_count == 0 and salt.progression.get_child_count() == 0
		and salt.combat.bolts.get_child_count() == 0 and salt.expedition_elites.is_empty(), "No stale room, loot or enemies")
	await _fire(salt, false)
	salt._finish(Run.Outcome.WON)
	await process_frame
	_click_button(menu.cards[2])
	_click_button(menu.confirm)
	await process_frame
	_click_button(menu.confirm)
	await process_frame
	var city := app.active_run as Run
	_check(city.city != null and city.combat.elemental.fire_branch == &"core" and city.health.charm.id == &"return_knot", "City receives switched branch")
	await _fire(city, true)
	city._finish(Run.Outcome.DEFEATED)
	await process_frame
	_check(not FileAccess.file_exists(trip.path) and not FileAccess.file_exists(trip.path + ".bak"), "Defeat clears both saves")
	_click_button(app.retry_button)
	await process_frame
	menu.hero.select(1)
	menu.hero.item_selected.emit(1)
	_click_button(menu.cards[1])
	_click_button(menu.confirm)
	await process_frame
	var retry := app.active_run as Run
	_check(retry.ferry != null and retry.setup.expedition.seed == 96127 and retry.setup.is_rechallenge and retry.health.current_health == 100
		and retry.progression.level == 1 and retry.progression.upgrade_stacks.is_empty() and retry.health.charm.id == &""
		and retry._player.hero_id == Heroes.NIGHTWATCH, "Same seed retries at stage one with different gear and route")
	retry.health.current_health = 92
	retry._finish(Run.Outcome.WON)
	await process_frame
	_check(trip.data.candidates == ["ice_shuttle", "hail", "stock"] and trip.data.charm == "copper", "Ferry reward and ice options")
	_check(trip.claim("stock") and trip.data.build.hp == 100 and not trip.claim("stock"), "Stock heals once with cap")
	menu.camp(trip)
	menu.confirm.pressed.emit()
	await process_frame
	app.active_run._finish(Run.Outcome.WON)
	await process_frame
	_check(trip.claim("swap") and trip.data.charm == "return_knot" and not trip.claim("heal"), "Only one final supply")
	menu.camp(trip)
	menu.confirm.pressed.emit()
	await process_frame
	app.active_run._finish(Run.Outcome.WON)
	await process_frame
	_check(not trip.restore() and app.overlay_title.text == "远征胜利", "Victory clears the camp")
	app._return_to_menu()
	await process_frame
	# Fixed-fps tests can otherwise quit before the audio mixer releases CityMusic.
	OS.delay_msec(100)
	await process_frame
	app.select_difficulty(Config.EASY)
	_click_button(app.entrance.actions.trial)
	await process_frame
	var easy := app.active_run as Run
	_check(easy.simple_mode and not easy.setup.journey and easy.time_limit_seconds == 180
		and easy.progression.equipped_spells() == [Config.FIRE], "Fresh Easy trial still has one small fireball")
	_done()


func _fire(run: Run, core: bool) -> void:
	run._director.enabled = false
	run.combat.auto_cast = false
	await _clear(run)
	var point := run._player.position + Vector3.RIGHT * 2.0
	var targets := []
	for distance in [0.0, 0.9, 1.35]:
		var enemy := _dummy(run, point + Vector3.BACK * distance)
		enemy.health = 1000
		targets.append(enemy)
	await _wait_ticks(2)
	var magic := run.combat.elemental
	var bolt := magic.spawn_bolt(Config.spell(Config.FIRE), {}, 100.0, point, Vector3.RIGHT, false, false)
	for i in (1 if core else 3):
		magic._on_bolt_hit(bolt, targets[0], point)
	bolt.queue_free()
	if core:
		_check(targets[0].health == 865 and targets[1].health == 900 and targets[2].health == 1000, "Core boosts direct damage and reduces blast radius")
	else:
		_check(targets[0].health == 745 and targets[1].health == 700 and magic._zones.size() == 1, "Ember counts hits rather than splash victims")
		current_scene._set_view(current_scene.View.PAUSED)
		await _wait_ticks(65)
		_check(targets[0].health == 745 and magic._zones[0].time == 2.0, "Fire field pauses")
		current_scene._resume()
		await _wait_ticks(120)
		_check(targets[0].health == 639 and magic._zones.is_empty() and targets[0].status.burn_ticks == 60,
			"Ember field ends after four ticks, plus six burn damage with one second left")


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _done() -> void:
	print("M9.3 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)
