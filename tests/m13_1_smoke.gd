extends "res://tests/m12_8_smoke.gd"

const Profile = preload("res://game/progression/player_profile.gd")
const Mastery = Profile.Mastery

class TestProfile extends Profile:
	var blocked := false
	func _save() -> bool:
		return not blocked and super._save()


func walk(run: Run, point: Vector3) -> void:
	for frame in 190:
		var offset := point - run._player.position
		if Vector2(offset.x, offset.z).length() < 0.18:
			run.touch_movement = Vector2.ZERO
			return
		run.touch_movement = Vector2(offset.x, offset.z).normalized()
		await physics_frame
	run.touch_movement = Vector2.ZERO
	expect(false, "Unreachable %s from %s" % [point, run._player.position])


func crossing() -> void:
	var app := current_scene
	var easy := start(S.CAVERN, C.EASY)
	expect(easy.fireflies == null and easy.progression.equipped_spells() == [C.FIRE], "Easy stays isolated")
	await leave()
	var run := start(S.CAVERN)
	var obj := run.objective
	var swarm := run.fireflies
	var route := swarm.points.duplicate()
	await walk(run, obj.stations[0].position)
	run.request_lamp_toggle()
	await physics_frame
	await physics_frame
	light(run, 0)
	await physics_frame
	run.request_lamp_toggle()
	await physics_frame
	await physics_frame
	await walk(run, swarm.points[0])
	expect(swarm.step == 1, "First mark")
	var tick := run.elapsed_ticks
	app._set_view(app.View.PAUSED)
	for n in 4:
		await process_frame
	expect(tick == run.elapsed_ticks and app.overlay_summary.text.contains("引萤"), "Pause freezes fireflies and shows goal")
	await capture("pause")
	app._resume()
	run.elapsed_ticks = swarm.deadline
	await physics_frame
	await physics_frame
	expect(swarm.record.expired == 1 and swarm.step == 0, "Expired without a delivery")
	await walk(run, swarm.points[0] + Vector3.LEFT)
	await walk(run, swarm.points[0])
	for leg in 2:
		if leg == 1:
			run.request_lamp_toggle()
			await physics_frame
			await walk(run, swarm.points[2])
		await capture("crossing%d" % leg)
		await walk(run, swarm.points[leg * 2 + 1])
		expect(swarm.step == 2, "Two marks passable")
		var station := obj.stations[leg + 1]
		await walk(run, station.position)
		run.request_lamp_toggle()
		await physics_frame
		await physics_frame
		var extra := roundi(obj.required_ticks() * 0.2)
		expect(station.charged_ticks in [extra + 1, extra + 2] and swarm.record.deliveries == leg + 1, "One delivery per leg")
		for n in 8:
			await physics_frame
		expect(station.charged_ticks <= extra + 10, "No repeated bonus")
		light(run, leg + 1)
		await physics_frame
	await physics_frame
	expect(run.boss_spawned and not swarm.visible and Mastery.complete("cavern", run.stats), "No instant win")
	var p := app._profile as TestProfile
	p.blocked = true
	run.combat._resolve_hit(run.boss, 50000)
	await physics_frame
	await process_frame
	expect(run.map_save_failed and not p.mastery.has("cavern") and not p.stamps.has("cavern"), "Atomic rollback")
	p.blocked = false
	app._retry_result_save()
	app._retry_result_save()
	expect(p.mastery.get("cavern") == 1 and p.codex.wallets.cavern == 3, "Retry commits once")
	expect(Profile.new(profile).mastery == p.mastery and app.overlay_summary.text.contains("新纪录"), "Reload tier and receipt")
	await process_frame
	await capture("review")
	app._open_retry()
	app._confirm_retry()
	var retry := app.active_run as Run
	expect(retry.fireflies.record.deliveries == 0 and retry.fireflies.points == route and retry.run_seed == 9413, "Same route, no progress carried")
	retry._finish(Run.Outcome.DEFEATED)
	expect(app.overlay_summary.text.contains("2/2 → 0/2"), "Compare previous attempt")
	await leave()


func field_and_salt() -> void:
	var field := start(S.WASTELAND)
	field._director.enabled = true
	field._player.position = field.objective.stations[2].position
	field.request_lamp_toggle()
	await physics_frame
	await physics_frame
	field.objective.charged_ticks = 167
	await physics_frame
	var event := field.beacon_ember
	var guide := field._director.enemy_at(event.carrier_id)
	field.combat._resolve_hit(guide, 999)
	field._player.position = event.ember.position
	await physics_frame
	expect(event.collected and not Mastery.complete("wasteland", field.stats), "Pickup alone is not enough")
	light(field, 2)
	expect(Mastery.complete("wasteland", field.stats), "Picked up and lit the starting beacon")
	await leave()
	var salt := start(S.SALT)
	for i in [1, 2]:
		var station := salt.objective.stations[i]
		salt._player.position = station.position
		salt.request_lamp_toggle()
		for n in 10:
			await physics_frame
		salt.elapsed_ticks = salt.salt.start_tick + (11 + (i - 1) * 15) * 60 - 1
		salt._player.position = salt.surf_lab.CENTER
		for n in 245:
			await physics_frame
		salt._player.position = station.position
		await physics_frame
		expect(salt.surf_lab.record.returns == i and Mastery.complete("salt", salt.stats) == (i == 2), "Require both lowlands")
		if i == 1:
			salt.request_lamp_toggle()
			await physics_frame
	await leave()


func checks() -> void:
	var stats := {"beacon_ember":{"pickup":1, "lit":-1}, "mine_lab":{"hits":2,"paired":false},
		"ferry_lab":{"break_tick":-1}, "surf_lab":{"returns":1}, "city_lab":{"uses":[5,0,0,0]}, "fireflies":{"deliveries":1}}
	for key in Mastery.GOALS:
		expect(not Mastery.complete(key, stats), "Avoid premature mastery " + key)
	stats.beacon_ember.lit = 20
	stats.mine_lab.paired = true
	stats.ferry_lab.break_tick = 8
	stats.surf_lab.returns = 2
	stats.city_lab.uses[2] = 1
	stats.fireflies.deliveries = 2
	for key in Mastery.GOALS:
		expect(Mastery.complete(key, stats), "Earn " + key)
	var path := profile.get_basename() + "-ranks.json"
	var p := Profile.new(path)
	for level in MAPS:
		var key := String(level)
		for diff in [C.NORMAL, C.HARD, C.NIGHTMARE, C.NORMAL]:
			var setup := S.new(level, 9413, {}, diff)
			var before := p.mastery.duplicate()
			p.settle_map(setup, false, 540, true, {"mastered":true})
			expect(p.mastery == before, "No rank on defeat")
			p.settle_map(setup, true, 600, true, {"mastered":true})
			expect(p.mastery[key] == maxi(before.get(key, 0), Profile.Codex.RANK[diff]), "Record highest only")
	expect(Mastery.total(Profile.new(path).mastery) == 18, "18 ranks persist")
	var backup := FileAccess.open(path, FileAccess.WRITE)
	backup.store_string("{")
	backup.close()
	expect(Mastery.total(Profile.new(path).mastery) == 18, "Backup keeps ranks")


func _play() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	app._profile = TestProfile.new(profile)
	checks()
	await crossing()
	await field_and_salt()
	app.select_difficulty(C.NORMAL)
	app.entrance.open("maps")
	await process_frame
	await process_frame
	expect(app.entrance.actions.cavern.get_node("Detail").text.contains("1/3"), "Progress in map picker")
	await capture("maps")
	app._open_stamps()
	app.book._select(Profile.STAMPS.keys().find("cavern"))
	await process_frame
	await process_frame
	expect(app.book.info.text.contains("1/3"), "Stamp guide")
	await capture("stamps")
	app._return_to_menu()
	app._switch_language()
	await scene_changed
	app = current_scene
	app.entrance.open("maps")
	await process_frame
	await process_frame
	await capture("maps-en")
	var run := start(S.CAVERN)
	light(run, 0)
	await physics_frame
	await physics_frame
	expect(run.fireflies.hint().contains("rings"), "English guide")
	run._finish(Run.Outcome.TIMED_OUT)
	await process_frame
	expect(app.overlay_summary.text.contains("Mastery") and not app.overlay_summary.text.contains("→"), "English review with no stale comparison")
	await capture("review-en")
	await leave()
	Run.Lang.english = false
	OS.delay_msec(220)
	print("Beacon mastery finished with ", failures, " failure(s).")
	quit(int(failures > 0))
