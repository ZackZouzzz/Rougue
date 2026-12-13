extends SceneTree
## Same seed, route and lamp timing for both secondaries. Normal combat, no forced drops or damage.
const Run = preload("res://game/run/run.gd")
const Setup = preload("res://game/run/run_setup.gd")
const App = preload("res://game/app/app.gd")
const Config = preload("res://game/content/combat_config.gd")
var failures := 0


func _initialize() -> void:
	_compare.call_deferred()


func _compare() -> void:
	for level in Setup.ECHO_LEVELS:
		for orbit in [false, true]:
			var run := App.LEVEL_SCENES[level].instantiate() as Run
			run.setup = Setup.new(level, 10204)
			root.add_child(run)
			var center := Vector3(-4.0, 0, 0) if run.mine != null else Vector3.ZERO
			var sign_x := 1
			var cards := PackedStringArray()
			var progress := run.progression
			while run.elapsed_ticks < 3600 and run.outcome == Run.Outcome.ACTIVE:
				if progress.offer_id != 0:
					var card := progress.offer_options[0]
					for option in [&"upg_bright_lantern", &"upg_recall_nova", &"upg_resonance", &"upg_multicast"]:
						if option in progress.offer_options:
							card = option
							break
					cards.append(String(card).trim_prefix("upg_"))
					if not run.choose_upgrade(progress.offer_id, card):
						quit(1)
						return
				var pos := run._player.position
				var target := center + Vector3.RIGHT * 5 * sign_x
				if orbit:
					var angle := run.elapsed_ticks * 0.018
					target = center + Vector3(cos(angle) * 4.2, 0, sin(angle) * (1.04 if run.mine != null else 3.8))
				elif absf(pos.x - target.x) < 0.25:
					sign_x *= -1
				run.touch_movement = Vector2(target.x - pos.x, target.z - pos.z).limit_length()
				if run.elapsed_ticks % 540 in [12, 270]:
					run.request_lamp_toggle()
				await physics_frame
			var fuse := run.combat.elemental.fuse
			var ok := fuse.casts > 0 and fuse.echoes <= 7 and fuse.echoes > 0 and not cards.is_empty()
			if progress.spell_level(Config.FIRE) > 0:
				ok = ok and run.combat.reaction_count == 0
			else:
				ok = ok and fuse.pairs == 0
			failures += int(not ok)
			print("ROUTE ", level, " ", "orbit" if orbit else "straight", " ticks=", run.elapsed_ticks, " hp=", run.health.current_health,
				" kills=", run.defeated_count, " casts=", fuse.casts, " hits=", fuse.hits, " returns=", fuse.returns,
				" echo=", fuse.echoes, " echo_hits=", fuse.echo_hits, " pairs=", fuse.pairs, " steam=", run.combat.reaction_count,
				" cards=", ",".join(cards))
			run.queue_free()
			await process_frame
	OS.delay_msec(140)
	print("M10.2.4 routes finished with %d failure(s)." % failures)
	quit(failures)
