extends Node

signal health_changed(current: int, maximum: int)
signal damaged(amount: int, source: StringName)
signal blocked(amount: int)

const Charm = preload("res://game/combat/lamp_charm.gd")
var charm := Charm.new()

@export var max_health: int = 100
@export var protection_seconds: float = 0.6

@onready var current_health: int = max_health

var protection_ticks := 0
var hits_taken := 0


func advance_tick() -> void:
	protection_ticks = maxi(0, protection_ticks - 1)


func increase_max_health(amount: int) -> void:
	max_health += amount
	current_health = mini(max_health, current_health + amount)
	health_changed.emit(current_health, max_health)


func revive() -> void:
	current_health = ceili(max_health * 0.5)
	protection_ticks = Engine.physics_ticks_per_second
	health_changed.emit(current_health, max_health)


func restore_health(amount: int) -> void:
	if current_health > 0 and current_health < max_health and amount > 0:
		current_health = mini(max_health, current_health + amount)
		health_changed.emit(current_health, max_health)


func take_damage(amount: int, source: StringName = &"unknown") -> void:
	if current_health == 0 or protection_ticks > 0 or amount <= 0:
		return

	if charm.ready:
		var reduction := mini(Charm.BLOCK, amount)
		amount -= reduction
		charm.trigger(reduction)
		blocked.emit(reduction)
		if amount == 0:
			protection_ticks = ceili(protection_seconds * Engine.physics_ticks_per_second)
			return
	var lost := mini(current_health, amount)
	current_health -= lost
	hits_taken += 1
	damaged.emit(lost, source)
	protection_ticks = ceili(protection_seconds * Engine.physics_ticks_per_second)
	health_changed.emit(current_health, max_health)
