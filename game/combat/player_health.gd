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
var shield := 0
var shield_until := 0
var shield_ready := 0
var outside_since := -1
var shields_earned := 0


func advance_tide(actor: Node, objective: Node, tick: int) -> bool:
	var hz := Engine.physics_ticks_per_second
	if tick >= shield_until or current_health <= 0:
		shield = 0
	if current_health <= 0 or objective.carrying:
		outside_since = -1
	elif actor.left_field:
		outside_since = tick
	elif objective.contains(actor.position):
		var earned: bool = actor.entered_field and tick >= shield_ready and outside_since >= 0 and tick - outside_since >= roundi(1.5 * hz)
		outside_since = -1
		if earned:
			shield = 12
			shield_until = tick + 3 * hz
			shield_ready = tick + 8 * hz
			shields_earned += 1
			return true
	return false


func tide_hint(tick: int) -> String:
	var hz := float(Engine.physics_ticks_per_second)
	if current_health <= 0:
		return "倒地 · 等待救援"
	if shield > 0:
		return "踏浪归来 · 护盾 %d · %.1f 秒" % [shield, maxf(0, shield_until - tick) / hz]
	if tick < shield_ready:
		return "护盾冷却 %.1f 秒" % ((shield_ready - tick) / hz)
	if outside_since >= 0:
		var remaining := 1.5 - (tick - outside_since) / hz
		return "现在返阵 · 获得 12 护盾" if remaining <= 0 else "离阵再等 %.1f 秒" % remaining
	return "主动离阵 1.5 秒再回圈得盾"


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

	if shield > 0:
		var absorbed := mini(amount, shield)
		shield -= absorbed
		amount -= absorbed
		if amount == 0:
			protection_ticks = ceili(protection_seconds * Engine.physics_ticks_per_second)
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
	if current_health == 0:
		outside_since = -1
	hits_taken += 1
	damaged.emit(lost, source)
	protection_ticks = ceili(protection_seconds * Engine.physics_ticks_per_second)
	health_changed.emit(current_health, max_health)
