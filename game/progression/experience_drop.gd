extends Node3D

var value := 1
var relic := false
var visual_slot := -1


func configure(amount: int, free_upgrade: bool = false) -> void:
	value = amount
	relic = free_upgrade
	var gem := get_node(^"Gem") as MeshInstance3D
	if relic:
		var chest := BoxMesh.new()
		chest.size = Vector3(0.30, 0.24, 0.24)
		var gold := StandardMaterial3D.new()
		gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gold.albedo_color = Color("#ffc76d")
		chest.material = gold
		gem.mesh = chest
		gem.rotation = Vector3(0.0, PI / 4.0, 0.0)
	elif value >= 10:
		gem.scale = Vector3.ONE * 1.75
