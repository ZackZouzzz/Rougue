extends Node3D
## Two surfaces share a single pose for each shot. Keep plain and empowered tints separate.
const Bolt = preload("res://game/combat/configured_bolt.gd")
var _parts: Array[MultiMesh] = []
var _poses: Array[Transform3D] = []
var _capacity := 0


func _init(scene: PackedScene) -> void:
	var template := scene.instantiate()
	var mesh := ArrayMesh.new()
	for part: MeshInstance3D in template.get_children():
		for surface in part.mesh.get_surface_count():
			var builder := SurfaceTool.new()
			builder.append_from(part.mesh, surface, part.transform)
			builder.set_material(part.get_active_material(surface))
			builder.commit(mesh)
	template.free()
	for empowered in [false, true]:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		var display := MultiMeshInstance3D.new()
		display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		display.multimesh = batch
		if empowered:
			display.material_override = Bolt.LAMP_GOLD
		_parts.append(batch)
		add_child(display)


func _process(_delta: float) -> void:
	var shots := get_parent().get_children()
	var old_plain := _parts[0].visible_instance_count
	var old_gold := _parts[1].visible_instance_count
	if shots.size() > _capacity:
		_capacity = maxi(8, nearest_po2(shots.size()))
		for batch in _parts:
			batch.instance_count = _capacity
		# Resizing a MultiMesh discards its old instance transforms.
		_poses.resize(_capacity * 2)
		old_plain = -1
		old_gold = -1
	var plain := 0
	var gold := 0
	for shot in shots:
		if not shot is Bolt or not shot.batched_fire or shot.is_queued_for_deletion() or not shot.visible:
			continue
		# Compare the destination slot, not the projectile. Deletion and empowerment
		# can move an unchanged shot to a different slot between physics ticks.
		var pose: Transform3D = shot.transform
		if shot.empowered:
			var slot := _capacity + gold
			if gold >= old_gold or _poses[slot] != pose:
				_poses[slot] = pose
				_parts[1].set_instance_transform(gold, pose)
			gold += 1
		else:
			if plain >= old_plain or _poses[plain] != pose:
				_poses[plain] = pose
				_parts[0].set_instance_transform(plain, pose)
			plain += 1
	if plain != old_plain:
		_parts[0].visible_instance_count = plain
	if gold != old_gold:
		_parts[1].visible_instance_count = gold
