extends Resource

@export var damage: int = 4
@export var radius_by_level: Array[float] = [0.90, 1.20, 1.20]
@export var cooldown_by_level: Array[float] = [3.0, 3.0, 2.4]
@export var chill_seconds: float = 2.0
@export var chilled_speed_factor: float = 0.7
