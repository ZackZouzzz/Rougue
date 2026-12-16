extends SceneTree
const Config = preload("res://game/content/combat_config.gd")
const Run = preload("res://game/run/run.gd")
const Setup = preload("res://game/run/run_setup.gd")
const Snapshot = preload("res://game/run/coop_snapshot.gd")
const Status = preload("res://game/combat/enemy_status.gd")
var failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _check(ok: bool, message: String) -> void:
	print("PASS | " if ok else "FAIL | ", message)
	failures += int(not ok)


func _start(peer := 0, difficulty := Config.NORMAL) -> Run:
	var run := load("res://game/run/full_run.tscn").instantiate() as Run
	var pick := Setup.player_pick(Setup.Heroes.LAMPLIGHTER, &"")
	run.setup = Setup.new(Setup.WASTELAND, 1729, {1: pick, 2: pick} if peer else {}, difficulty)
	run.is_hosted = peer == 1
	run.is_replica = peer == 2
	run.local_peer_id = maxi(1, peer)
	root.add_child(run)
	run.set_physics_process(false)
	run.combat.auto_cast = false
	run._director.enabled = false
	if run.fire_trail:
		run.fire_trail._spread = run.fire_trail._spread.duplicate()
		run.fire_trail._spread.chance = 1.0
	return run


func _target(run: Run, x: float, hp := 100):
	var enemy = run._director.add_chaser(Vector3(x, 0, -1))
	enemy.health = hp
	enemy.move_speed = 0
	return enemy


func _advance(run: Run, tick: int) -> void:
	run.elapsed_ticks = tick
	run.fire_trail.advance(tick, run._director.get_children(), run.combat)


func _verify() -> void:
	var status := Status.new()
	status.ignite(180, 30, 1.5)
	var ticks := []
	for i in range(1, 181):
		var damage := status.advance_tick()
		if damage:
			ticks.append([i, damage])
	_check(ticks == [[30, 1], [60, 2], [90, 1], [120, 2], [150, 1], [180, 2]], "3 seconds deal exactly 9")
	for i in 60:
		status.ignite(180, 30, 1.5)
		var damage := status.advance_tick()
		if i == 29 or i == 59:
			_check(damage == (1 if i == 29 else 2), "Refreshing retains cadence and fraction")
	status.ignite(240, 30, 3.0)
	status.ignite(180, 30, 1.5)
	var total := 0
	for i in 240:
		total += status.advance_tick()
	_check(total == 24 and status.burn_ticks == 0, "Weaker fire cannot overwrite lantern fire")
	var easy := _start(0, Config.EASY)
	_check(easy.fire_trail == null, "Easy has no trail")
	easy.free()
	var run := _start()
	for id in [Config.FireTree.ROOT, Config.FireTree.EMBERS, Config.FireTree.SPREAD, Config.FireTree.CHAIN]:
		run.progression.grant_upgrade(id)
	var source = _target(run, -2, 27)
	var one = _target(run, -1.5)
	var two = _target(run, -2.7)
	var three = _target(run, -1.1)
	var far = _target(run, 3.0)
	one.status.apply_element(&"ICE", 300)
	run.combat.elemental._apply_spell(Config.spell(Config.FIRE), source, 18.0, false, false, {}, Vector3.ZERO)
	for tick in range(1, 181):
		run.combat.advance_statuses(run._director.get_children())
		_advance(run, tick)
	_check(run.defeated_count == 1 and run.fire_trail.fields.size() == 1, "Final burn tick kills once and leaves a field")
	_check(one.status.burn_generation == 1 and two.status.burn_generation == 1 and three.status.burn_ticks == 0
		and far.status.burn_ticks == 0, "Only the two nearest targets catch fire")
	_check(one.status.aura == &"ICE" and is_equal_approx(one.status.burn_damage, 0.9), "Transfer never triggers reactions")
	paused = true
	run.set_physics_process(true)
	await process_frame
	await process_frame
	run.set_physics_process(false)
	paused = false
	_check(run.elapsed_ticks == 180 and one.status.burn_ticks == 180, "Pause preserves burn and field clock")
	if DisplayServer.get_name() != "headless":
		run.combat._launch_bolt(Vector3(-0.7, 0, 1), Vector3.LEFT)
		run.combat._launch_bolt(Vector3(0.7, 0, 1), Vector3.RIGHT)
		run.combat.bolts.get_child(1).empower()
		await process_frame
		await RenderingServer.frame_post_draw
		var volley := run.combat.elemental._volley
		_check(volley._parts.size() == 2 and volley._parts.all(func(part):
			return part.visible_instance_count == 1 and part.mesh.get_surface_count() == 2),
			"Plain and empowered batches each render a tip and tail")
		_check(run._director._crowd._flames.visible_instance_count == 2, "Both transferred flames rendered")
		var folder := OS.get_environment("ROUGUE_CROWD_SHOTS")
		if not folder.is_empty():
			root.get_texture().get_image().save_png(folder.path_join("fire.png"))
	run.combat._resolve_hit(one, 100)
	_advance(run, 181)
	_check(three.status.burn_generation == 2 and is_equal_approx(three.status.burn_damage, 0.54)
		and run.fire_trail.fields.size() == 1, "Second generation weakens and creates no field")
	var next = _target(run, -0.8)
	run.combat._resolve_hit(three, 100)
	_advance(run, 182)
	_check(next.status.burn_ticks == 0 and run.fire_trail.transfers == 3, "No third generation")
	run.fire_trail._leave_field(Vector3(-1, 0, -1), 180, run.combat)
	for tick in range(183, 361):
		_advance(run, tick)
	_check(next.health == 88 and far.health == 100 and run.fire_trail.fields.is_empty(), "Overlapping fields tick once and expire")
	for i in 12:
		run.fire_trail._leave_field(Vector3(i, 0, 0), 361, run.combat)
	run.fire_trail._leave_field(Vector3.ZERO, 362, run.combat)
	_check(run.fire_trail.fields.size() == 8 and run.fire_trail.fields[0].end == 542, "Field cap and refresh")
	run.free()
	var host := _start(1)
	var victim = _target(host, 2, 1)
	_target(host, 2.5)
	host.party.members[2].combat.elemental._apply_spell(Config.spell(Config.FIRE), victim, 18.0, true, false, {}, Vector3.ZERO)
	_advance(host, 1)
	await process_frame # Drain queue_free before simulating the next network update.
	var state := Snapshot.capture(host, 2)
	_check(state.fields.size() == 1 and state.fields[0][0] == [0, 1] and state.enemies.size() == 1
		and state.enemies[0][6] == 180, "Guest lethal hit shares field and burn snapshot")
	var client := _start(2)
	var snapshot := Snapshot.new()
	_check(client.fire_trail == null, "Replica never simulates trail damage")
	snapshot._apply_enemies(client, state.enemies)
	snapshot._sync_fields(client, state.fields)
	if DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(client._director._crowd._flames.visible_instance_count == 1, "Replica renders the burn marker")
		_check(snapshot._fields.size() == 1, "Replica renders ordinary map fields")
		snapshot._sync_fields(client, [])
		_check(snapshot._fields.is_empty(), "Replica removes stale fields")
	client.free()
	host.free()
	await process_frame
	OS.delay_msec(140) # Release map music on the mixer thread.
	print("M10.2.1 smoke finished with %d failure(s)." % failures)
	quit(failures)
