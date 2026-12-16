extends RefCounted

const Lang = preload("res://game/ui/language.gd")
## Value-only expedition record. Stage 0 is the first map. At camp, stage denotes the next map.
const Setup = preload("res://game/run/run_setup.gd")
const Config = preload("res://game/content/combat_config.gd")
const Heroes = preload("res://game/content/hero_catalog.gd")
const VERSION := 1
# Only these released balance updates share the previous build and card schema.
const CONTENT_1200 := "e73e6ec6aace20b86f3e838fa9cb5bd98a03e77ff2c3fd46299f7d31cf32f2e6"
const CONTENT_1201 := "18184c33a68e9c69fb5f793ed25cbf42619ceed97ca8dfc9c5c2edd538d3c750"
const CONTENT_1202 := "4711589ac1b9827ab85b20867c06dfc5d1c7364710ebf3663205ee8baa982221"
const CONTENT_1204 := "6ba5e5b35645e4b814eaef13bbbac3ba90ae8ad2959afd2a432b3ef133405e18"
const CONTENT_1222 := "5be1c2f03fa29e0c89301757627f54fc3ccbe24865ba08dad8e86796a5779be3"
const CONTENT_1220 := "28c4f41fc7a5dd3dadaa02a81aaf28b8324f9b37d6c63f42ec17dcdcd3454182"
const CONTENT_1210 := "861a7d6d83b36d5979d37dd1c5b90d11f0adf59d712a0ce2073d6d65b0d1ba8c"
const ROUTES := ["mine", "ferry"]
const NAMES := {"stock": "原装", "ice_shuttle": "冰梭", "hail": "霰雨", "core": "炭核", "ember": "火种",
	"copper": "铜漏", "return_knot": "归途结", "heal": "恢复 25 生命", "swap": "换灯饰", "switch": "换分支"}
const DETAILS := {"core": "直击伤害 +35%\n爆炸半径 −25%", "ember": "每第三击留下 2 秒火地\n直击伤害 −15%",
	"ice_shuttle": "双针合一，穿透 +3\n单发伤害 ×1.8", "hail": "三向扇射，穿透 −1\n单发伤害 ×0.75",
	"stock": "保留原有弹道\n恢复 15 生命", "copper": "守圈 2 秒，下次减伤 8", "return_knot": "离阵 1 秒再返阵吸取经验"}
var data: Dictionary = {}
var path: String
var error := ""
var recovered := false


func _init(profile_path: String = "") -> void:
	# A party member has an in-memory record only. Solo checkpoints never enter the LAN path.
	if not profile_path.is_empty():
		path = profile_path.get_basename() + "-expedition.json"


func begin(seed_value: int, route: String, hero: StringName, secondary: StringName, difficulty: StringName) -> void:
	data = {"version": VERSION, "content": Config.fingerprint(), "seed": seed_value, "route": route,
		"hero": String(hero), "secondary": String(secondary), "difficulty": String(difficulty), "stage": 0,
		"branch": "stock", "charm": "", "build": {}, "history": [], "claims": [], "candidates": [],
		"ready": true, "seeds": []}
	for level in [route, "salt", "city"]:
		var rng := {}
		for purpose in ["spawn", "upgrade", "combat", "reward"]:
			rng[purpose] = hash([seed_value, data.seeds.size(), String(level), purpose])
		data.seeds.append(rng)


func level_id() -> StringName:
	return StringName([data.route, "salt", "city"][int(data.stage)])


func setup() -> Setup:
	var pick := Setup.player_pick(data.hero, data.secondary)
	var result := Setup.new(level_id(), int(data.seeds[int(data.stage)].spawn), {1: pick}, data.difficulty)
	result.expedition = data.duplicate(true)
	return result


func forks() -> Array:
	return ["core", "ember"] if data.hero == "lamplighter" else ["ice_shuttle", "hail"]


func other_charm() -> String:
	return "copper" if data.charm == "return_knot" else "return_knot"


func other_branch() -> String:
	return forks()[1] if data.branch == forks()[0] else forks()[0]


func finish_leg(run: Node, member = null) -> bool:
	var life = run.health if member == null else member.health
	if not data.ready or data.stage >= 2 or run.level_id != level_id() or life.current_health <= 0:
		return false
	var p = run.progression if member == null else member.progress
	var actor = run._player if member == null else member.actor
	var combat = run.combat if member == null else member.combat
	data.build = {"hp": life.current_health, "max_hp": life.max_health,
		"speed": actor.move_speed, "pickup": p.pickup_radius, "level": p.level, "xp": p.experience,
		"rerolls": p.rerolls, "skill_focus": p.skill_focus, "recipe": p.tracked_recipe,
		"free": p.free_upgrades, "upgrades": p.upgrade_stacks.duplicate(), "spells": p._spell_levels.duplicate(),
		"fire_hits": combat.elemental.fire_hits, "last_light_spent": life.last_light_spent}
	data.history.append({"map": String(run.level_id), "ticks": run.elapsed_ticks, "kills": run.defeated_count,
		"hp": life.current_health, "charm_uses": life.charm.uses, "charm_total": life.charm.total})
	data.stage += 1
	data.ready = false
	if data.stage == 1:
		data.charm = "return_knot" if data.route == "mine" else "copper"
		data.candidates = forks() + ["stock"]
	else:
		data.candidates = ["heal", "swap"]
		if data.branch == "stock":
			data.candidates.append_array(forks())
		else:
			data.candidates.append("switch")
	return save()


func recovery_amount(id: String) -> int:
	var limit := 25 if id == "heal" else 15 if id == "stock" else 0
	return clampi(int(data.build.max_hp) - int(data.build.hp), 0, limit)


func claim(id: String) -> bool:
	if data.ready or not id in data.candidates or data.claims.size() != int(data.stage) - 1:
		return false
	var previous := data.duplicate(true)
	match id:
		"heal", "stock":
			data.build.hp = int(data.build.hp) + recovery_amount(id)
		"swap":
			data.charm = other_charm()
		"switch":
			data.branch = other_branch()
		_:
			data.branch = id
	data.claims.append(id)
	data.ready = true
	if save():
		return true
	data = previous
	return false


func save() -> bool:
	if path.is_empty():
		return true
	var payload := JSON.stringify(data, "", true, true)
	var text := JSON.stringify({"payload": payload, "digest": payload.sha256_text()})
	error = ""
	if not _replace(path, text):
		error = Lang.t("继续点写入失败，请检查剩余空间后重试")
		return false
	if not _replace(path + ".bak", text):
		error = Lang.t("进度已保存，备份更新失败")
	return true


func _replace(target: String, text: String) -> bool:
	var tmp := target + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.close()
	if FileAccess.get_file_as_string(tmp) != text:
		return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(target)) == OK


# Menu previews must neither repair files nor mutate an active expedition.
func preview() -> Dictionary:
	if path.is_empty() or not (FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")):
		return {}
	var copy = get_script().new()
	copy.path = path
	if not copy.restore(false):
		return {"error": copy.error}
	return {"stage": copy.data.stage + 1, "map": copy.level_id(), "ready": copy.data.ready}


func restore(repair := true) -> bool:
	data = {}
	recovered = false
	error = ""
	for source in [path, path + ".bak"]:
		if not FileAccess.file_exists(source):
			continue
		var original := FileAccess.get_file_as_string(source)
		var parser := JSON.new()
		if parser.parse(original) != OK:
			continue
		var envelope = parser.data
		if not envelope is Dictionary or not envelope.get("payload") is String:
			continue
		if envelope.payload.sha256_text() != envelope.get("digest"):
			continue
		if parser.parse(envelope.payload) != OK:
			continue
		var saved = parser.data
		if not saved is Dictionary:
			continue
		if saved.get("content") in [CONTENT_1200, CONTENT_1201, CONTENT_1202, CONTENT_1204, CONTENT_1210, CONTENT_1220] and Config.fingerprint() == CONTENT_1222:
			saved.content = CONTENT_1222
		if saved.get("version") != VERSION or saved.get("content") != Config.fingerprint():
			error = Lang.t("继续点与当前版本或配置不一致，原档已保留")
			return false
		if not _valid(saved):
			continue
		data = saved
		data.stage = int(saved.stage)
		data.seed = int(saved.seed)
		if source != path:
			recovered = true
			if repair and not _replace(path, original):
				error = Lang.t("已读入备份，主存档修复失败")
		return true
	if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak"):
		error = Lang.t("继续点与备份均无法读取，原档已保留")
	return false


func _valid(d: Dictionary) -> bool:
	if not (d.get("stage") in [1.0, 2.0] and d.get("route") in ROUTES and d.get("ready") is bool
			and d.get("hero") in ["lamplighter", "nightwatch"] and d.get("secondary") is String
			and d.get("difficulty") in ["normal", "hard", "nightmare"] and d.get("seed") is float
			and d.get("charm") in ["copper", "return_knot"] and d.get("branch") in NAMES
			and d.get("seeds") is Array and d.seeds.size() == 3 and d.get("history") is Array
			and d.history.size() == int(d.stage) and d.get("claims") is Array and d.get("candidates") is Array
			and d.claims.size() == int(d.stage) - int(not d.ready) and d.get("build") is Dictionary):
		return false
	if not d.build.get("last_light_spent", false) is bool:
		return false
	for k in ["hp", "max_hp", "level", "xp", "free", "speed", "pickup", "fire_hits"]:
		if not d.build.get(k) is float:
			return false
	if not (d.build.hp > 0 and d.build.hp <= d.build.max_hp and d.build.get("upgrades") is Dictionary
			and d.build.get("spells") is Dictionary and Heroes.allows_secondary(d.hero, d.secondary, true)):
		return false
	var allowed := ["core", "ember"] if d.hero == "lamplighter" else ["ice_shuttle", "hail"]
	if d.branch != "stock" and d.branch not in allowed:
		return false
	var expected := allowed + ["stock"]
	if int(d.stage) == 2:
		if d.claims[0] not in expected:
			return false
		expected = ["heal", "swap"] + (allowed if d.claims[0] == "stock" else ["switch"])
	if d.candidates != expected or (d.ready and d.claims.back() not in expected):
		return false
	for streams in d.seeds:
		if not streams is Dictionary:
			return false
		for key in ["spawn", "combat", "upgrade", "reward"]:
			if not streams.get(key) is float:
				return false
	for result in d.history:
		if not result is Dictionary or not result.get("ticks") is float or not result.get("kills") is float:
			return false
	var rolls: Variant = d.build.get("rerolls", 2.0)
	if not rolls is float or rolls != floorf(rolls) or rolls < 0 or rolls > Config.FireTree.REROLLS:
		return false
	var limit := 1 if d.difficulty == "normal" else 2
	if Config.Skills.evolutions(d.build.upgrades) > limit:
		return false
	var focus: Variant = d.build.get("skill_focus", d.build.get("fire_focus", ""))
	if focus != "" and (not focus is String or Config.Skills.spell(focus) == &"" or not d.build.upgrades.has(focus)):
		return false
	var recipe: Variant = d.build.get("recipe", "")
	if not recipe is String or (recipe != "" and StringName(recipe) not in Config.Skills.recipes(d.build.spells.keys())):
		return false
	for id in d.build.upgrades:
		if Config.Skills.Fusion.base(id) != &"" and (d.build.upgrades[id] != 1.0
				or not Config.Skills.fusion_unlocked(id, d.build.upgrades, d.build.spells.keys(), limit + 1)):
			return false
		var key := Config.Skills.spell(id)
		if key != &"" and (not d.build.spells.has(key) or d.build.upgrades[id] != 1.0
				or not Config.Skills.unlocked(StringName(id), d.build.upgrades, limit + 1)):
			return false
		var rule := Config.upgrade(StringName(id))
		if rule.is_empty() or not d.build.upgrades[id] is float or not (0 < d.build.upgrades[id] and d.build.upgrades[id] <= rule.maxStacks):
			return false
	for id in d.build.spells:
		if Config.spell(StringName(id)).is_empty() or not d.build.spells[id] is float:
			return false
	return true


func clear() -> void:
	for target in ([] if path.is_empty() else [path + ".bak", path]):
		if FileAccess.file_exists(target):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(target))
	data = {}
	error = ""
	recovered = false
