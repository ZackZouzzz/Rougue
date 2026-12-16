extends "res://tests/m12_8_smoke.gd"
## Compare candidate rolls and placements with the patrol listener connected or disconnected.
func sample(level: StringName, difficulty: StringName, active: bool) -> Array:
	var run := start(level, difficulty)
	run.set_physics_process(false)
	var d := run._director
	d.enabled = true
	if not active:
		d.batch_member.disconnect(run.patrol._member)
	for i in 12:
		run.elapsed_ticks = (4 + 3*i) * 60
		run.patrol.advance(d.get_children(), false)
		d._spawn_batch(i%3, run._player.position, i == 2)
		expect(run.enemy_count() <= d.population_cap(), "Cap on " + String(level))
	var rolls := [d._rng.state]
	for enemy in d.get_children():
		rolls.append([enemy.config_id, enemy.position])
	if active:
		expect(run.patrol.record.started <= 2 and run.patrol.record.traits.size() <= 1, "Bounded cohort")
	return rolls


func _play() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	for level in MAPS:
		for difficulty in [C.NORMAL, C.HARD, C.NIGHTMARE]:
			var baseline := sample(level, difficulty, false)
			await leave()
			var tagged := sample(level, difficulty, true)
			expect(baseline == tagged, "Roster/positions/RNG drift " + String(level) + String(difficulty))
			print("BUDGET ",level, " ", difficulty, " population ", tagged.size()-1, " identical ", baseline == tagged)
			await leave()
	OS.delay_msec(220)
	print("Budget finished with ", failures, " failure(s).")
	quit(int(failures > 0))
