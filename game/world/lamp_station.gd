extends Node3D

const Lang = preload("res://game/ui/language.gd")

@onready var _crystal: MeshInstance3D = $Crystal
@onready var _crown: MeshInstance3D = $Crown
@onready var _rim: MeshInstance3D = $Rim
@onready var _label: Label3D = $Name
@onready var _ready_color := _label.modulate

var display_name := Lang.t("灯台")
var charged_ticks := 0
var guards_summoned := false
var halfway_reached := false
var locked := false
var extinguished := false
var submerged := false
var lit := false


func update_display(required: int) -> void:
	_rim.visible = not locked
	_label.modulate = Color("#b8c8ce") if locked else _ready_color
	_crystal.visible = not extinguished
	if locked:
		_label.text = "%s · %s" % [display_name, Lang.t("支援中") if extinguished else Lang.t("未解锁")]
	elif lit:
		_crystal.material_override = _crown.material_override
		_label.text = Lang.t("%s · 已点亮") % display_name
	elif submerged:
		_label.modulate = Color("#b5edff")
		_label.text = Lang.t("%s · 淹没 %d%%") % [display_name, floori(100.0 * charged_ticks / required)]
	elif charged_ticks > 0:
		_label.text = "%s %d%%" % [display_name, floori(100.0 * charged_ticks / required)]
	else:
		_label.text = display_name
