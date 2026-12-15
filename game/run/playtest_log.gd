extends RefCounted

const Run = preload("res://game/run/run.gd")
const Profile = preload("res://game/progression/player_profile.gd")
const Heroes = preload("res://game/content/hero_catalog.gd")
const Config = preload("res://game/content/combat_config.gd")


static func directory_for(profile_path: String) -> String:
	return "user://playtest_runs" if profile_path == Profile.DEFAULT_PATH else profile_path.get_basename() + "-runs"


static func write(run: Run, profile_path: String) -> bool:
	var directory := directory_for(profile_path)
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory)) != OK:
		return false
	var name := "%d-%d-%d.json" % [int(Time.get_unix_time_from_system() * 1000), OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(directory.path_join(name), FileAccess.WRITE)
	if file == null:
		return false
	var players: Array[Dictionary] = []
	for pick in run.setup.selections.values():
		var spells := PackedStringArray([Heroes.definition(pick.hero_id).primary_spell])
		if pick.secondary_spell != &"":
			spells.append(pick.secondary_spell)
		players.append({"hero_id": pick.hero_id, "starting_spells": spells, "charm": pick.get("charm", &"")})
	var wearers := []
	if run.party != null:
		for member in run.party.members.values():
			wearers.append(_charm_record(member.health.charm))
	else:
		wearers.append(_charm_record(run.health.charm))
	var outcome: String = "LEFT" if run.outcome == Run.Outcome.ACTIVE else Run.Outcome.keys()[run.outcome]
	return file.store_line(JSON.stringify({
		"level_id": run.setup.level_id,
		"events": run.events.history, "event_materials": run.events.materials,
		"echo_lab": {"casts": run.combat.elemental.fuse.casts, "hits": run.combat.elemental.fuse.hits,
			"returns": run.combat.elemental.fuse.returns, "echoes": run.combat.elemental.fuse.echoes,
			"echo_hits": run.combat.elemental.fuse.echo_hits, "pairs": run.combat.elemental.fuse.pairs} if run.setup.echo_trial else {},
		"waves_cleared": run.watch.cleared if run.watch else 0,
		"specialized": run.setup.specialized,
		"weekly_index": run.setup.weekly_index,
		"weekly_rules": Profile.Weekly.rules_for(run.setup.weekly_index),
		"contract": run.setup.contract,
		"mode": "contract" if run.setup.contract != "" else "weekly" if run.setup.weekly else run.setup.watch_mode if run.watch else "echo_lab" if run.setup.echo_trial else "salt_lab" if run.tide_trial else ("expedition" if run.setup.journey else ("lone_lamp" if run.setup.lone_lamp else "standard")),
		"salt_lab": {"casts": run.combat.elemental.wake.casts, "hits": run.combat.elemental.wake.hits,
			"freezes": run.combat.elemental.wake.freezes, "boss_slows": run.combat.elemental.wake.boss_slows,
			"shields": run.health.shields_earned, "shells": run.shells_spawned} if run.tide_trial else {},
		"expedition": run.setup.expedition,
		"ember_zones": run.combat.elemental.ember_zones,
		"frost_branch": run.setup.frost_branch,
		"challenge_casts": run.combat.elemental.frost_casts,
		"challenge_hits": run.combat.elemental.frost_hits,
		"boss_seconds": run.boss_seconds(),
		"remaining_hp": run.health.current_health,
		"difficulty_id": run.setup.difficulty_id,
		"seed": run.run_seed,
		"rechallenge": run.setup.is_rechallenge,
		"players": players,
		"charms": wearers if run.level_id == run.RunSetup.WASTELAND or run.setup.journey else [],
		"ferry_route": {"bridge_open": run.ferry.bridge_open, "tower_cleared": run.ferry.tower_cleared,
			"shots": run.ferry.beam.shots, "interrupts": run.ferry.beam.interrupts} if run.ferry != null else {},
		"first_station": run.objective.first_charge_station,
		"first_crossing": run.ferry.first_crossing if run.ferry != null else &"",
		"charge_interruptions": run.objective.charge_interruptions,
		"elapsed_seconds": float(run.elapsed_ticks) / Engine.physics_ticks_per_second,
		"outcome": outcome,
		"defeat_source": run.defeat_source if outcome == "DEFEATED" else &"",
		"ticks_per_second": Engine.physics_ticks_per_second,
		"combat": run.stats,
		"config_fingerprint": Config.fingerprint(),
	}))


static func _charm_record(charm: RefCounted) -> Dictionary:
	return {"id": charm.id, "uses": charm.uses, "total": charm.total, "stations": charm.stations}
