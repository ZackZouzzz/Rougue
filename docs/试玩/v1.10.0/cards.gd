extends SceneTree
const Build = preload("res://game/progression/run_progression.gd")
const Config = preload("res://game/content/combat_config.gd")
func _initialize() -> void:
	for spell in [Config.ICE,Config.VOLT]:
		var incompatible := [&"upg_resonance",&"upg_chain_react"]
		if spell==Config.VOLT:
			incompatible.append_array([&"upg_split",&"upg_boomerang",&"upg_refract"])
		var bins: Array[int] = [0,0,0,0]
		var example := 0
		for i in range(1,10001):
			var build=Build.new()
			build.set_starting_spell(spell)
			build.set_run_seed(i)
			build.grant_experience(3)
			build.open_next_offer()
			var n := 0
			for id in build.offer_options:
				if id in incompatible:
					n+=1
			if n==3 and example==0:
				example=i
				print("First all-incompatible offer ", i," ",build.offer_options)
			bins[n]+=1
			if i==8042:
				print("8042 ",spell," ",build.offer_options)
			build.free()
		print(spell, " ",bins)
	quit()
