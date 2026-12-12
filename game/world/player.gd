extends CharacterBody3D

@export var move_speed: float = 2.0

@onready var _visual: Node3D = $Mage
@onready var _cloak: MeshInstance3D = $Mage/Cloak

var _hurt_material := StandardMaterial3D.new()


func _ready() -> void:
	_hurt_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hurt_material.albedo_color = Color("#ffd1a8")


func apply_movement(direction: Vector2) -> void:
	var heading := direction.limit_length()
	velocity = Vector3(heading.x, 0.0, heading.y) * move_speed
	move_and_slide()
	if not heading.is_zero_approx():
		_visual.rotation.y = atan2(heading.x, heading.y)


func set_hurt_flash(visible_flash: bool) -> void:
	var material := _hurt_material if visible_flash else null
	if _cloak.material_override != material:
		_cloak.material_override = material


func set_downed(downed: bool) -> void:
	var height := 0.45 if downed else 1.0
	if _visual.scale.y != height:
		_visual.scale.y = height
