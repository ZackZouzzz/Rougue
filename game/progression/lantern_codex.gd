extends RefCounted
## Save keys are stable ASCII ids. The first six entries use independent wallets.
const COST := 6
const ESSENCE := {
	"wasteland": "火焰精华", "mine": "寒冰精华", "ferry": "雷电精华",
	"salt": "风暴精华", "cavern": "融合精华", "city": "灯芯碎片",
}
const TARGETS := {"ignite": 100, "coals": 200, "freeze": 100, "chain": 8}
const GOALS := {"ignite": "点燃敌人", "coals": "火圈击杀", "freeze": "冻结敌人", "chain": "单链命中"}
const RANK := {&"normal": 1, &"hard": 2, &"nightmare": 3}
const CARDS := {
	&"book_flare": ["wasteland", "引燃风暴", "点燃持续多 2 秒，便于引怪后传火", &"fire_ignite"],
	&"book_ice": ["mine", "冰锁", "冻结小怪多 0.5 秒，首领仍只减速", &"ice_freeze"],
	&"book_arc": ["ferry", "越岸电弧", "闪电链跳跃距离增加 2 米", &"volt_shock"],
	&"book_wind": ["salt", "逆风牵引", "旋风牵引半径增加 1 米", &"wind_pull"],
	&"book_mist": ["cavern", "凝息", "融合直击使目标减速 35%，持续 1 秒", &"fusion"],
	&"book_wick": ["city", "守夜余辉", "每 8 秒产生一层挡伤护盾，最多一层", &"evolution"],
	&"book_spread": ["ignite", "星火四溅", "传火最多多点燃 1 个目标", &"fire_spread"],
	&"book_lava": ["coals", "熔岩余温", "离开熔岩后减速仍保留 2 秒", &"fire_lava"],
	&"book_shatter": ["freeze", "冰晶花冠", "碎冰爆炸从 6 枚冰刺增加到 10 枚", &"ice_shatter"],
	&"book_storm": ["chain", "追雷", "雷电风暴的间隔从 4 秒缩短至 3 秒", &"volt_storm"],
}

var wallets := {}
var records := {}
var ranks := {}
var bought := {}
var equipped := ""
var fire_charm := false
var gold := false


func _init() -> void:
	for key in ESSENCE:
		wallets[key] = 0
		ranks[key] = 0
	for key in TARGETS:
		records[key] = 0


func migrate(stamps: Dictionary) -> void:
	for key in ESSENCE:
		if stamps.has(key) and ranks[key] == 0:
			wallets[key] = 3
			ranks[key] = 1


func cleared(rank: int) -> int:
	var total := 0
	for key in ranks:
		total += int(ranks[key] >= rank)
	return total


func unlocked(id: StringName) -> bool:
	if not CARDS.has(id):
		return false
	var key: String = CARDS[id][0]
	return bought.has(String(id)) if ESSENCE.has(key) else records[key] >= TARGETS[key]


func choose(id: StringName, purchase: bool) -> bool:
	if not CARDS.has(id):
		return false
	if purchase:
		var key: String = CARDS[id][0]
		if unlocked(id) or not ESSENCE.has(key) or wallets[key] < COST:
			return false
		wallets[key] -= COST
		bought[String(id)] = true
	elif not unlocked(id):
		return false
	equipped = "" if equipped == String(id) else String(id)
	return true


func earn(key: String, difficulty: StringName, won: bool, ticks: int, stats: Dictionary) -> Dictionary:
	if not ESSENCE.has(key) or not RANK.has(difficulty):
		return {}
	var rank: int = RANK[difficulty]
	var gain := rank + 2 if won else int(ticks >= 60 * Engine.physics_ticks_per_second)
	gain += int(stats.get("event_materials", 0))
	wallets[key] += gain
	var new_items := 0
	if won:
		ranks[key] = maxi(ranks[key], rank)
		if not fire_charm and stats.get("fire_build", false):
			fire_charm = true
			new_items += 1
	for goal in TARGETS:
		var old: int = records[goal]
		var count := maxi(0, int(stats.get(goal, 0)))
		records[goal] = maxi(old, count) if goal == "chain" else old + count
		if old < TARGETS[goal] and records[goal] >= TARGETS[goal]:
			new_items += 1
	return {"gain": gain, "new": new_items}


func save_data() -> Dictionary:
	return {"wallets": wallets.duplicate(), "ranks": ranks.duplicate(), "records": records.duplicate(),
		"bought": bought.duplicate(), "equipped": equipped, "fire_charm": fire_charm, "gold": gold}


# Validate the complete ledger before accepting it. Never merge wallet balances across backups.
func restore(raw: Variant) -> bool:
	if not raw is Dictionary or not raw.get("bought") is Dictionary or not raw.get("equipped") is String:
		return false
	for name in ["wallets", "records", "ranks"]:
		if not raw.get(name) is Dictionary:
			return false
		var target: Dictionary = get(name)
		for key in target:
			var n: Variant = raw[name].get(key)
			if typeof(n) not in [TYPE_INT, TYPE_FLOAT] or n < 0 or n > 2147483647 or int(n) != n:
				return false
			if name == "ranks" and n > 3:
				return false
			target[key] = int(n)
	for id in raw.bought:
		if not CARDS.has(id) or not ESSENCE.has(CARDS[id][0]) or not is_same(raw.bought[id], true):
			return false
	if not raw.get("gold") is bool or not raw.get("fire_charm") is bool:
		return false
	bought = raw.bought.duplicate()
	equipped = raw.equipped
	fire_charm = raw.fire_charm
	gold = raw.gold
	return (equipped.is_empty() or unlocked(StringName(equipped))) and (not gold or cleared(2) == ESSENCE.size())
