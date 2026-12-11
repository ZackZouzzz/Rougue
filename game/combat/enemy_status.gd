extends RefCounted

var chill_ticks := 0
var burn_ticks := 0
var _chilled_speed_factor := 1.0
var _burn_interval := 0
var _burn_damage := 0
var _until_burn_tick := 0


func chill(duration_ticks: int, speed_factor: float) -> void:
	chill_ticks = duration_ticks
	_chilled_speed_factor = speed_factor


func consume_chill() -> bool:
	if chill_ticks == 0:
		return false
	chill_ticks = 0
	return true


func speed_factor() -> float:
	return _chilled_speed_factor if chill_ticks > 0 else 1.0


func ignite(duration_ticks: int, interval_ticks: int, damage: int) -> void:
	if burn_ticks == 0:
		_until_burn_tick = interval_ticks
	burn_ticks = duration_ticks
	_burn_interval = interval_ticks
	_burn_damage = damage


func advance_tick() -> int:
	chill_ticks = maxi(0, chill_ticks - 1)
	if burn_ticks == 0:
		return 0
	burn_ticks -= 1
	_until_burn_tick -= 1
	if _until_burn_tick > 0:
		return 0
	_until_burn_tick = _burn_interval
	return _burn_damage
