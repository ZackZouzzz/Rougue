extends CharacterBody3D

signal hostile_shot_requested(origin: Vector3, direction: Vector3, speed: float, damage: int, source: StringName)
signal area_attack_requested(attacker: Node3D, from: Vector3, to: Vector3, radius: float, damage: int, force: float)
signal self_defeated(entity_id: int, point: Vector3)
signal attack_feedback(point: Vector3, radius: float, tint: Color, title: String)
signal summons_requested(enemy_id: StringName, count: int)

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
const HIT_FLASH_SECONDS := 0.08

@onready var health: int = max_health
@onready var _body: MeshInstance3D = $Body
@onready var _hit_flash_material: Material = $Body.material_overlay
@onready var _chill_mark: MeshInstance3D = $ChillMark
@onready var _burn_mark: MeshInstance3D = $BurnMark
@onready var _rest_scale := _body.scale

var _flash_remaining := 0.0


func _ready() -> void:
	_body.material_overlay = null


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
	_advance_hit_flash(delta)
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
	return Vector2(separation.x, separation.z).length_squared() <= pow(CONTACT_RADIUS * scale.x, 2.0)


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
	if status.blind_ticks == 0 and status.stun_ticks == 0:
		return true
	_advance_hit_flash(delta)
	return false


func interrupt_attack() -> void:
	pass


func _advance_hit_flash(delta: float) -> void:
	_flash_remaining = maxf(0.0, _flash_remaining - delta)
	if _flash_remaining == 0.0 and _body.material_overlay != null:
		_body.material_overlay = null
		_body.scale = _rest_scale
	elif _flash_remaining > 0.0:
		_body.scale = _rest_scale * (1.0 + 0.12 * _flash_remaining / HIT_FLASH_SECONDS)


func update_status_marks() -> void:
	_chill_mark.visible = status.chill_ticks > 0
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
		_flash_remaining = HIT_FLASH_SECONDS
		_body.material_overlay = _hit_flash_material
		return false

	collision_layer = 0
	collision_mask = 0
	_on_lethal_hit()
	return true


func _on_lethal_hit() -> void:
	hide()
	queue_free()
