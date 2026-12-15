extends RefCounted
## Order within each tree: root, three paths of three nodes, evolution.
const Fusion = preload("res://game/progression/fusion_catalog.gd")
const Fire = preload("res://game/progression/fire_tree.gd")
const LABELS := {&"spell_fire": "火系", &"spell_volt": "电系", &"spell_ice": "冰系", &"spell_wind": "风系"}
const TREES := {
	&"spell_fire": [Fire.ROOT, Fire.EMBERS, Fire.EXPAND, Fire.LAVA, Fire.SPREAD, Fire.CHAIN, Fire.FLASH, Fire.SCORCH, Fire.DEEP, Fire.MELT, Fire.ULT],
	&"spell_volt": [&"volt_shock", &"volt_field", &"volt_pulse", &"volt_guard", &"volt_jumps", &"volt_relay", &"volt_storm", &"volt_mark", &"volt_discharge", &"volt_burst", &"volt_avatar"],
	&"spell_ice": [&"ice_chill", &"ice_cold", &"ice_freeze", &"ice_shatter", &"ice_pierce", &"ice_shuttle", &"ice_split", &"ice_steps", &"ice_trail", &"ice_domain", &"ice_age"],
	&"spell_wind": [&"wind_pressure", &"wind_orbit", &"wind_blades", &"wind_shield", &"wind_pull", &"wind_vortex", &"wind_gather", &"wind_speed", &"wind_stride", &"wind_echo", &"wind_eye"],
}
const NEW_NODES := {
	&"volt_shock": ["感电", "闪电链施速 +20%，3 秒内再次命中伤害 +4", &"", "COMMON"],
	&"volt_field": ["静电磁场", "电圈半径增加 1 米", &"volt_shock", "COMMON"],
	&"volt_pulse": ["持续电击", "电圈常驻，每半秒电击，伤害 +3，目标 +2", &"volt_field", "RARE"],
	&"volt_guard": ["雷霆护体", "每 3 秒击退 2.8 米内敌人并造成 14 伤害", &"volt_pulse", "EPIC"],
	&"volt_jumps": ["多重弹射", "闪电链增加 2 次弹射", &"volt_shock", "COMMON"],
	&"volt_relay": ["无限传导", "每击中感电目标多跳一次，每链最多加 4 跳", &"volt_jumps", "RARE"],
	&"volt_storm": ["雷电风暴", "每 4 秒在密集怪群落雷，造成 22 伤害", &"volt_relay", "EPIC"],
	&"volt_mark": ["雷电标记", "感电延长至 5 秒，电圈也会标记", &"volt_shock", "COMMON"],
	&"volt_discharge": ["死亡放电", "闪电链再击感电怪额外 +12，死亡放电两次各 14", &"volt_mark", "RARE"],
	&"volt_burst": ["连锁雷爆", "死亡放电再跳至多 2 次，每跳伤害 10", &"volt_discharge", "EPIC"],
	&"volt_avatar": ["雷神降临", "每移动 12 米，对附近至多 10 只怪落雷 32", &"", "EPIC"],
	&"ice_chill": ["冰缓", "霜针施速 +35%，减速提高 15 个百分点", &"", "COMMON"],
	&"ice_cold": ["寒气积累", "3 秒内重复命中，每次额外造成 5 伤害", &"ice_chill", "COMMON"],
	&"ice_freeze": ["冻结", "3 秒内连中 2 针冻结 1 秒，首领仅减速", &"ice_cold", "RARE"],
	&"ice_shatter": ["碎冰爆炸", "霜针触发冻结时 +16 伤害，冻结怪倒下射出六枚冰刺", &"ice_freeze", "EPIC"],
	&"ice_pierce": ["穿透强化", "霜针额外穿透 2 个目标", &"ice_chill", "COMMON"],
	&"ice_shuttle": ["冰梭", "霜针飞速提高 25%，直击伤害提高 30%", &"ice_pierce", "RARE"],
	&"ice_split": ["冰晶分裂", "首个命中分裂两枚半伤冰针，不再分裂", &"ice_shuttle", "EPIC"],
	&"ice_steps": ["冰霜足迹", "移动留下 2 秒冰迹，减速 30%", &"ice_chill", "COMMON"],
	&"ice_trail": ["霜径", "冰迹延至 3 秒，每半秒造成 4 伤害", &"ice_steps", "RARE"],
	&"ice_domain": ["极寒领域", "冰迹宽度翻倍，减速提高至 50%", &"ice_trail", "EPIC"],
	&"ice_age": ["冰河时代", "每 6 秒冻结周围敌人 1.5 秒，首领仅减速", &"", "EPIC"],
	&"wind_pressure": ["风压", "双风刃再加 1 枚，施速 +35%，伤害 +25%，范围 +20%", &"", "COMMON"],
	&"wind_orbit": ["风刃环绕", "一枚风刃绕身旋转，每次切割造成 20 伤害", &"wind_pressure", "COMMON"],
	&"wind_blades": ["多重风刃", "环绕风刃由一枚增至三枚", &"wind_orbit", "RARE"],
	&"wind_shield": ["风暴护盾", "每 6 秒生成一层护盾，抵挡一次敌人伤害", &"wind_blades", "EPIC"],
	&"wind_pull": ["旋风牵引", "旋风刃命中将邻近怪物拉向命中点", &"wind_pressure", "COMMON"],
	&"wind_vortex": ["小型龙卷", "牵引留下 2 秒龙卷，每半秒造成 5 伤害", &"wind_pull", "RARE"],
	&"wind_gather": ["聚怪风暴", "龙卷半径扩大至 3 米，牵引力翻倍", &"wind_vortex", "EPIC"],
	&"wind_speed": ["移动加速", "移动速度提高 8%", &"wind_pressure", "COMMON"],
	&"wind_stride": ["疾风步", "连续移动 2 秒后额外提速 12%", &"wind_speed", "RARE"],
	&"wind_echo": ["风之残影", "每移动 2 米留下残影，延时爆发造成 18 伤害", &"wind_stride", "EPIC"],
	&"wind_eye": ["风暴之眼", "每 6 秒在前方聚怪 2 秒，结束时爆发 36 伤害", &"", "EPIC"],
}


static func spell(id: StringName) -> StringName:
	for key in TREES:
		if id in TREES[key]:
			return key
	return &""


static func row(id: StringName) -> Array:
	return Fire.NODES[id] if Fire.NODES.has(id) else NEW_NODES[id]


static func rule(id: StringName) -> Dictionary:
	var data := row(id)
	return {"id": id, "name": data[0], "description": data[1], "rarity": data[3], "maxStacks": 1, "effects": {}}


static func completed(key: StringName, owned: Dictionary) -> int:
	var total := 0
	for index in [3, 6, 9]:
		total += int(owned.has(TREES[key][index]))
	return total


static func evolutions(owned: Dictionary) -> int:
	var total := 0
	for r in Fusion.RECIPES.values():
		total += int(owned.has(r.legend))
	for tree in TREES.values():
		total += int(owned.has(tree.back()))
	return total


static func recipes(spells: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	for key in Fusion.RECIPES:
		var needs: Array = Fusion.RECIPES[key].needs
		if spell(needs[0]) in spells and spell(needs[1]) in spells:
			result.append(key)
	return result


static func learned(key: StringName, owned: Dictionary) -> int:
	var total := 0
	for id in TREES[key]:
		total += int(owned.has(id))
	return total


static func fusion_unlocked(id: StringName, owned: Dictionary, spells: Array, cap: int) -> bool:
	var key := Fusion.base(id)
	if key == &"" or key not in recipes(spells):
		return false
	for need in Fusion.RECIPES[key].needs:
		if not owned.has(need) or (id != key and learned(spell(need), owned) < 3):
			return false
	return id == key or (owned.has(key) and evolutions(owned) < cap)


static func unlocked(id: StringName, owned: Dictionary, cap: int) -> bool:
	var key := spell(id)
	if key == &"":
		return false
	if id == TREES[key].back():
		return completed(key, owned) >= 2 and (key != &"spell_fire" or owned.has(Fire.EMBERS)) and evolutions(owned) < cap
	var parent: StringName = row(id)[2]
	return parent == &"" or owned.has(parent)


static func candidates(key: StringName, owned: Dictionary, focus: StringName, cap: int) -> Array[StringName]:
	var result: Array[StringName] = []
	if key == &"spell_fire":
		result = Fire.candidates(owned, focus)
		if evolutions(owned) >= cap:
			result.erase(Fire.ULT)
		return result
	var tree: Array = TREES[key]
	for id in tree:
		if owned.has(id) or not unlocked(id, owned, cap):
			continue
		if id == tree.back() or (focus != tree[0] and focus != &"" and row(id)[2] == focus):
			result.push_front(id)
		else:
			result.append(id)
	return result
