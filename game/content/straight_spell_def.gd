extends Resource

enum Element { NONE, FIRE, FROST }

@export var element := Element.NONE

@export_range(0.1, 10.0, 0.05) var cooldown_seconds: float = 1.0
@export_range(0.1, 30.0, 0.1) var range_units: float = 4.8
@export_range(0.1, 30.0, 0.1) var speed_units_s: float = 9.0
@export var damage_by_level: Array[int] = [10, 15, 15]
@export var pierce_by_level: Array[int] = [0, 0, 1]
@export var burn_damage: int = 1
@export var burn_seconds: float = 2.0
@export var burn_interval_seconds: float = 1.0
