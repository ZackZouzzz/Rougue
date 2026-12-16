extends RefCounted

const Heroes = preload("res://game/content/hero_catalog.gd")
const Config = preload("res://game/content/combat_config.gd")
const FrostBranch = preload("res://game/content/frost_branch.gd")
const Charm = preload("res://game/combat/lamp_charm.gd")
const WASTELAND := &"wasteland"
const FERRY := &"ferry"
const CITY_LAB := &"city_lab"
const SURF_LAB := &"surf_lab"
const FERRY_LAB := &"ferry_lab"
const MINE := &"mine"
const MINE_LAB := &"mine_lab"
const SALT := &"salt"
const SALT_LAB := &"salt_lab"
const ECHO_FIELD := &"echo_field"
const ECHO_MINE := &"echo_mine"
const ECHO_FIELD_ICE := &"echo_field_ice"
const ECHO_MINE_ICE := &"echo_mine_ice"
const ECHO_LEVELS := [ECHO_FIELD, ECHO_MINE, ECHO_FIELD_ICE, ECHO_MINE_ICE]
const CITY := &"city"
const CAVERN := &"cavern"
const TRIAL := &"wasteland_trial"
const PRACTICE := &"beacon_practice"
const HOST_ID := 1
const REVERSE := "reverse_tide"
const BANKS := "both_banks"
const VIGIL := "shell_vigil"
const CONTRACTS := {REVERSE: SALT, BANKS: FERRY, VIGIL: WASTELAND}
const CONTRACT_DIFFICULTIES := [Config.NORMAL, Config.HARD, Config.NIGHTMARE]
const LEVEL_NAMES := {WASTELAND: "荒原灯站", FERRY: "断桥渡口", MINE: "熄风矿道",
	MINE_LAB: "矿道折射",
	FERRY_LAB: "渡口破阵", SURF_LAB: "盐场返阵", CITY_LAB: "决战布阵",
	ECHO_FIELD: "荒原 · 引火索＋火矢", ECHO_MINE: "矿道 · 引火索＋火矢",
	ECHO_FIELD_ICE: "荒原 · 引火索＋霜针", ECHO_MINE_ICE: "矿道 · 引火索＋霜针",
	SALT: "潮汐盐场", SALT_LAB: "听潮试用", CITY: "长夜灯城", CAVERN: "烬火幽窟", TRIAL: "三分钟试玩", PRACTICE: "末段充能练习"}

var level_id: StringName
var echo_trial: bool:
	get:
		return level_id in ECHO_LEVELS
var fixed_trial: bool:
	get:
		return echo_trial or level_id in [SALT_LAB, MINE_LAB, FERRY_LAB, SURF_LAB, CITY_LAB]
var campaign_encounters: bool:
	get:
		return (level_id in [WASTELAND, FERRY, MINE, SALT, CAVERN, CITY]
			and difficulty_id in CONTRACT_DIFFICULTIES and not journey and not lone_lamp
			and not weekly and watch_mode.is_empty() and contract.is_empty())
var seed: int
var difficulty_id: StringName
var selections: Dictionary[int, Dictionary] = {}
var is_rechallenge := false
var watch_mode := ""
var contract := ""
var weekly_index := -1
var weekly: bool:
	get:
		return weekly_index >= 0
var specialized := false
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
		difficulty: StringName = Config.NORMAL, branch: StringName = &"", challenge := "") -> void:
	level_id = level
	seed = run_seed
	difficulty_id = Config.NORMAL if level == PRACTICE else Config.normalize_difficulty(difficulty)
	if (challenge in CONTRACTS and CONTRACTS[challenge] == level and difficulty in CONTRACT_DIFFICULTIES
			and (players.is_empty() or (players.size() == 1 and players.has(HOST_ID)))):
		contract = challenge
	if echo_trial:
		difficulty_id = Config.NORMAL
		var secondary := Config.FIRE if level in [ECHO_FIELD, ECHO_MINE] else Config.ICE
		for id in players.keys() + [HOST_ID]:
			selections[int(id)] = {"hero_id": Heroes.ECHO, "secondary_spell": secondary}
		return
	if level in [FERRY_LAB, SURF_LAB, CITY_LAB]:
		difficulty_id = Config.NORMAL
		selections[HOST_ID] = player_pick(Heroes.LAMPLIGHTER, &"")
		return
	if level == MINE_LAB:
		difficulty_id = Config.NORMAL
		selections[HOST_ID] = player_pick(Heroes.NIGHTWATCH, &"")
		return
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
	if charm in [Charm.COPPER, Charm.KNOT, Charm.CENSER]:
		pick.charm = charm
	return pick


static func practice_pick() -> Dictionary:
	return player_pick(Heroes.LAMPLIGHTER, Config.ICE)
