extends RefCounted
## Recipes refer to learned skill IDs, never elemental auras or translated strings.
const TWISTER := &"fusion_twister"
const TWISTER_PLUS := &"legend_twister"
const OVERLOAD := &"fusion_overload"
const OVERLOAD_PLUS := &"legend_overload"
const MAGNET := &"fusion_magnet"
const MAGNET_PLUS := &"legend_magnet"
const MIST := &"fusion_mist"
const MIST_PLUS := &"legend_mist"
const STORM := &"fusion_storm"
const STORM_PLUS := &"legend_storm"
const CRYSTAL := &"fusion_crystal"
const CRYSTAL_PLUS := &"legend_crystal"
const RECIPES := {
	TWISTER: {"needs": [&"fire_embers", &"wind_pull"], "name": "火焰龙卷", "description": "牵引碰到火圈，火龙卷每半秒烧 8 点",
		"legend": TWISTER_PLUS, "title": "焚天风眼", "effect": "火龙卷半径 +1 米，每跳提高至 14 点"},
	OVERLOAD: {"needs": [&"fire_ignite", &"volt_shock"], "name": "超载爆炸", "description": "燃烧且感电的怪物倒下，爆炸造成 24 伤害",
		"legend": OVERLOAD_PLUS, "title": "雷火殉爆", "effect": "爆炸半径增至 3.5 米，伤害提高至 40"},
	MAGNET: {"needs": [&"ice_freeze", &"volt_shock"], "name": "超导磁场", "description": "冻结怪每半秒向附近两只怪放电，伤害 9",
		"legend": MAGNET_PLUS, "title": "极地雷网", "effect": "磁场每跳电击 4 个目标，伤害提高至 15"},
	MIST: {"needs": [&"ice_steps", &"fire_embers"], "name": "蒸汽领域", "description": "冰迹遇火圈，蒸汽减速 40%，每半秒伤害 6",
		"legend": MIST_PLUS, "title": "沸腾雾海", "effect": "蒸汽增至 3 米，减速 60%，每跳伤害 10"},
	STORM: {"needs": [&"wind_orbit", &"volt_pulse"], "name": "雷霆风暴", "description": "环绕风刃命中时向附近一只怪引雷，伤害 12",
		"legend": STORM_PLUS, "title": "万钧雷轮", "effect": "每次风刃引雷可电击 3 个目标，伤害 18"},
	CRYSTAL: {"needs": [&"ice_split", &"fire_spread"], "name": "爆裂冰晶", "description": "分裂冰针和碎冰命中后点燃目标 3 秒",
		"legend": CRYSTAL_PLUS, "title": "熔心冰晶", "effect": "冰晶燃烧伤害翻倍，命中时额外爆炸 12 点"},
}


static func base(id: StringName) -> StringName:
	if RECIPES.has(id):
		return id
	for key in RECIPES:
		if RECIPES[key].legend == id:
			return key
	return &""


static func rule(id: StringName) -> Dictionary:
	var key := base(id)
	if key == &"":
		return {}
	var r: Dictionary = RECIPES[key]
	var plus := key != id
	return {"id": id, "name": r.title if plus else r.name, "description": r.effect if plus else r.description,
		"rarity": "LEGENDARY" if plus else "EPIC", "maxStacks": 1, "effects": {}}
