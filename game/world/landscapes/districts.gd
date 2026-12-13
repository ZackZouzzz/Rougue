extends Node
## Visual state only. A district is addressed by the same index as its station.

const Objective = preload("res://game/world/lamp_objective.gd")
const Paint = preload("res://game/world/landscapes/pigment.gdshader")
const Halo = preload("res://game/world/heroes/spark.gdshader")
const Meadow = preload("res://game/world/landscapes/meadow.gd")
var _objective: Objective
var _city := false
var _lit := Vector4.ZERO
var _materials: Array[ShaderMaterial] = []
var _halos: Dictionary[ShaderMaterial, int] = {}
var _hearth: OmniLight3D


static func install(arena: Node3D, scenery: Node3D, ground: ShaderMaterial, city: bool) -> void:
	var driver = new()
	driver.name = "DistrictLights"
	driver._city = city
	driver._objective = arena.get_node_or_null("../LampObjective") as Objective
	driver._materials.append(ground)
	for part in scenery.get_children():
		if part is MeshInstance3D:
			var mat := part.material_override as ShaderMaterial
			if mat and mat.shader == Paint and not driver._materials.has(mat):
				mat.set_shader_parameter("landscape", 2 if city else 1)
				driver._materials.append(mat)
	# Only affect the landscape's own halos, never the lanterns carried by players.
	for child in arena.get_children():
		if child is OmniLight3D and absf(child.position.z) > 6.:
			driver._hearth = child
		elif child is MeshInstance3D and absf(child.position.z) > 6.:
			var mat := child.material_override as ShaderMaterial
			if mat and mat.shader == Halo:
				var sector := 0 if child.position.x < -2. else 1
				if city and child.position.z > 0.:
					sector += 2
				driver._halos[mat] = sector
	if not city:
		Meadow.plant(arena)
	arena.add_child(driver)
	driver._apply()


func _process(delta: float) -> void:
	if not _objective:
		return
	# Replicas receive lamp snapshots without emitting station_lit.
	var previous := _lit
	for i in mini(_objective.stations.size(), 4):
		var target := 1. if _objective.stations[i].lit else 0.
		_lit[i] = move_toward(_lit[i], target, delta * 1.35)
	if previous != _lit:
		_apply()


func _apply() -> void:
	for mat in _materials:
		mat.set_shader_parameter("lit_districts", _lit)
	for halo in _halos:
		var level: float = _lit[_halos[halo]]
		halo.set_shader_parameter("power", .63 * (1. - level) if _city else .24 + .81 * level)
	if _hearth:
		# Leave the parent's flickering intensity alone and vary the pool of light.
		_hearth.omni_range = 3.65 - 3.41 * _lit.z if _city else 4.2 + _lit.x + 1.45 * _lit.y
