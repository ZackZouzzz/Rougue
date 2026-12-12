extends Node3D

@onready var _crystal: MeshInstance3D = $Crystal
@onready var _crown: MeshInstance3D = $Crown
@onready var _label: Label3D = $Name

var display_name := "灯台"
var charged_ticks := 0
var guards_summoned := false
var lit := false


func update_display(required: int) -> void:
	if lit:
		_crystal.material_override = _crown.material_override
		_label.text = "%s · 已点亮" % display_name
	elif charged_ticks > 0:
		_label.text = "%s %d%%" % [display_name, floori(100.0 * charged_ticks / required)]
	else:
		_label.text = display_name
