extends RefCounted
## Only campaign encounters publish these records. Never infer mastery from a stamp.
const Lang = preload("res://game/ui/language.gd")
const GOALS := {
	"wasteland": ["拾余烬并点亮首台", 1, "追击引灯者，捡回余烬"],
	"mine": ["一次折射点亮双晶", 1, "在岔路中央放灯，沿横轨出圈"],
	"ferry": ["引冲锋撞破挡板", 1, "开桥后站进青圈，锁定后侧移"],
	"salt": ["南北低地各返阵一次", 2, "留灯守青圈，退潮后及时回阵"],
	"cavern": ["引萤到古桥和祭坛", 2, "持灯连穿两青圈，及时放灯"],
	"city": ["使用两种支援阵", 2, "踩两种阵，满血时补给不消耗"],
}


static func progress(key: String, stats: Dictionary) -> int:
	match key:
		"wasteland":
			var ember: Dictionary = stats.get("beacon_ember", {})
			return int(ember.get("pickup", -1) >= 0 and ember.get("lit", -1) >= 0)
		"mine":
			return int(stats.get("mine_lab", {}).get("paired", false))
		"ferry":
			return int(stats.get("ferry_lab", {}).get("break_tick", -1) >= 0)
		"salt":
			return stats.get("surf_lab", {}).get("returns", 0)
		"cavern":
			return stats.get("fireflies", {}).get("deliveries", 0)
		"city":
			var distinct := 0
			for uses in stats.get("city_lab", {}).get("uses", []):
				distinct += int(uses > 0)
			return distinct
	return 0


static func complete(key: String, stats: Dictionary) -> bool:
	return key in GOALS and progress(key, stats) >= GOALS[key][1]


static func count_text(key: String, stats: Dictionary) -> String:
	return "%d/%d" % [progress(key, stats), GOALS[key][1]]


static func goal(key: String) -> String:
	return Lang.t(GOALS[key][0])


static func tip(key: String) -> String:
	return Lang.t(GOALS[key][2])


static func total(ranks: Dictionary) -> int:
	var sum := 0
	for key in GOALS:
		sum += int(ranks.get(key, 0))
	return sum
