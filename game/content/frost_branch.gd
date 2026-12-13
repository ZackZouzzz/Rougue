extends RefCounted
## Only the single-player Lone Lamp setup supplies a branch. Never mutate the catalog.

const Config = preload("res://game/content/combat_config.gd")
const STOCK := &"stock"
const SHUTTLE := &"ice_shuttle"
const HAIL := &"hail"
const IDS := [STOCK, SHUTTLE, HAIL]
const NAMES := {STOCK: "原装", SHUTTLE: "冰梭", HAIL: "霰雨"}
const HALF_ANGLE := 18.0


static func rule(id: StringName) -> Dictionary:
	var ice := Config.spell(Config.ICE).duplicate(true)
	match id:
		SHUTTLE:
			ice.projectileCount = 1
			ice.baseDamage = float(ice.baseDamage) * 1.8
			ice.pierce = int(ice.pierce) + 3
		HAIL:
			ice.projectileCount = 3
			ice.baseDamage = float(ice.baseDamage) * 0.75
			ice.pierce = maxi(0, int(ice.pierce) - 1)
	return ice


static func hail_angle(index: int) -> float:
	# Preserve the three original lanes. Fill the gaps with multicast needles.
	if index < 3:
		return deg_to_rad((index - 1) * HALF_ANGLE)
	var extra := index - 3
	var side := -1.0 if extra % 2 == 0 else 1.0
	return deg_to_rad(side * HALF_ANGLE / (2 + extra / 2))
