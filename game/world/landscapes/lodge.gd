extends RefCounted
## Swap only the overlapping landmarks. Preserve the original scenery hierarchy,
## since DistrictLights updates the shared inn and tree pigments in place.


static func install(arena: Node3D, scenery: Node3D, quality: int) -> void:
	if quality <= 0:
		return
	var model := load("res://game/world/landscapes/lodge.glb") as PackedScene
	if not model:
		return
	var lodge := model.instantiate() as Node3D
	lodge.name = "WaysideLodge"
	var inn := scenery.get_node("Wayside") as MeshInstance3D
	var elder := scenery.get_node("Thorn") as MeshInstance3D
	inn.hide()
	elder.hide()
	scenery.get_node("Outland").hide()
	var haze := ShaderMaterial.new()
	haze.shader = preload("res://game/world/landscapes/woodland.gdshader")
	for part: MeshInstance3D in lodge.get_children():
		if part.name in [&"FoldedHills", &"Firwood"]:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.material_override = haze
		else:
			part.material_override = elder.material_override if part.name == &"Elder" else inn.material_override
			if quality < 2:
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(lodge)
