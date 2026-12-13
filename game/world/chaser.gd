extends CharacterBody3D

signal hostile_shot_requested(origin: Vector3, direction: Vector3, speed: float, damage: int, source: StringName)
signal area_attack_requested(attacker: Node3D, from: Vector3, to: Vector3, radius: float, damage: int, force: float)
signal self_defeated(entity_id: int, point: Vector3)
signal attack_feedback(point: Vector3, radius: float, tint: Color, title: String)
signal summons_requested(enemy_id: StringName, count: int)

const CreatureRig = preload("res://game/world/bestiary/creature_rig.gd")
const EnemyStatus = preload("res://game/combat/enemy_status.gd")
const BridgeShield = preload("res://game/world/bridge_shield.gd")

@export var move_speed: float = 1.05
@export var contact_damage: int = 10
@export var max_health: int = 20
@export var damage_source: StringName = &"chaser"

var entity_id: int
var status := EnemyStatus.new()
var config_id: StringName
var xp_value := 1
var knockback_resist := 0.0
var drops_relic := false
var spell_cover: BridgeShield
var armor_source: Node3D
var navigation_waypoint := Vector3.INF
var _area_victims: Dictionary[int, bool] = {}

const CONTACT_RADIUS := 0.38
const STOP_DISTANCE := 0.32

@onready var health: int = max_health
@onready var rig: CreatureRig = $Body
@onready var _chill_mark: MeshInstance3D = $ChillMark
@onready var _burn_mark: MeshInstance3D = $BurnMark


func _ready() -> void:
	var height := rig.height()
	_chill_mark.position.y = height
	_burn_mark.position.y = height + 0.02


func configure(id: StringName, rule: Dictionary, health_multiplier: float) -> void:
	config_id = id
	max_health = maxi(1, roundi(float(rule.maxHp) * health_multiplier))
	move_speed = float(rule.moveSpeed)
	contact_damage = int(rule.contactDamage)
	xp_value = int(rule.get("xpValue", 1))
	knockback_resist = float(rule.knockbackResist)
	drops_relic = bool(rule.get("dropRelicChest", false))


func chase(target: Vector3, delta: float) -> bool:
	return _pursue(target, delta)


func _pursue(target: Vector3, delta: float) -> bool:
	var destination := navigation_waypoint if navigation_waypoint.is_finite() else target
	var displacement := destination - position
	displacement.y = 0.0
	var stop := 0.0 if navigation_waypoint.is_finite() else STOP_DISTANCE * scale.x
	var motion := displacement.normalized() * maxf(0.0, displacement.length() - stop)
	if not motion.is_zero_approx():
		rotation.y = atan2(displacement.x, displacement.z)
	velocity = motion.limit_length(move_speed * status.speed_factor() * delta) / delta
	move_and_slide()

	var separation := target - position
	var near := Vector2(separation.x, separation.z).length_squared() <= pow(CONTACT_RADIUS * scale.x, 2.0)
	if near:
		rig.contact()
	return near


func target_point(player_position: Vector3, _lamp_position: Vector3) -> Vector3:
	return player_position


func advance_hazard(_delta: float) -> void:
	pass


func begin_area_attack() -> void:
	_area_victims.clear()


func claim_area_victim(actor: Node3D) -> bool:
	var id := actor.get_instance_id()
	if _area_victims.has(id):
		return false
	_area_victims[id] = true
	return true


func push_away_from(point: Vector3, force: float) -> void:
	if not is_zero_approx(force):
		var direction := Vector3(position.x - point.x, 0.0, position.z - point.z).normalized()
		status.impulse += (basis.z if direction.is_zero_approx() else direction) * force


func advance_control(delta: float) -> bool:
	var forced_velocity := (status.impulse + status.pull_velocity) * (1.0 - knockback_resist)
	if not forced_velocity.is_zero_approx():
		move_and_collide(forced_velocity * delta)
	if not status.impulse.is_zero_approx():
		status.impulse = status.impulse.move_toward(Vector3.ZERO, 22.0 * delta)
	status.pull_velocity = Vector3.ZERO
	return status.blind_ticks == 0 and status.stun_ticks == 0 and status.freeze_ticks == 0


func interrupt_attack() -> void:
	pass


func update_status_marks() -> void:
	_chill_mark.visible = status.chill_ticks > 0 or status.frost_slow_ticks > 0 or status.freeze_ticks > 0
	if status.freeze_ticks > 0:
		_chill_mark.scale = Vector3.ONE * 2.2
	elif _chill_mark.scale.x > 2.0:
		_chill_mark.scale = Vector3.ONE
	if rig.crowd == null:
		_burn_mark.visible = status.burn_ticks > 0


func blocks_spell_from(source: Vector3) -> bool:
	return spell_cover != null and spell_cover.intercepts(source, global_position)


func effective_damage(damage: int) -> int:
	if is_instance_valid(armor_source) and not armor_source.is_queued_for_deletion():
		damage = roundi(damage * 0.7)
	return roundi(damage * (1.0 + status.vulnerable_bonus)) if status.vulnerable_ticks > 0 else damage


func apply_hit(damage: int) -> bool:
	if health == 0 or damage <= 0:
		return false
	health = maxi(0, health - effective_damage(damage))
	if health > 0:
		return false

	collision_layer = 0
	collision_mask = 0
	_on_lethal_hit()
	return true


func _on_lethal_hit() -> void:
	rig.vanish()
	hide()
	queue_free()
