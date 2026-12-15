extends Control

var symbol: String
var tint: Color


func _init(id: String, color: Color) -> void:
	symbol = id
	tint = color
	size = Vector2(24, 24)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func path(points: Array, weight := 1.55) -> void:
	var line := PackedVector2Array()
	for i in range(0, points.size(), 2):
		line.append(Vector2(points[i], points[i + 1]))
	draw_polyline(line, tint, weight, true)


func ring(x: int, y: int, r: float) -> void:
	draw_arc(Vector2(x, y), r, 0, TAU, 32, tint, 1.55, true)


func _draw() -> void:
	match symbol:
		"journey":
			ring(12, 5, 3)
			path([3, 10, 12, 6, 21, 10, 3, 10, 6, 20, 18, 20, 21, 10])
			path([9, 22, 15, 22])
			path([12, 12, 10, 15, 12, 18, 14, 15, 12, 12], 1.2)
		"maps":
			path([2, 6, 9, 3, 15, 6, 22, 3, 22, 18, 15, 21, 9, 18, 2, 21, 2, 6])
			path([9, 3, 9, 18])
			path([15, 6, 15, 21])
		"trials":
			path([12, 2, 20, 5, 20, 12, 18, 17, 12, 22, 6, 17, 4, 12, 4, 5, 12, 2])
			path([12, 7, 9, 11, 12, 15, 15, 11, 12, 7])
		"gear":
			path([3, 7, 7, 7, 7, 4, 11, 4, 11, 10, 7, 10, 7, 7])
			path([11, 7, 21, 7])
			path([3, 17, 13, 17, 13, 14, 17, 14, 17, 20, 13, 20, 13, 17])
			path([17, 17, 21, 17])
		"codex":
			path([12, 6, 8, 4, 2, 4, 2, 18, 8, 18, 12, 20, 16, 18, 22, 18, 22, 4, 16, 4, 12, 6, 12, 20])
		"training":
			ring(12, 12, 9)
			ring(12, 12, 5)
			draw_circle(Vector2(12, 12), 1.6, tint, true, -1, true)
		"options":
			ring(12, 12, 7.3)
			ring(12, 12, 3)
			for i in 8:
				var dir := Vector2.RIGHT.rotated(i * PI / 4)
				draw_line(Vector2(12, 12) + dir * 7, Vector2(12, 12) + dir * 10.4, tint, 2.7, true)
		"play":
			draw_colored_polygon(PackedVector2Array([Vector2(6, 3), Vector2(20, 12), Vector2(6, 21)]), tint)
		"next":
			path([9, 6, 15, 12, 9, 18])
		"back":
			path([12, 5, 5, 12, 12, 19])
			path([5, 12, 21, 12])
