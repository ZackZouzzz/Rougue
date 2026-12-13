extends Node3D
## Keep the projectile nodes authoritative. Draw tips and tails in two batches per tint.
const Bolt = preload("res://game/combat/configured_bolt.gd")
var _parts: Array[MultiMesh] = []
var _local: Array[Transform3D] = []
var _capacity := 0


func _init(scene: PackedScene) -> void:
	var template := scene.instantiate()
	for empowered in [false, true]:
		for part: MeshInstance3D in template.get_children():
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = part.mesh
			var display := MultiMeshInstance3D.new()
			display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			display.multimesh = batch
			if empowered:
				display.material_override = Bolt.LAMP_GOLD
			_parts.append(batch)
			_local.append(part.transform)
			add_child(display)
	template.free()


func _process(_delta: float) -> void:
	var shots := get_parent().get_children()
	if shots.size() > _capacity:
		_capacity = maxi(8, nearest_po2(shots.size()))
		for batch in _parts:
			batch.instance_count = _capacity
	var plain := 0
	var gold := 0
	var stride := _parts.size() >> 1
	for shot in shots:
		if not shot is Bolt or not shot.batched_fire or shot.is_queued_for_deletion() or not shot.visible:
			continue
		var idx := gold if shot.empowered else plain
		var start := stride if shot.empowered else 0
		var pose: Transform3D = shot.transform
		for part in range(start, start + stride):
			_parts[part].set_instance_transform(idx, pose * _local[part])
		if shot.empowered:
			gold += 1
		else:
			plain += 1
	for part in stride:
		_parts[part].visible_instance_count = plain
		_parts[part + stride].visible_instance_count = gold
