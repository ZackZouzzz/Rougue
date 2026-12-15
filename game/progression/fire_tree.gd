extends RefCounted
## Stored ids are independent of language. Order is also a topological save restore order.
const ROOT := &"fire_ignite"
const EMBERS := &"fire_embers"
const SPREAD := &"fire_spread"
const SCORCH := &"fire_scorch"
const DEEP := &"fire_deep"
const MELT := &"fire_melt"
const EXPAND := &"fire_expand"
const LAVA := &"fire_lava"
const CHAIN := &"fire_chain"
const FLASH := &"fire_flash"
const ULT := &"fire_inferno"
const REROLLS := 2
const BRANCHES := [[EMBERS, EXPAND, LAVA], [SPREAD, CHAIN, FLASH], [SCORCH, DEEP, MELT]]
const FINALS := [LAVA, FLASH, MELT]
const NODES := {
	ROOT: ["点燃", "火矢命中点燃 3 秒，灯阵强化至 4 秒", &"", "COMMON"],
	EMBERS: ["死亡余烬", "火矢点燃的怪物倒下留火圈 3 秒，火矢施速 +25%", ROOT, "COMMON"],
	SPREAD: ["传火", "燃烧怪倒下时点燃附近至多 2 只怪物", ROOT, "COMMON"],
	EXPAND: ["余烬扩张", "火圈半径提高 50%，持续时间延长 2 秒", EMBERS, "RARE"],
	LAVA: ["熔岩地带", "火圈每次灼烧使怪物减速 25%", EXPAND, "EPIC"],
	CHAIN: ["连环传火", "传火多跳一代，范围增至 4 米，火矢施速 +25%", SPREAD, "RARE"],
	FLASH: ["爆燃", "传火成功时在倒下处爆炸，造成 18 伤害", CHAIN, "EPIC"],
	SCORCH: ["灼烧", "火矢的持续燃烧伤害提高 40%", ROOT, "COMMON"],
	DEEP: ["深度点燃", "燃烧延长 1 秒，火矢可叠至 2 层", SCORCH, "RARE"],
	MELT: ["熔甲", "被火矢点燃的怪物受到的伤害提高 20%", DEEP, "EPIC"],
	ULT: ["炼狱", "每 5 秒引爆全部火圈，每个目标受 36 伤害", EMBERS, "EPIC"],
}


static func rule(id: StringName) -> Dictionary:
	var row: Array = NODES[id]
	return {"id": id, "name": row[0], "description": row[1], "rarity": row[3], "maxStacks": 1, "effects": {}}


static func completed(owned: Dictionary) -> int:
	var total := 0
	for id in FINALS:
		total += int(owned.has(id))
	return total


static func unlocked(id: StringName, owned: Dictionary) -> bool:
	var parent: StringName = NODES[id][2]
	return (parent == &"" or owned.has(parent)) and (id != ULT or completed(owned) >= 2)


static func candidates(owned: Dictionary, focus: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	for id in NODES:
		if owned.has(id) or not unlocked(id, owned):
			continue
		if id == ULT or (focus != ROOT and NODES[id][2] == focus):
			result.push_front(id)
		else:
			result.append(id)
	# Teach both death effects early, then follow the most recent branch.
	for id in [SPREAD, EMBERS, ULT]:
		if id in result:
			result.erase(id)
			result.push_front(id)
	return result
