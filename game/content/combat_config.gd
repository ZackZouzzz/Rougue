extends RefCounted

const Chapters = preload("res://game/progression/chapters.gd")

const Skills = preload("res://game/progression/skill_tree.gd")
const FireTree = preload("res://game/progression/fire_tree.gd")
const PATH := "res://game_config.json"
const FIRE := &"spell_fire"
const ICE := &"spell_ice"
const VOLT := &"spell_volt"
const WIND := &"spell_wind"
# Trial content stays outside the unlocked spell pool and the solo save fingerprint.
const EASY_TRIAL := {
	"enemyDamageMultiplier": 0.60, "earlyPickupBonus": [0.35, 0.2],
	"pairAfterSeconds": 20, "restAfterSeconds": 120, "restRate": 0.85
}
const FUSE := &"spell_fuse"
const FUSE_RULE := {"id": FUSE, "name": "引火索", "attackType": "GROUND_LINE", "element": "FIRE",
	"cooldown": 1.8, "baseDamage": 32, "statusDuration": 4.0, "range": 4.0, "width": 0.8,
	"delay": 0.7, "sweep": 0.2, "returnRatio": 0.4, "echoRatio": 0.6, "echoCooldown": 8.0,
	"pairWindow": 2.0, "pairCooldown": 3.0, "pairInterval": 0.5, "pairTicks": 3, "pairDamage": 4}
const WAKE := &"spell_frostwake"
const SHELL := &"enemy_tide_shell"
const WAKE_RULE := {"id": WAKE, "name": "霜径", "attackType": "GROUND_TRAIL", "element": "ICE",
	"cooldown": 1.4, "baseDamage": 14, "statusDuration": 1.0, "slowPercent": 0.30, "slowDuration": 1.0,
	"range": 3.0, "width": 0.8, "stationaryRadius": 0.6, "duration": 2.0, "insideBonus": 1.0}
const CHASER := &"enemy_chaser"
const HEAVY := &"enemy_heavy_chaser"
const CHARGER := &"enemy_charger"
const SHOOTER := &"enemy_shooter"
const BOMBER := &"enemy_bomber"
const ELITE := &"enemy_elite_brute"
const GATEKEEPER := &"boss_gatekeeper"
const EASY := &"easy"
const NORMAL := &"normal"
const HARD := &"hard"
const NIGHTMARE := &"nightmare"
const DIFFICULTY_NAMES := {EASY: "简单", NORMAL: "普通", HARD: "困难", NIGHTMARE: "噩梦"}
const DIFFICULTY_DEFAULTS := {
	"enemyMoveSpeedMultiplier": 1.0,
	"walkSpeedCaps": {},
	"lastLightEnabled": false,
	"earlyPickupBonus": [],
	"waveRates": [],
	"mothsPerBatch": 99,
	"activeCaps": {},
	"simultaneousCharges": 0,
	"surgeChasers": 0,
	"protectionSeconds": 1.0,
	"enemyHealthMultiplier": 1.0,
	"bossHealthMultiplier": 1.0,
	"enemyDamageMultiplier": 1.0,
	"warningDurationMultiplier": 1.0,
	"attackCooldownMultiplier": 1.0,
	"attackRangeMultiplier": 1.0,
	"rangedPreferredRangeMultiplier": 1.0,
	"chargeRangeMultiplier": 1.0,
	"chargeSpeedMultiplier": 1.0,
	"projectileSpeedMultiplier": 1.0,
	"bossNovaProjectileCountMultiplier": 1.0,
	"bossNovaSummonCountMultiplier": 1.0,
	"bossAttackModifiers": {},
	"spawnIntervalMultiplier": 1.0,
	"roamingChaserShare": 0.80,
	"trialCap": 22,
	"fullCap": 45,
	"partyCapBonus": 3,
	"guaranteedElite": true,
	"enemyXpMultiplier": 1.0,
	"ferryTowerSentries": 2,
	"ferryPatrolCount": 2,
}

static var _data: Dictionary = {}
static var _spells: Dictionary[StringName, Dictionary] = {}
static var _upgrades: Dictionary[StringName, Dictionary] = {}
static var _reactions: Dictionary[StringName, Dictionary] = {}
static var _enemies: Dictionary[StringName, Dictionary] = {}
static var _bosses: Dictionary[StringName, Dictionary] = {}
static var _fingerprint := ""


static func load_data() -> void:
	if not _data.is_empty():
		return
	var parser := JSON.new()
	var message := FileAccess.get_file_as_string(PATH)
	if parser.parse(message) != OK or not parser.data is Dictionary:
		push_error("Invalid combat configuration at %s." % PATH)
		return
	_data = parser.data
	# Solo campaign rewards have no effect on expedition or multiplayer save compatibility.
	var shared := _data.duplicate()
	shared.erase("beaconEncounters")
	_fingerprint = JSON.stringify(shared).sha256_text()
	for row: Dictionary in _data.spells:
		_spells[StringName(row.id)] = row
	for row: Dictionary in _data.upgrades:
		_upgrades[StringName(row.id)] = row
	for row: Dictionary in _data.reactions:
		_reactions[_pair(row.elements[0], row.elements[1])] = row
	for row: Dictionary in _data.enemies:
		_enemies[StringName(row.id)] = row
	for row: Dictionary in _data.bosses:
		_bosses[StringName(row.id)] = row


static func spell(id: StringName) -> Dictionary:
	load_data()
	if id == FUSE:
		return FUSE_RULE
	return WAKE_RULE if id == WAKE else _spells.get(id, {})


static func spell_ids() -> Array[StringName]:
	load_data()
	return _spells.keys()


static func upgrade(id: StringName) -> Dictionary:
	if Chapters.knows(id):
		return Chapters.rule(id)
	load_data()
	if _upgrades.has(id):
		return _upgrades[id]
	return Skills.rule(id) if Skills.spell(id) != &"" else Skills.Fusion.rule(id)


static func upgrade_ids() -> Array[StringName]:
	load_data()
	return _upgrades.keys()


static func reaction(first: StringName, second: StringName) -> Dictionary:
	load_data()
	return _reactions.get(_pair(first, second), {})


static func last_light() -> Dictionary:
	load_data()
	return _data.lastLight


static func emergency_sprint() -> Dictionary:
	load_data()
	return _data.emergencySprint


static func lantern() -> Dictionary:
	load_data()
	return _data.get("lantern", {})


static func hero_ability(id: StringName) -> Dictionary:
	load_data()
	return _data.get("heroAbilities", {}).get(String(id), {})


static func enemy(id: StringName) -> Dictionary:
	load_data()
	if id == SHELL:
		var rule: Dictionary = _enemies[CHASER].duplicate()
		rule.id = SHELL
		rule.name = "潮壳兵"
		rule.maxHp = roundi(rule.maxHp * 2.8)
		rule.moveSpeed *= 0.58
		return rule
	return _enemies.get(id, {})


static func boss(id: StringName) -> Dictionary:
	load_data()
	return _bosses.get(id, {})


static func spawning() -> Dictionary:
	load_data()
	return _data.get("spawning", {})


static func normalize_difficulty(value: StringName) -> StringName:
	return value if DIFFICULTY_NAMES.has(value) else NORMAL


static func difficulty(id: StringName) -> Dictionary:
	load_data()
	var profiles: Dictionary = _data.get("difficulties", {})
	var profile: Dictionary = profiles.get(String(normalize_difficulty(id)), {})
	return DIFFICULTY_DEFAULTS.merged(spawning(), true).merged(profile, true)


static func encounter_rules(id: StringName) -> Dictionary:
	load_data()
	var rules: Dictionary = _data.beaconEncounters
	return {"xp": int(rules.xpPerLight), "lights": int(rules.xpLights),
		"bonus": int(rules.bonusPercent), "patrol": rules.patrol}.merged(rules[String(id)])


static func rarity_weights() -> Dictionary:
	load_data()
	return _data.get("rarityWeights", {})


static func fingerprint() -> String:
	load_data()
	return _fingerprint


static func _pair(first: StringName, second: StringName) -> StringName:
	var a := String(first)
	var b := String(second)
	return StringName(a + ":" + b if a < b else b + ":" + a)
