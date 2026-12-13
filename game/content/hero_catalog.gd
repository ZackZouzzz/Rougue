extends RefCounted

const Config = preload("res://game/content/combat_config.gd")
const LAMPLIGHTER := &"lamplighter"
const NIGHTWATCH := &"nightwatch"
const THUNDERCALLER := &"thundercaller"
const ECHO := &"echo_mage"
const ECHO_HERO := {"name": "回声术士", "primary_spell": Config.FUSE, "source": &"echo_lab",
	"cloak_tint": Color("#f27854")}
const TIDEKEEPER := &"tidekeeper"
const TRIAL_HERO := {"name": "听潮人", "primary_spell": Config.WAKE, "source": &"salt_lab",
	"cloak_tint": Color("#31d9c5")}
const DEFAULT_SECONDARY := Config.VOLT

const DEFINITIONS := {
	LAMPLIGHTER: {"name": "守灯人", "primary_spell": Config.FIRE, "source": &"initial",
		"cloak_tint": Color.WHITE},
	NIGHTWATCH: {"name": "巡夜人", "primary_spell": Config.ICE, "source": &"initial",
		"cloak_tint": Color("#6c94bf")},
	THUNDERCALLER: {"name": "引雷师", "primary_spell": Config.VOLT, "source": &"level_clear",
		"cloak_tint": Color("#a786dc")},
}


static func definition(id: StringName) -> Dictionary:
	if id == ECHO:
		return ECHO_HERO
	return TRIAL_HERO if id == TIDEKEEPER else DEFINITIONS.get(id, DEFINITIONS[LAMPLIGHTER])


static func initial_heroes() -> Array[StringName]:
	var available: Array[StringName] = []
	for id: StringName in DEFINITIONS:
		if DEFINITIONS[id].source == &"initial":
			available.append(id)
	return available


static func allows_secondary(hero_id: StringName, spell: StringName, frost_unlocked: bool) -> bool:
	return spell == &"" or (spell not in [Config.WAKE, Config.FUSE] and spell != definition(hero_id).primary_spell
		and (spell != Config.ICE or frost_unlocked) and not Config.spell(spell).is_empty())
