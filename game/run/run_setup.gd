extends RefCounted

const Heroes = preload("res://game/content/hero_catalog.gd")
const Config = preload("res://game/content/combat_config.gd")
const FrostBranch = preload("res://game/content/frost_branch.gd")
const Charm = preload("res://game/combat/lamp_charm.gd")
const WASTELAND := &"wasteland"
const FERRY := &"ferry"
const MINE := &"mine"
const SALT := &"salt"
const SALT_LAB := &"salt_lab"
const CITY := &"city"
const CAVERN := &"cavern"
const TRIAL := &"wasteland_trial"
const PRACTICE := &"beacon_practice"
const HOST_ID := 1
const LEVEL_NAMES := {WASTELAND: "荒原灯站", FERRY: "断桥渡口", MINE: "熄风矿道",
	SALT: "潮汐盐场", SALT_LAB: "听潮试用", CITY: "长夜灯城", CAVERN: "烬火幽窟", TRIAL: "三分钟试玩", PRACTICE: "末段充能练习"}

var level_id: StringName
var seed: int
var difficulty_id: StringName
var selections: Dictionary[int, Dictionary] = {}
var is_rechallenge := false
var expedition: Dictionary = {}
var team_builds: Dictionary = {}
var journey: bool:
	get:
		return not expedition.is_empty()
var frost_branch: StringName = &""
var lone_lamp: bool:
	get:
		return frost_branch != &""


func _init(level: StringName = TRIAL, run_seed: int = -1, players: Dictionary = {},
		difficulty: StringName = Config.NORMAL, branch: StringName = &"") -> void:
	level_id = level
	seed = run_seed
	difficulty_id = Config.NORMAL if level == PRACTICE else Config.normalize_difficulty(difficulty)
	if level == SALT_LAB:
		difficulty_id = Config.NORMAL
		for id in players.keys() + [HOST_ID]:
			selections[int(id)] = {"hero_id": Heroes.TIDEKEEPER, "secondary_spell": Config.ICE}
		return
	if level == MINE and difficulty == Config.NORMAL and players.is_empty() and branch in FrostBranch.IDS:
		frost_branch = branch
		selections[HOST_ID] = player_pick(Heroes.NIGHTWATCH, &"")
		return
	var peer_ids := players.keys()
	peer_ids.sort()
	for id in peer_ids:
		var pick: Dictionary = players[id]
		selections[int(id)] = (player_pick(Heroes.LAMPLIGHTER, &"") if difficulty_id == Config.EASY
			else player_pick(StringName(pick.hero_id), StringName(pick.secondary_spell),
				pick.get("charm", &"") if level == WASTELAND else &""))
	if not selections.has(HOST_ID):
		selections[HOST_ID] = player_pick(Heroes.LAMPLIGHTER, &"")


func selection_for(peer_id: int) -> Dictionary:
	return selections.get(peer_id, selections[HOST_ID])


static func player_pick(hero_id: StringName, secondary_spell: StringName, charm: StringName = &"") -> Dictionary:
	var hero := hero_id if Heroes.DEFINITIONS.has(hero_id) else Heroes.LAMPLIGHTER
	var secondary := secondary_spell if Heroes.allows_secondary(hero, secondary_spell, true) else &""
	var pick := {"hero_id": hero, "secondary_spell": secondary}
	if charm in [Charm.COPPER, Charm.KNOT]:
		pick.charm = charm
	return pick


static func practice_pick() -> Dictionary:
	return player_pick(Heroes.LAMPLIGHTER, Config.ICE)
