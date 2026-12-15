extends RefCounted
## A permanent license comes from an existing best time. Never duplicate save state.
const Skills = preload("res://game/progression/skill_tree.gd")
const Codex = preload("res://game/progression/lantern_codex.gd")
const ORDER := ["wasteland", "mine", "ferry", "salt", "cavern", "city"]
const STAGES := [["wasteland"], ["mine", "ferry"], ["salt"], ["cavern"], ["city"]]
const CARDS := {
	&"chapter_coals": ["wasteland", "长明余火", "火圈多留 1 秒，每跳伤害 +3", &"fire_embers"],
	&"chapter_rime": ["mine", "霜径刻印", "冰迹每半秒造成 4 点额外伤害", &"ice_steps"],
	&"chapter_rod": ["ferry", "雷桩", "放灯后每 2 秒电击灯边至多 3 个目标，伤害 16", &"volt_shock"],
	&"chapter_chime": ["salt", "环风铃", "每移动 6 米，风铃击退周围敌人并造成 12 伤害", &"wind_pressure"],
	&"chapter_fuse": ["cavern", "融合引火索", "融合直伤与冰晶灼烧提高 25%", &"fusion"],
	&"chapter_dawn": ["city", "永夜破晓", "每 5 秒爆发晨光，对周围敌人造成 36 伤害", &"evolution"],
}


static func completed(stamps: Dictionary) -> int:
	var count := 0
	for paths in STAGES:
		if not paths.any(func(key): return stamps.has(key)):
			break
		count += 1
	return count


static func available(key: String, stamps: Dictionary) -> bool:
	if key not in ORDER:
		return false
	for i in range(completed(stamps) + 1):
		if i < STAGES.size() and key in STAGES[i]:
			return true
	return false


static func suggested(stamps: Dictionary) -> String:
	var done := completed(stamps)
	if done < STAGES.size():
		return STAGES[done][0]
	for key in ORDER:
		if not stamps.has(key):
			return key
	return "city"


static func card_for(key: String) -> StringName:
	for id in CARDS:
		if CARDS[id][0] == key:
			return id
	return &""


static func pool(stamps: Dictionary) -> Array[StringName]:
	var cards: Array[StringName] = []
	for id in CARDS:
		if stamps.has(CARDS[id][0]):
			cards.append(id)
	return cards


static func knows(id: StringName) -> bool:
	return CARDS.has(id) or Codex.CARDS.has(id)


static func eligible(id: StringName, owned: Dictionary) -> bool:
	if owned.has(id) or not knows(id):
		return false
	var need: StringName = CARDS[id][3] if CARDS.has(id) else Codex.CARDS[id][3]
	match need:
		&"fusion":
			return Skills.Fusion.RECIPES.keys().any(func(key): return owned.has(key))
		&"evolution":
			return Skills.evolutions(owned) > 0
	return owned.has(need)


static func rule(id: StringName) -> Dictionary:
	var data: Array = CARDS[id] if CARDS.has(id) else Codex.CARDS[id]
	return {"id": id, "name": data[1], "description": data[2], "rarity": "EPIC", "maxStacks": 1, "effects": {}}
