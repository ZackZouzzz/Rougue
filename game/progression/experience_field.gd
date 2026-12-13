extends MultiMeshInstance3D

const ExperienceDrop = preload("res://game/progression/experience_drop.gd")
const DROP_SCENE: PackedScene = preload("res://game/progression/experience_drop.tscn")
const CELL_SIZE := 1.0
const PAGE_SIZE := 4096

var _cells: Dictionary[Vector2i, Array] = {}
var _visible_drops: Array[ExperienceDrop] = []
var _pages: Array[MultiMesh] = []
var _bounds: AABB
var _gem_transform: Transform3D


func set_arena_bounds(half_size: Vector2) -> void:
	var extent := half_size + Vector2.ONE
	_bounds = AABB(Vector3(-extent.x, -0.5, -extent.y), Vector3(2.0 * extent.x, 2.0, 2.0 * extent.y))
	for page in _pages:
		page.custom_aabb = _bounds


func _new_page() -> void:
	# Keep prior GPU buffers intact when a dense wave pushes the count past a page.
	var page := MultiMesh.new()
	page.transform_format = MultiMesh.TRANSFORM_3D
	if _pages.is_empty():
		var prototype := DROP_SCENE.instantiate()
		var gem := prototype.get_node(^"Gem") as MeshInstance3D
		_gem_transform = gem.transform
		page.mesh = gem.mesh
		prototype.free()
	else:
		page.mesh = multimesh.mesh
	page.custom_aabb = _bounds
	page.instance_count = PAGE_SIZE
	page.visible_instance_count = 0
	var display := self as MultiMeshInstance3D
	if not _pages.is_empty():
		display = MultiMeshInstance3D.new()
		add_child(display)
	display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	display.multimesh = page
	_pages.append(page)


func register_drop(node: Node) -> void:
	var drop := node as ExperienceDrop
	if drop == null:
		return
	var key := _cell(drop.position.x, drop.position.z)
	if not _cells.has(key):
		_cells[key] = []
	_cells[key].append(drop)

	if drop.relic or DisplayServer.get_name() == "headless":
		return
	drop.visual_slot = _visible_drops.size()
	if drop.visual_slot == _pages.size() * PAGE_SIZE:
		_new_page()
	_visible_drops.append(drop)
	_write_transform(drop.visual_slot)
	_pages[drop.visual_slot / PAGE_SIZE].visible_instance_count = drop.visual_slot % PAGE_SIZE + 1


func unregister_drop(node: Node) -> void:
	var drop := node as ExperienceDrop
	if drop == null:
		return
	var key := _cell(drop.position.x, drop.position.z)
	var cell := _cells.get(key, []) as Array
	cell.erase(drop)
	if cell.is_empty():
		_cells.erase(key)

	var slot := drop.visual_slot
	if slot < 0:
		return
	var last := _visible_drops.pop_back() as ExperienceDrop
	if last != drop:
		last.visual_slot = slot
		_visible_drops[slot] = last
		_write_transform(slot)
	drop.visual_slot = -1
	var tail := _visible_drops.size()
	_pages[tail / PAGE_SIZE].visible_instance_count = tail % PAGE_SIZE


func nearby(player_position: Vector3, radius: float) -> Array[ExperienceDrop]:
	var found: Array[ExperienceDrop] = []
	var first := _cell(player_position.x - radius, player_position.z - radius)
	var last := _cell(player_position.x + radius, player_position.z + radius)
	var radius_squared := radius * radius
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var key := Vector2i(x, z)
			if not _cells.has(key):
				continue
			for drop: ExperienceDrop in _cells[key]:
				var offset := drop.position - player_position
				if Vector2(offset.x, offset.z).length_squared() <= radius_squared:
					found.append(drop)
	return found


func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL_SIZE), floori(z / CELL_SIZE))


func _write_transform(slot: int) -> void:
	var drop := _visible_drops[slot]
	var gem := _gem_transform
	if drop.value >= 10:
		gem.basis = gem.basis.scaled(Vector3.ONE * 1.75)
	_pages[slot / PAGE_SIZE].set_instance_transform(slot % PAGE_SIZE, drop.transform * gem)
