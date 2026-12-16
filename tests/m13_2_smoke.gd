extends "res://tests/m12_8_smoke.gd"
## Controlled probes use real mobs and combat clocks. Ambient checks use the director unmodified.

func controlled(kind: String) -> Run:
	var run := start(S.WASTELAND)
	run.set_physics_process(false)
	run._director.enabled = true
	run.elapsed_ticks = 200
	run._player.position = Vector3.ZERO
	var p := run.patrol
	p.roster.erase(kind)
	p.roster.push_front(kind)
	var mob := run._director.add_chaser(Vector3(2.4,0,0))
	run._director.batch_member.emit(mob)
	expect(p.record.started == 1 and p.target.kind == kind, "First mark " + kind)
	return run


func step(run: Run, count := 1, tide := false) -> void:
	for i in count:
		run.elapsed_ticks += 1
		run.patrol.advance(run._director.get_children(), tide)


func shot(tag: String) -> void:
	for n in 3:
		await process_frame
	await capture(tag)


func variants() -> void:
	var run := controlled("crab")
	var p := run.patrol
	var mob := p.target.host
	run.objective.advance(Vector3.ZERO, true)
	step(run, 61)
	expect(mob.effective_damage(100) == 40, "Closed claws")
	await shot("crab")
	run._player.position.x = 4
	expect(mob.effective_damage(100) == 100, "Crab rear")
	run.objective.advance(run._player.position, true)
	expect(mob.shell_front.is_zero_approx(), "Recall opens claws")
	run.objective.advance(Vector3.ZERO, true)
	step(run, 119)
	expect(mob.shell_front.is_zero_approx(), "Recall respite")
	var id := mob.entity_id
	run.combat._resolve_hit(mob, 100000)
	expect(p.record.won == 1 and p.record.xp == 1 and p.claim(id) == 0, "One kill, one bonus")
	await process_frame
	step(run)
	run.elapsed_ticks = 900
	var next := run._director.add_chaser(Vector3.LEFT)
	run._director.batch_member.emit(next)
	expect(p.record.started == 2 and p.target.kind != "crab", "Two different roles")
	run.elapsed_ticks = p.deadline
	step(run)
	run.combat._resolve_hit(next, 100000)
	expect(p.record.won == 1 and p.record.xp == 1, "Late kill is regular")
	await leave()

	run = controlled("mirror")
	p = run.patrol
	for i in 12:
		run._player.position = Vector3(-3+i*.3,0,sin(i*.5))
		step(run, 15)
	expect(p.target._replaying and p.routes.has(p.target.host.entity_id) and p.target._track.size() == 12, "Recorded path")
	await shot("mirror")
	step(run, 301)
	expect(not p.target._replaying, "Replay expires")
	await leave()

	run = controlled("smith")
	p = run.patrol
	var friend := run._director.add_chaser(Vector3(2.4,0,2.4))
	step(run, 92)
	expect(friend.effective_damage(100) == 70, "Armor after windup")
	await shot("smith")
	run._player.position = Vector3(2.4,0,1.2)
	step(run)
	expect(friend.effective_damage(100) == 100 and not p.target._beam.visible, "Cut the link")
	run._player.position = Vector3.ZERO
	step(run, 336)
	expect(friend.armor_source != null, "Recasts after a gap")
	run.boss_spawned = true
	step(run)
	expect(friend.armor_source == null and p.banner().is_empty() and p.claim(p._seen[0].host.entity_id) == 0, "Boss clears armor and contract")
	await leave()


func elites() -> void:
	for kind in 3:
		var run := controlled("crab")
		var p := run.patrol
		p.affixes[0] = kind
		var mob := run._director.add_enemy(C.ELITE, Vector3(2,0,0))
		run._director.batch_member.emit(mob)
		var other := run._director.add_enemy(C.ELITE, Vector3(-3,0,2))
		run._director.batch_member.emit(other)
		expect(p.elite == mob and p.record.traits.size() == 1 and not other.has_node("PatrolTitle"), "Single enchant")
		var ally := run._director.add_chaser(Vector3(3,0,2))
		match kind:
			0:
				step(run)
				expect(mob.effective_damage(100) == 65, "Shell facing")
				run._player.position = Vector3.RIGHT*3
				expect(mob.effective_damage(100) == 165, "Rear vulnerable")
				await shot("shell")
			1:
				for i in 8:
					mob.position.z += .4
					step(run)
				expect(p.routes.has(ally.entity_id), "Pathfinder queue")
			2:
				step(run, 62)
				expect(p._strike == 1 and p._warning.visible, "First warning")
				await shot("echo")
				var hp := run.health.current_health
				run._player.position = Vector3(1.7,0,1.5)
				step(run, 80)
				expect(p._strike == 2 and run.health.current_health == hp, "Step away and retarget")
				step(run, 1, true)
				expect(p._strike == 0 and not p._warning.visible, "Flood cancels echo")
				step(run, 62)
				expect(p._strike == 1, "Warning rearms")
				var charge := run._director.add_enemy(C.CHARGER, Vector3.LEFT*3) as Run.Patrol.Charger
				charge.phase = charge.Phase.WARNING
				step(run)
				expect(p._strike == 0 and not p._warning.visible, "No overlap with dash")
		run.combat._resolve_hit(mob, 100000)
		await process_frame
		step(run)
		expect(p.routes.is_empty() and not is_instance_valid(p.elite), "Elite death clears followers")
		await leave()


func contracts() -> void:
	for task in [1,2]:
		for success in [true,false]:
			var run := controlled("mirror")
			var p := run.patrol
			p.second_task = task
			run.combat._resolve_hit(p.target.host, 9999)
			await process_frame
			run.elapsed_ticks = 920
			var second := run._director.add_chaser(Vector3(2,0,1))
			run._director.batch_member.emit(second)
			expect(p.task == task and p.record.tasks == [0,task], "Second objective assigned")
			if task == 1 and success:
				run.objective.advance(Vector3.ZERO, true)
				await shot("lure")
			if task == 2 and not success:
				run._damage_actor(run._player, 1, &"chaser")
				step(run)
			run.combat._resolve_hit(second,9999)
			expect(p.record.won == (2 if success else 1) and p.record.xp == (3 if success else 1), "Conditional reward")
			await leave()


func ambient() -> void:
	var app := current_scene
	var easy := start(S.WASTELAND, C.EASY)
	expect(easy.patrol == null and easy.progression.equipped_spells() == [C.FIRE], "Easy isolation")
	await leave()
	for level in MAPS:
		var run := start(level)
		var p := run.patrol
		var rng_state := run._director._rng.state
		var order := p.roster.duplicate()
		var deck := p.affixes.duplicate()
		var task := p.second_task
		run._director.enabled = true
		run.elapsed_ticks = 190
		run._director._spawn_batch(0,Vector3.ZERO)
		expect(run.enemy_count() <= run._director.population_cap(), "Cap")
		if is_instance_valid(p.target):
			expect(p.target.host.move_speed <= 1.6 and p.record.started == 1, "One existing slot")
			var now := run.elapsed_ticks
			app._set_view(app.View.PAUSED)
			await process_frame
			await process_frame
			if level == S.WASTELAND:
				await capture("pause")
			expect(run.elapsed_ticks == now and app.overlay_summary.text.contains("巡猎"), "Pause")
			app._resume()
		run._finish(Run.Outcome.TIMED_OUT)
		if level == S.WASTELAND:
			await shot("report")
		app._open_retry()
		app._confirm_retry()
		var retry := app.active_run as Run
		expect(retry.patrol.roster == order and retry.patrol.affixes == deck and retry.patrol.second_task == task and retry.patrol.record.started == 0, "Reproduced " + String(level))
		expect(retry._director._rng.state == rng_state, "No spawn RNG drift")
		await leave()


func _play() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	await variants()
	await elites()
	await contracts()
	await ambient()
	current_scene._switch_language()
	await scene_changed
	var run := controlled("mirror")
	step(run)
	expect(run.patrol.banner().contains("Mirror") and run.patrol.pause_text().contains("XP"), "English hunt")
	await shot("english")
	await leave()
	Run.Lang.english = false
	OS.delay_msec(220)
	print("Patrol finished with ", failures, " failure(s).")
	quit(int(failures > 0))
