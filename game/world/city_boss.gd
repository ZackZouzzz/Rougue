extends "res://game/world/gatekeeper.gd"
## The city clock schedules attacks. Reuse the base boss rig, health scaling and replication.

var armored := false:
	set(value):
		armored = value
		$Armor.visible = value
var casting := false


func effective_damage(damage: int) -> int:
	var amount := super.effective_damage(damage)
	return roundi(amount * 0.7) if armored else amount


func advance_control(delta: float) -> bool:
	if not enraged and health * 2 <= max_health:
		set_enraged(true)
	if casting or status.stun_ticks > 0 or status.blind_ticks > 0:
		_advance_hit_flash(delta)
		return false
	return true


func chase(target: Vector3, delta: float) -> bool:
	return _pursue(target, delta)


func interrupt_attack() -> void:
	# Interrupts must not cancel a district's independent warning.
	pass
