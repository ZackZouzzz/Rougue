extends CharacterBody3D

const EnemyStatus = preload("res://game/combat/enemy_status.gd")

@export var move_speed: float = 1.05
@export var contact_damage: int = 10
@export var max_health: int = 20
@export var damage_source: StringName = &"chaser"

var entity_id: int
var status := EnemyStatus.new()

const CONTACT_RADIUS := 0.38
const STOP_DISTANCE := 0.32
const HIT_FLASH_SECONDS := 0.11

@onready var health: int = max_health
@onready var _body: MeshInstance3D = $Body
@onready var _hit_flash_material: Material = $Body.material_overlay
@onready var _chill_mark: MeshInstance3D = $ChillMark
@onready var _burn_mark: MeshInstance3D = $BurnMark

var _flash_remaining := 0.0


func _ready() -> void:
	_body.material_overlay = null


func chase(target: Vector3, delta: float) -> bool:
	_advance_hit_flash(delta)
	var displacement := target - position
	displacement.y = 0.0
	var motion := displacement.normalized() * maxf(0.0, displacement.length() - STOP_DISTANCE)
	if not motion.is_zero_approx():
		rotation.y = atan2(displacement.x, displacement.z)
	velocity = motion.limit_length(move_speed * status.speed_factor() * delta) / delta
	move_and_slide()

	var separation := target - position
	return Vector2(separation.x, separation.z).length_squared() <= CONTACT_RADIUS * CONTACT_RADIUS


func _advance_hit_flash(delta: float) -> void:
	_flash_remaining = maxf(0.0, _flash_remaining - delta)
	if _flash_remaining == 0.0 and _body.material_overlay != null:
		_body.material_overlay = null


func update_status_marks() -> void:
	_chill_mark.visible = status.chill_ticks > 0
	_burn_mark.visible = status.burn_ticks > 0


func apply_hit(damage: int) -> bool:
	if health == 0 or damage <= 0:
		return false

	health = maxi(0, health - damage)
	if health > 0:
		_flash_remaining = HIT_FLASH_SECONDS
		_body.material_overlay = _hit_flash_material
		return false

	collision_layer = 0
	collision_mask = 0
	hide()
	queue_free()
	return true
