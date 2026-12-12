extends "res://game/world/chaser.gd"

@onready var _circle: MeshInstance3D = $ExplosionWarning

var fuse_left := 0.0
var explosion_radius := 0.0
var _explode: Dictionary
var _exploded := false


func configure(id: StringName, rule: Dictionary, health_multiplier: float) -> void:
	super.configure(id, rule, health_multiplier)
	_explode = rule.explodeConfig
	explosion_radius = float(_explode.explosionRadius)


func _ready() -> void:
	super._ready()
	(_circle.mesh as PlaneMesh).size = Vector2.ONE * explosion_radius * 2.0


func target_point(player_position: Vector3, lamp_position: Vector3) -> Vector3:
	if bool(_explode.prioritizePlacedLantern) and lamp_position.is_finite():
		return lamp_position
	return player_position


func chase(target: Vector3, delta: float) -> bool:
	if fuse_left > 0.0:
		_advance_hit_flash(delta)
		return false
	var offset := target - position
	if (not navigation_waypoint.is_finite()
			and Vector2(offset.x, offset.z).length_squared() <= pow(float(_explode.triggerRadius), 2.0)):
		_arm()
		return false
	_pursue(target, delta)
	return false


func advance_control(delta: float) -> bool:
	if fuse_left > 0.0:
		_advance_hit_flash(delta)
		return false
	return super.advance_control(delta)


func advance_hazard(delta: float) -> void:
	if fuse_left <= 0.0 or _exploded:
		return
	fuse_left = maxf(0.0, fuse_left - delta)
	if fuse_left > 0.000001:
		return
	_exploded = true
	_circle.hide()
	begin_area_attack()
	area_attack_requested.emit(self, position, position, explosion_radius, int(_explode.explosionDamage), 0.0)
	attack_feedback.emit(position, explosion_radius, Color("#ffa45d"), "")
	if health > 0 and apply_hit(health):
		self_defeated.emit(entity_id, position)
	else:
		queue_free()


func _on_lethal_hit() -> void:
	if _exploded:
		super._on_lethal_hit()
	else:
		_arm()


func _arm() -> void:
	if fuse_left > 0.0:
		return
	fuse_left = float(_explode.fuseDuration)
	_circle.show()
