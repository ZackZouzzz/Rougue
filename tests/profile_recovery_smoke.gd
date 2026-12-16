extends SceneTree
## A malformed older file must never interrupt loading its healthy counterpart.
const Profile = preload("res://game/progression/player_profile.gd")
var failures := 0
var path := "user://profile-recovery-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]


func _check(ok: bool, label: String) -> void:
	print("PASS | " if ok else "FAIL | ", label)
	failures += int(not ok)


func _write(file_path: String, data: Dictionary) -> void:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data) + "\n")
	file.close()


func _initialize() -> void:
	var saved := Profile.new(path)
	saved.select_difficulty(Profile.Config.HARD)
	saved.unlock_expedition()
	saved.unlock_hero(Profile.Heroes.THUNDERCALLER)
	saved.select_loadout(Profile.Heroes.NIGHTWATCH, Profile.Config.FIRE)
	saved.settle("wasteland", Profile.Config.HARD, true, 5400, {"fire_build": true})
	saved.record_watch(Profile.Watch.ELITE, Profile.Heroes.LAMPLIGHTER, 3, 3600, true)
	var expected := saved._data()
	var original := FileAccess.get_sha256(path)
	var invalid := {"unlocked_heroes": null, "selected_hero": [], "secondary_spell": {},
		"expedition_unlocked": "yes"}
	for field in invalid:
		var legacy := {"schema_version": 1, "frost_unlocked": false}
		legacy[field] = invalid[field]
		for primary in [true, false]:
			_write(path, legacy if primary else expected)
			_write(path + ".bak", expected if primary else legacy)
			var recovered := Profile.new(path)
			var label := "%s in v1 %s" % [field, "primary" if primary else "backup"]
			_check(recovered._data() == expected, "Keep current hero, difficulty, codex and stamp with invalid " + label)
			_check(FileAccess.get_sha256(path) == original and FileAccess.get_sha256(path + ".bak") == original,
				"Both copies repaired after invalid " + label)
	for version in [2, 3]:
		var bad := expected.duplicate(true)
		bad.schema_version = version
		bad.expedition_unlocked = "yes"
		_write(path, bad)
		_write(path + ".bak", expected)
		_check(Profile.new(path)._data() == expected and FileAccess.get_sha256(path) == original,
			"Reject invalid v%d unlock field and restore from the good copy" % version)
	_write(path, {"schema_version": 1, "frost_unlocked": true})
	_write(path + ".bak", expected)
	var mixed := Profile.new(path)
	var combined := expected.duplicate(true)
	combined.frost_unlocked = true
	_check(mixed._data() == combined and Profile.new(path)._data() == combined,
		"Merge the old frost unlock with the newer ledger, watch, expedition and loadout")
	_write(path, {"schema_version": 1, "frost_unlocked": true})
	_write(path + ".bak", {"schema_version": 1, "frost_unlocked": false})
	var migrated := Profile.new(path)
	_check(migrated.frost_unlocked and migrated.selected_difficulty == Profile.Config.EASY
		and Profile.new(path)._data() == migrated._data(), "Minimal v1 profile still migrates exactly once")
	_watch_copies(expected)
	print("Profile recovery smoke finished with %d failure(s)." % failures)
	quit(int(failures > 0))


func _watch_copies(expected: Dictionary) -> void:
	var left := expected.duplicate(true)
	var right := expected.duplicate(true)
	left.watch = {"elite_ms": 61000, "best": 17, "extracted": 6, "mastered": ["nightwatch"]}
	right.watch = {"elite_ms": 54000, "best": 14, "extracted": 12, "mastered": ["lamplighter"]}
	left.selected_difficulty = "normal"
	for primary in [left, right]:
		_write(path, primary)
		_write(path + ".bak", right if primary == left else left)
		var combined := Profile.new(path)
		_check(combined.watch.best == 17 and combined.watch.extracted == 12 and combined.watch.elite_ms == 54000,
			"Keep independent records from both valid copies")
		_check(combined.watch.mastered.size() == 2 and "lamplighter" in combined.watch.mastered
			and "nightwatch" in combined.watch.mastered, "Merge mastery by hero")
		_check(combined.selected_difficulty == primary.selected_difficulty and Profile.new(path).watch == combined.watch,
			"Keep primary preferences and persist the merged watch record")
	var legacy := left.duplicate(true)
	legacy.schema_version = 2
	legacy.erase("watch")
	legacy.erase("codex")
	legacy.stamps["mine"] = 90000
	_write(path, legacy)
	_write(path + ".bak", right)
	var restored := Profile.new(path)
	_check(restored.watch == right.watch and restored.selected_difficulty == Profile.Config.NORMAL,
		"A pre-watch primary preserves the newer backup record")
	_check(restored.codex.ranks.wasteland == 2 and restored.codex.ranks.mine == 1
		and restored.codex.wallets.wasteland == right.codex.wallets.wasteland
		and restored.codex.wallets.mine == 3 and Profile.new(path)._data() == restored._data(),
		"Keep the existing ledger while migrating only missing map stamps")
