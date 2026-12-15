extends SceneTree
## Compare the compact solo field with an exact one-node-per-drop reference.
## Exercise partial stacks, repeated passes, magnets, XP-only collection and relics.
const Progress = preload("res://game/progression/run_progression.gd")
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, label: String) -> void:
	if not ok:
		if failures < 5:
			push_error("FAIL | " + label)
		failures += 1


func _run() -> void:
	for seed_id in [9413, 8042, 1729]:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_id
		var compact := Progress.new()
		var exact := Progress.new()
		exact.compact_drops = false
		root.add_child(compact)
		root.add_child(exact)
		var total := 0
		var relics := 0
		for wave in 4:
			for i in 3200:
				var point := Vector3(rng.randf_range(-4.0, 4.0), 0, rng.randf_range(-4.0, 4.0))
				var relic := i % 173 == 0
				var xp := 0 if relic else rng.randi_range(1, 12)
				compact.drop_experience(point, xp, relic)
				exact.drop_experience(point, xp, relic)
				total += xp
				relics += int(relic)
			_expect(compact.drop_count() == exact.drop_count(), "Logical drops before pickup")
			_expect(compact.get_child_count() < exact.get_child_count(), "Dense cells are compacted")
			for step in 48:
				var angle := TAU * float(step) / 48.0
				var pos := Vector3(cos(angle), 0, sin(angle)) * (wave + 0.5)
				var xp_only := step % 11 == 0
				var bonus := 0.7 if xp_only else 0.12
				var extra := 0.2 if step % 3 == 0 else 0.0
				var a := compact.collect_near(pos, bonus, xp_only, extra)
				var b := exact.collect_near(pos, bonus, xp_only, extra)
				checks += 1
				_expect(a == b and compact.free_upgrades == exact.free_upgrades
					and compact.drop_count() == exact.drop_count(), "Pickup mismatch %d/%d/%d" % [seed_id, wave, step])
			await process_frame
		compact.collect_near(Vector3.ZERO, 10.0)
		_expect(compact.experience == total and compact.free_upgrades == relics, "Conserve XP and relics")
		_expect(compact.drop_count() == 0 and compact._experience_field._cells.is_empty(), "Fully drained")
		compact.queue_free()
		exact.queue_free()
		await process_frame
	print("Crystal pickup %d comparisons finished with %d failure(s)." % [checks, failures])
	quit(int(failures > 0))
