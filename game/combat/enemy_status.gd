extends RefCounted

const Config = preload("res://game/content/combat_config.gd")

var chill_ticks := 0
var burn_ticks := 0
var blind_ticks := 0
var stun_ticks := 0
var freeze_ticks := 0
var frost_slow_ticks := 0
var vulnerable_ticks := 0
var vulnerable_bonus := 0.0
var impulse := Vector3.ZERO
var pull_velocity := Vector3.ZERO
var aura: StringName = &""
var aura_ticks := 0
var _tick := 0
var _reaction_available: Dictionary[StringName, int] = {}
var _chilled_speed_factor := 1.0
var _burn_interval := 0
var _burn_damage := 0
var _until_burn_tick := 0


func chill(duration_ticks: int, speed_factor: float) -> void:
	if chill_ticks == 0 or speed_factor <= _chilled_speed_factor:
		chill_ticks = duration_ticks
		_chilled_speed_factor = speed_factor


func consume_chill() -> bool:
	if chill_ticks == 0:
		return false
	chill_ticks = 0
	return true


func speed_factor() -> float:
	if frost_slow_ticks > 0:
		return 0.85
	return _chilled_speed_factor if chill_ticks > 0 else 1.0


func apply_element(element: StringName, duration: int) -> Dictionary:
	if aura != &"" and aura != element:
		var reaction := Config.reaction(aura, element)
		if not reaction.is_empty():
			var id := StringName(reaction.id)
			if _tick < int(_reaction_available.get(id, 0)):
				return {}
			_reaction_available[id] = _tick + ceili(float(reaction.icdSeconds) * Engine.physics_ticks_per_second)
			aura = &""
			aura_ticks = 0
			return reaction
	aura = element
	aura_ticks = duration
	return {}


func ignite(duration_ticks: int, interval_ticks: int, damage: int) -> void:
	if burn_ticks == 0:
		_until_burn_tick = interval_ticks
	burn_ticks = duration_ticks
	_burn_interval = interval_ticks
	_burn_damage = damage


func advance_tick() -> int:
	_tick += 1
	chill_ticks = maxi(0, chill_ticks - 1)
	blind_ticks = maxi(0, blind_ticks - 1)
	stun_ticks = maxi(0, stun_ticks - 1)
	freeze_ticks = maxi(0, freeze_ticks - 1)
	frost_slow_ticks = maxi(0, frost_slow_ticks - 1)
	vulnerable_ticks = maxi(0, vulnerable_ticks - 1)
	if aura_ticks > 0:
		aura_ticks -= 1
		if aura_ticks == 0:
			aura = &""
	if burn_ticks == 0:
		return 0
	burn_ticks -= 1
	_until_burn_tick -= 1
	if _until_burn_tick > 0:
		return 0
	_until_burn_tick = _burn_interval
	return _burn_damage
