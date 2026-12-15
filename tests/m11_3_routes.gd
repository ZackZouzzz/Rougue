extends SceneTree
## The same script also runs externally against 1.26.0. No grants, healing or forced targets.
const Run = preload("res://game/run/run.gd")
const Setup = preload("res://game/run/run_setup.gd")
const Config = preload("res://game/content/combat_config.gd")
const H = Setup.Heroes
const PLANS := {
	"overload": [H.LAMPLIGHTER, Config.VOLT, "fire_ignite volt_shock fire_embers fire_spread volt_field volt_pulse"],
	"twister": [H.LAMPLIGHTER, Config.WIND, "fire_ignite fire_embers wind_pressure wind_pull wind_vortex fire_spread"],
	"magnet": [H.NIGHTWATCH, Config.VOLT, "ice_chill ice_cold ice_freeze volt_shock volt_field volt_pulse"],
	"mist": [H.LAMPLIGHTER, Config.ICE, "fire_ignite fire_embers ice_chill ice_steps ice_trail fire_spread"],
	"crystal": [H.LAMPLIGHTER, Config.ICE, "fire_ignite fire_embers fire_spread ice_chill ice_pierce ice_shuttle ice_split"],
	"storm": [H.THUNDERCALLER, Config.WIND, "volt_shock volt_field volt_pulse wind_pressure wind_orbit wind_blades"]
}


func _initialize() -> void:
	_compare.call_deferred()


func _compare() -> void:
	var comparison := "--markets" in OS.get_cmdline_user_args()
	var risk := "--accept" in OS.get_cmdline_user_args()
	var codex := "--codex" in OS.get_cmdline_user_args()
	var choices := {"overload": &"book_flare", "twister": &"book_wind", "magnet": &"book_ice",
		"mist": &"book_mist", "crystal": &"book_spread", "storm": &"book_arc"}
	var chapter_rewards := "--chapters" in OS.get_cmdline_user_args()
	var wind_first := "--wind-first" in OS.get_cmdline_user_args()
	var shots := OS.get_environment("ROUGUE_FUSION_SHOTS")
	for style in PLANS:
		if "--storm-only" in OS.get_cmdline_user_args() and style != "storm":
			continue
		if comparison and "--all-builds" not in OS.get_cmdline_user_args() and style not in ["overload", "magnet", "mist"]:
			continue
		if wind_first and style not in ["twister", "storm"]:
			continue
		if not shots.is_empty() and style not in ["overload", "twister", "mist"]:
			continue
		var plan: Array = PLANS[style]
		for value in ([9413] if not shots.is_empty() else [9413, 11011, 1729]):
			var run := load("res://game/run/full_run.tscn").instantiate() as Run
			var difficulty := Config.NORMAL
			if comparison:
				difficulty = Config.NIGHTMARE if "--night" in OS.get_cmdline_user_args() else Config.HARD
			run.setup = Setup.new(Setup.WASTELAND, value, {1: Setup.player_pick(plan[0], plan[1])}, difficulty)
			root.add_child(run)
			var p := run.progression
			if chapter_rewards or "--pool-only" in OS.get_cmdline_user_args():
				# Load all first-clear licenses, never grant the skills themselves.
				var earned: Array[StringName] = [&"chapter_coals", &"chapter_rime", &"chapter_rod", &"chapter_chime", &"chapter_fuse", &"chapter_dawn"]
				p.set("chapter_pool", earned)
			if codex:
				var pool: Array[StringName] = [choices[style]]
				p.set("chapter_pool", pool)
			var build := String(plan[2]).split(" ")
			if wind_first:
				build = ("wind_pressure wind_pull fire_ignite fire_embers wind_vortex fire_spread" if style == "twister"
					else "wind_pressure wind_orbit volt_shock volt_field volt_pulse wind_blades").split(" ")
			var cards := PackedStringArray()
			var base := StringName("fusion_" + style)
			var plus := StringName("legend_" + style)
			while run.elapsed_ticks < 7200 and run.outcome == Run.Outcome.ACTIVE:
				while p.offer_id != 0:
					if p.level == 1 and p.has_method("track"):
						p.call("track", p.offer_id, base)
					var pick := p.offer_options[0]
					for wanted in build:
						var id := StringName(wanted)
						if p.upgrade_stacks.has(id):
							continue
						while id not in p.offer_options and p.rerolls > 0 and not p.has_method("track"):
							if not p.reroll(p.offer_id):
								break
						pick = id if id in p.offer_options else p.offer_options[0]
						break
					for id in [base, plus]:
						if id in p.offer_options:
							pick = id
					if chapter_rewards and String(p.offer_options[2]).begins_with("chapter_"):
						pick = p.offer_options[2]
					if codex and choices[style] in p.offer_options:
						pick = choices[style]
					cards.append("%s@%.1f" % [pick, run.elapsed_ticks / 60.0])
					if not run.choose_upgrade(p.offer_id, pick):
						quit(1)
						return
					p.open_next_offer()
				if comparison:
					var ev = run.get("events")
					if ev.kind != "":
						var pick: String = ev.options[0] if risk and ev.kind == "market" else "skip"
						if not ev.choose(run, ev.ticket, pick):
							quit(1)
							return
						cards.append("%s@%.1f" % [pick, run.elapsed_ticks / 60.0])
				var angle := run.elapsed_ticks * 0.014
				var target := Vector3(cos(angle) * 4.4, 0, sin(angle) * 3.8)
				var pos := run._player.position
				run.touch_movement = Vector2(target.x - pos.x, target.z - pos.z).limit_length()
				if "--steer" in OS.get_cmdline_user_args():
					var avoid := Vector2.ZERO
					for foe in run._director.get_children():
						var away := pos - (foe as Node3D).position
						if away.length() < 2.2:
							avoid += Vector2(away.x, away.z).normalized() * clampf(2.2 - away.length(), 0, 1.5)
					run.touch_movement = (run.touch_movement.normalized() + avoid.limit_length(1.2)).normalized()
				await physics_frame
				if not shots.is_empty() and run.combat.elemental.skills.get("fusion").activations > 0:
					for tick in 5:
						await physics_frame
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png(shots.path_join(style + ".png"))
					break
			var count := -1
			if p.has_method("track"):
				count = run.combat.elemental.skills.get("fusion").activations
			print("ROUTE ", style, " ", value, " ticks=", run.elapsed_ticks, " hp=", run.health.current_health,
				" kills=", run.defeated_count, " triggers=", count, " lv=", p.level, " ", ",".join(cards))
			run.queue_free()
			await process_frame
	OS.delay_msec(200)
	quit()
