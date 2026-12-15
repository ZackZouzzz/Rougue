extends SceneTree
## Run this same external script in both checkouts. No synthetic XP, healing or enemies.
const Run = preload("res://game/run/run.gd")
const Setup = preload("res://game/run/run_setup.gd")
const Config = preload("res://game/content/combat_config.gd")


func _initialize() -> void:
	_compare.call_deferred()


func _compare() -> void:
	for style in ["volt", "ice", "wind"]:
		var mode := Config.NORMAL
		for value in [9413, 11011, 1729]:
			var run := load("res://game/run/full_run.tscn").instantiate() as Run
			var pick := Setup.player_pick(Setup.Heroes.THUNDERCALLER, Config.ICE)
			if style == "ice":
				pick = Setup.player_pick(Setup.Heroes.NIGHTWATCH, Config.VOLT)
			elif style == "wind":
				pick = Setup.player_pick(Setup.Heroes.NIGHTWATCH, Config.WIND)
			run.setup = Setup.new(Setup.WASTELAND, value, {1: pick}, mode)
			root.add_child(run)
			var cards := PackedStringArray()
			var progress := run.progression
			while run.elapsed_ticks < 10800 and run.outcome == Run.Outcome.ACTIVE:
				while progress.offer_id != 0:
					var card := progress.offer_options[0]
					for id in progress.offer_options:
						if String(id).begins_with(style + "_"):
							card = id
							break
					cards.append("%s@%.1f" % [card, run.elapsed_ticks / 60.0])
					if not run.choose_upgrade(progress.offer_id, card):
						quit(1)
						return
					progress.open_next_offer()
				var angle := run.elapsed_ticks * 0.014
				var target := Vector3(cos(angle) * 4.4, 0, sin(angle) * 3.8)
				var pos := run._player.position
				run.touch_movement = Vector2(target.x - pos.x, target.z - pos.z).limit_length()
				await physics_frame
			print("ROUTE ", style, " ", value, " ticks=", run.elapsed_ticks, " hp=", run.health.current_health,
				" kills=", run.defeated_count,
				" lv=", progress.level, " ", ",".join(cards))
			run.queue_free()
			await process_frame
	OS.delay_msec(200)
	quit()
