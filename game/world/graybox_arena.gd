@tool
extends StaticBody3D

const HALF_SIZE := Vector2(8.64, 4.8)
const WALL_THICKNESS := 0.32
const WALL_HEIGHT := 0.24
const VISIBLE_WALL_HEIGHT := 0.16
const FloorShader = preload("res://game/world/arena_floor.gdshader")

@export var half_size := HALF_SIZE
@export var spawn_marker_position := Vector3.ZERO


func _ready() -> void:
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = half_size * 2.0
	var floor_material := ShaderMaterial.new()
	floor_material.shader = FloorShader
	_add_mesh(floor_mesh, floor_material, Vector3.ZERO)

	var stone := _stone_material(Color("#32434b"))
	var wall_stone := _stone_material(Color("#495c64"))
	var copper := _stone_material(Color("#806647"))
	var arena_base := BoxMesh.new()
	arena_base.size = Vector3(half_size.x * 2.0 + 0.92, 0.24, half_size.y * 2.0 + 0.92)
	_add_mesh(arena_base, stone, Vector3(0.0, -0.126, 0.0))

	var spawn_marker := CylinderMesh.new()
	spawn_marker.top_radius = 0.54
	spawn_marker.bottom_radius = 0.57
	spawn_marker.radial_segments = 8
	spawn_marker.height = 0.064
	_add_mesh(spawn_marker, wall_stone, spawn_marker_position + Vector3.DOWN * 0.012)

	var across_x := Vector3(half_size.x * 2.0 + WALL_THICKNESS * 2.0, WALL_HEIGHT, WALL_THICKNESS)
	var across_z := Vector3(WALL_THICKNESS, WALL_HEIGHT, half_size.y * 2.0)
	var wall_center := half_size + Vector2.ONE * WALL_THICKNESS * 0.5
	for side in [-1.0, 1.0]:
		_add_wall(Vector3(0.0, WALL_HEIGHT * 0.5, side * wall_center.y), across_x, wall_stone, copper)
		_add_wall(Vector3(side * wall_center.x, WALL_HEIGHT * 0.5, 0.0), across_z, wall_stone, copper)


func _add_wall(center: Vector3, size: Vector3, stone: Material, trim: Material) -> void:
	var body := BoxMesh.new()
	body.size = Vector3(size.x, VISIBLE_WALL_HEIGHT, size.z)
	_add_mesh(body, stone, Vector3(center.x, VISIBLE_WALL_HEIGHT * 0.5, center.z))

	var cap := BoxMesh.new()
	cap.size = Vector3(size.x - 0.04, 0.025, size.z - 0.04)
	_add_mesh(cap, trim, Vector3(center.x, VISIBLE_WALL_HEIGHT + cap.size.y * 0.5, center.z))

	var shape := BoxShape3D.new()
	shape.size = size
	var wall := CollisionShape3D.new()
	wall.shape = shape
	wall.position = center
	add_child(wall, false, Node.INTERNAL_MODE_BACK)


func _add_mesh(mesh: PrimitiveMesh, material: Material, center: Vector3) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = center
	add_child(instance, false, Node.INTERNAL_MODE_BACK)


func _stone_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.92
	return material
