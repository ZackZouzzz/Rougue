extends SceneTree
## Renderer check. Can also run externally with --main-pack against an earlier export.
const Config = preload("res://game/content/combat_config.gd")
const Bolt = preload("res://game/combat/configured_bolt.gd")
const Volley = preload("res://game/combat/fire_volley.gd")
const FIRE = preload("res://game/combat/fire_bolt.tscn")
var shots := Node3D.new()
var volley := Volley.new(FIRE)
var local_poses: Array[Transform3D] = []
var failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _spawn(index: int) -> Bolt:
	var bolt := Bolt.new()
	bolt.batched_fire = true
	bolt.configure(Config.spell(Config.FIRE), {}, 24, Vector3(index % 20, 0, index / 20),
		Vector3.BACK.rotated(Vector3.UP, index * 0.11), false)
	shots.add_child(bolt)
	return bolt


func _check(ok: bool, message: String) -> void:
	print("PASS | " if ok else "FAIL | ", message)
	failures += int(not ok)


func _geometry() -> void:
	var template := FIRE.instantiate()
	if volley._parts.size() == 4:
		# External comparison with the old two-batches-per-tint export.
		for part: MeshInstance3D in template.get_children():
			local_poses.append(part.transform)
	else:
		local_poses.append(Transform3D.IDENTITY)
		var mesh := volley._parts[0].mesh
		_check(volley._parts.size() == 2 and volley._parts[1].mesh == mesh and mesh.get_surface_count() == 2,
			"Each tint uses both surfaces of the same mesh")
		for part: MeshInstance3D in template.get_children():
			var surface := part.get_index()
			var source := part.mesh.surface_get_arrays(0)
			var baked := mesh.surface_get_arrays(surface)
			var same: bool = baked[Mesh.ARRAY_INDEX] == source[Mesh.ARRAY_INDEX] and (
				baked[Mesh.ARRAY_VERTEX].size() == source[Mesh.ARRAY_VERTEX].size())
			if same:
				for i in source[Mesh.ARRAY_VERTEX].size():
					var vertex: Vector3 = part.transform * source[Mesh.ARRAY_VERTEX][i]
					if not vertex.is_equal_approx(baked[Mesh.ARRAY_VERTEX][i]):
						same = false
						break
			_check(same and mesh.surface_get_material(surface) == part.get_active_material(0),
				"Vertex positions, triangles and material match " + str(part.name))
		_check(volley.get_child(1).material_override == Bolt.LAMP_GOLD, "Gold material covers both surfaces")
	template.free()


func _matches() -> bool:
	# Independently reconstruct the expected dense ordering for each color.
	for gold in [false, true]:
		var index := 0
		var start := local_poses.size() if gold else 0
		for node in shots.get_children():
			var shot := node as Bolt
			if shot == null or not shot.batched_fire or shot.empowered != gold or not shot.visible or shot.is_queued_for_deletion():
				continue
			for part in local_poses.size():
				var mesh: MultiMesh = volley._parts[start + part]
				if index >= mesh.visible_instance_count or not mesh.get_instance_transform(index).is_equal_approx(
						shot.transform * local_poses[part]):
					return false
			index += 1
		for part in local_poses.size():
			if volley._parts[start + part].visible_instance_count != index:
				return false
	return true


func _refresh(label: String) -> void:
	volley._process(0.0)
	_check(_matches(), label)


func _benchmark() -> void:
	# Isolate CPU preparation. Skip movement itself and frame presentation.
	volley.set_process(false)
	var moving: Array[int] = []
	var repeated: Array[int] = []
	var actors := shots.get_children()
	for i in 530:
		for node: Node3D in actors:
			node.position.x += 0.04
		var begin := Time.get_ticks_usec()
		volley._process(0.0)
		var middle := Time.get_ticks_usec()
		volley._process(0.0)
		var end := Time.get_ticks_usec()
		if i >= 30:
			moving.append(middle - begin)
			repeated.append(end - middle)
	moving.sort()
	repeated.sort()
	print("Volley CPU us, 300 shots, 500 pairs: moving p50/p95=%d/%d repeated p50/p95=%d/%d" % [
		moving[249], moving[474], repeated[249], repeated[474]])
	_check(_matches(), "All poses after paired updates")


func _verify() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("A renderer is required")
		quit(1)
		return
	root.add_child(shots)
	shots.add_child(volley, false, Node.INTERNAL_MODE_FRONT)
	_geometry()
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.0
	camera.position = Vector3(1, 3, 0)
	camera.rotation.x = -PI / 2.0
	root.add_child(camera)
	var a := _spawn(0)
	var b := _spawn(1)
	var c := _spawn(2)
	c.empower()
	await RenderingServer.frame_post_draw
	_check(_matches(), "Identity pose, mixed colors and both fire meshes")
	var path := OS.get_environment("ROUGUE_VOLLEY_IMAGE")
	if not path.is_empty():
		_check(root.get_texture().get_image().save_png(path) == OK, "Rendered sample saved")
	_refresh("Repeated render with no physics step")
	b.position.z -= 2.0
	b.rotation.y += 0.45
	b.scale *= 1.2
	_refresh("External movement without a physics step")
	a.empower()
	_refresh("Empowerment repacks both colors")
	a.hide()
	_refresh("Hidden shot vacates its slot")
	a.show()
	b.queue_free()
	_refresh("Queued removal before deletion")
	await process_frame
	var other := Node3D.new()
	shots.add_child(other)
	var plain := _spawn(3)
	plain.batched_fire = false
	_refresh("Skip other projectile types")
	other.free()
	plain.batched_fire = true
	shots.move_child(c, 0)
	_refresh("Reorder and replace without changing capacity")
	for i in range(shots.get_child_count(), 300):
		_spawn(i + 1)
	_refresh("Capacity growth also restores unchanged slots")
	paused = true
	var previous := volley._parts[0].get_instance_transform(0)
	plain.position.x += 1.0
	await process_frame
	await RenderingServer.frame_post_draw
	_check(previous == volley._parts[0].get_instance_transform(0), "Pause freezes presentation")
	paused = false
	for i in 3:
		plain.position.z -= 0.1
	await process_frame
	await RenderingServer.frame_post_draw
	_check(_matches(), "Resume shows the latest pose after multiple steps")
	if OS.get_environment("ROUGUE_VOLLEY_BENCH") == "1":
		_benchmark()
	for node in shots.get_children():
		node.free()
	_refresh("Clear all instances")
	_spawn(0)
	_refresh("Reuse after emptying")
	shots.free()
	print("Fire volley smoke finished with %d failure(s)." % failures)
	quit(int(failures > 0))
