extends "res://game/progression/experience_drop.gd"
## A compact visual for a crowded patch of floor. Every crystal keeps its own
## pickup position and XP. Quarter cells are nested inside the 1 m search grid.
const SIDE := 0.25
const DIAGONAL := 0.354
var key: Vector2i
var points := PackedVector2Array()
var amounts := PackedInt32Array()


func _init() -> void:
	value = 0


static func cell(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / SIDE), floori(point.z / SIDE))


func append(point: Vector3, amount: int) -> void:
	if points.is_empty():
		position = point
		key = cell(point)
	points.append(Vector2(point.x, point.z))
	amounts.append(amount)
	value += amount


func collect(center: Vector2, radius: float) -> int:
	var offset := Vector2(position.x, position.z).distance_to(center)
	if offset + DIAGONAL <= radius:
		points.clear()
		amounts.clear()
		var total := value
		value = 0
		return total
	var remaining := 0
	var collected := 0
	for i in points.size():
		if center.distance_squared_to(points[i]) <= radius * radius:
			collected += amounts[i]
		else:
			if remaining != i:
				points[remaining] = points[i]
				amounts[remaining] = amounts[i]
			remaining += 1
	if remaining < points.size():
		points.resize(remaining)
		amounts.resize(remaining)
		value -= collected
		if remaining:
			position = Vector3(points[0].x, position.y, points[0].y)
	return collected
