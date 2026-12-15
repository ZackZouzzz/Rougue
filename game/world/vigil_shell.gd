extends MeshInstance3D
## The existing shell shader and Chaser.effective_damage share the same +Z front.
## Only contract elites get this node. Its clock belongs to the run, not the renderer.
const Chaser = preload("res://game/world/chaser.gd")
var next_turn := 0


func _init() -> void:
	var plane := PlaneMesh.new()
	var material := ShaderMaterial.new()
	material.shader = preload("res://game/world/shell_warning.gdshader")
	plane.material = material
	plane.size = Vector2.ONE * 2.25
	mesh = plane
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	name = "VigilShell"


func advance(elite: Chaser, tick: int) -> void:
	if tick >= next_turn:
		var heading := elite.position.direction_to(elite.shell_target.position)
		if not heading.is_zero_approx():
			elite.shell_front = heading
		elif elite.shell_front.is_zero_approx():
			elite.shell_front = Vector3.FORWARD
		rotation.y = atan2(elite.shell_front.x, elite.shell_front.z)
		next_turn = tick + 2 * Engine.physics_ticks_per_second
	position = elite.position + Vector3.UP * 0.07
