extends RefCounted

const Config = preload("res://game/content/combat_config.gd")

var counted_ignite := false
var counted_freeze := false
var shock_ticks := 0
var cold_ticks := 0
var cold_hits := 0
var trail_ready := 0
var vortex_ready := 0
var orbit_ready := 0
var cyclone_ready := 0
var crystal_ready := 0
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
var burn_damage := 0.0
var burn_generation := 0
var burn_layers := 1
var melting := false
var lava_ticks := 0
var burn_last_tick := false
var ember_ready := 0
var _burn_fraction := 0.0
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
	var speed := 0.85 if frost_slow_ticks > 0 else (_chilled_speed_factor if chill_ticks > 0 else 1.0)
	return minf(speed, 0.75) if lava_ticks > 0 else speed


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


func ignite(duration_ticks: int, interval_ticks: int, damage: float, generation := 0,
		stackable := false, melt := false) -> void:
	# Never downgrade lantern fire or postpone the next tick.
	if burn_ticks > 0 and damage < burn_damage:
		return
	burn_layers = 2 if stackable and burn_ticks > 0 else 1
	melting = melt
	if burn_ticks == 0:
		_until_burn_tick = interval_ticks
		_burn_fraction = 0.0
	burn_ticks = duration_ticks
	_burn_interval = interval_ticks
	burn_damage = damage
	burn_generation = generation


func advance_tick() -> int:
	_tick += 1
	burn_last_tick = false
	shock_ticks = maxi(0, shock_ticks - 1)
	cold_ticks = maxi(0, cold_ticks - 1)
	lava_ticks = maxi(0, lava_ticks - 1)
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
	burn_last_tick = burn_ticks == 0
	_burn_fraction += burn_damage * burn_layers
	var damage := floori(_burn_fraction + 0.000001)
	_burn_fraction -= damage
	return damage
